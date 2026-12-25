"""Parity boundaries for API and offline teacher inputs."""
from copy import deepcopy
import pytest
from pathlib import Path
from unittest.mock import patch

from BE.app.routers import itinerary as api
from BE.app.services import plan_pipeline as pipeline, trip_ctx
from BE.tests.unit.test_template_wiring import POIS, CELLS, _trip


def test_fixed_weather_never_fetches_and_preserves_raw_request():
    trip = _trip(must_visit=['not-a-place', 'beach1'])
    original = deepcopy(trip)
    with patch.object(trip_ctx.weather_svc, 'fetch_forecast', side_effect=AssertionError('network')):
        prepared = pipeline.prepare(trip, POIS, CELLS, fetch_weather=False)
    assert trip == original
    assert prepared['trip']['must_visit'] == ['beach1']
    assert prepared['ctx']['temp_c'] == 30
    assert prepared['ctx']['rain_prob'] == 0


def test_router_and_offline_prepare_identical_solver_inputs():
    raw = _trip(must_visit=['beach1'])
    fixed_build = trip_ctx.build
    captured = []

    def builder(**kwargs):
        captured.append(kwargs)
        return {'activities': [], 'passed': False, 'profile': kwargs['profile']}

    # Both callers use the same serialized TripRequest and weather fixture.
    body = api.ItineraryIn(trip=raw, profiles=['balanced'])
    canonical = body.trip.model_dump()
    with patch.object(api.retrieval_svc, 'load_pois_json', return_value=POIS), \
         patch.object(api.matrix_svc, 'load_cells', return_value=CELLS), \
         patch.object(api, 'build_plan', side_effect=builder), \
         patch.object(trip_ctx, 'build', side_effect=lambda t, p, **kw: fixed_build(t, p, fetch_weather=False)):
        api.itinerary(body)
        prepared = pipeline.prepare(canonical, POIS, CELLS, fetch_weather=False)
        pipeline.solve_prepared(prepared, builder=builder)
    assert len(captured) == 2
    for key in ('trip', 'ranked', 'pois_by_id', 'cells', 'template', 'ctx'):
        assert captured[0][key] == captured[1][key], key


def test_omitted_profile_keeps_legacy_template_off():
    prepared = pipeline.prepare(_trip(), POIS, CELLS, profile_provided=False, fetch_weather=False)
    assert prepared['tpl_name'] == ''
    assert 'profile' not in prepared['trip']
    assert not prepared['ctx']['dynamic_state']


def test_source_fingerprint_covers_transition_model_without_modifying_it():
    root = Path(__file__).resolve().parents[3]
    if not (root / 'BE/ml/objective/gen_teacher_data_v4.py').exists():
        pytest.skip('teacher generator ships in a later PR of this stack')
    model = root / 'BE/ml/patm/model.txt'
    before = pipeline.source_fingerprint(root)
    read_bytes = Path.read_bytes
    with patch.object(Path, 'read_bytes', lambda path: read_bytes(path) + (b'\n' if path == model else b'')):
        assert pipeline.source_fingerprint(root) != before


def _waived_plan(ids, **kwargs):
    # Simulate a builder that validates only its cleaned/pruned must_visit list.
    return {'activities': [{'poi_id': p, 'start': '09:00', 'end': '10:00'} for p in ids],
            'passed': True, 'constraint_status': {'HCS': 1}, 'violations': [],
            'preference': 4.5, 'total_cost': 0, 'travel_min': 0,
            '_context': {'trip': kwargs.get('trip', {})}}


def test_unverified_mandatory_place_is_a_warning_not_a_failed_plan():
    # User decision 05/12/2026: a must-visit the planner may not schedule (unsafe for
    # the profile, unverified, unknown) is warned about; the plan itself stays valid.
    pois = [{**p, 'verified': False} if p['poi_id'] == 'beach1' else p for p in POIS]
    prepared = pipeline.prepare(_trip(must_visit=['beach1']), pois, CELLS, fetch_weather=False)
    assert prepared['trip']['must_visit'] == []  # Never feed unverified POIs to the solver.
    assert any('chua xac minh' in w for w in prepared['retired_warnings'])
    plan = pipeline.solve_prepared(prepared, builder=lambda **kw: _waived_plan(['rest1'], **kw))
    assert plan['passed'] is True
    assert prepared['trip']['must_visit'] == []  # Audit does not mutate shared inputs.


def test_unresolved_mandatory_name_is_a_warning_not_a_failed_plan():
    prepared = pipeline.prepare(_trip(must_visit=['not-a-place']), POIS, CELLS, fetch_weather=False)
    assert any('not-a-place' in w for w in prepared['retired_warnings'])
    plan = pipeline.solve_prepared(prepared, builder=lambda **kw: _waived_plan(['rest1'], **kw))
    assert plan['passed'] is True


def test_profile_dropped_must_visit_is_warned_and_plan_stays_valid():
    raw = _trip(must_visit=['beach1'], profile={'party_type': 'solo', 'pace': 2, 'fitness': 2,
                                                  'must_avoid': ['beach']})
    prepared = pipeline.prepare(raw, POIS, CELLS, fetch_weather=False)
    assert 'beach1' not in prepared['trip']['must_visit']
    assert 'beach1' not in prepared['allowed_by_id']
    assert any('bi loai boi ho so' in w for w in prepared['retired_warnings'])
    plan = pipeline.solve_prepared(prepared, builder=lambda **kw: _waived_plan(['rest1'], **kw))
    assert plan['passed'] is True


def test_traveller_can_insist_on_a_profile_dropped_must_visit():
    raw = _trip(must_visit=['beach1'], must_visit_override=['beach1'],
                profile={'party_type': 'solo', 'pace': 2, 'fitness': 2, 'must_avoid': ['beach']})
    prepared = pipeline.prepare(raw, POIS, CELLS, fetch_weather=False)
    assert prepared['trip']['must_visit'] == ['beach1']
    assert 'beach1' in prepared['allowed_by_id']
    assert prepared['must_visit_conflicts'][0]['can_override'] is True
    assert pipeline.profile_filter.plan_drop_reason(
        'beach1', prepared['allowed_by_id'], prepared['trip']
    ) is None
    assert any('theo yeu cau du ho so canh bao' in w for w in prepared['retired_warnings'])
    # Once handed to the solver, leaving it out is a failed plan again (request-first).
    missing = pipeline.solve_prepared(prepared, builder=lambda **kw: _waived_plan(['rest1'], **kw))
    assert missing['passed'] is False
    kept = pipeline.solve_prepared(prepared, builder=lambda **kw: _waived_plan(['beach1'], **kw))
    assert kept['passed'] is True


def test_must_visit_override_still_respects_accessibility():
    pois = [{**p, 'intensity': 5} if p['poi_id'] == 'beach1' else p for p in POIS]
    trip = _trip(must_visit=['beach1'], must_visit_override=['beach1'], profile={
        'must_avoid': ['beach'], 'accessibility': ['wheelchair'],
    })
    prepared = pipeline.prepare(trip, pois, CELLS, fetch_weather=False)
    assert prepared['must_visit_conflicts'][0]['can_override'] is False
    assert 'beach1' not in prepared['trip']['must_visit']
    assert 'beach1' not in prepared['allowed_by_id']


def test_mandatory_alias_is_judged_as_its_canonical_place():
    pois = [*POIS, {**next(p for p in POIS if p['poi_id'] == 'beach1'), 'poi_id': 'old-beach'}]
    with patch.object(pipeline, 'merged_into', side_effect=lambda p:
                      'beach1' if (p or {}).get('poi_id') == 'old-beach' else None):
        prepared = pipeline.prepare(_trip(must_visit=['old-beach']), pois, CELLS, fetch_weather=False)
    plan = pipeline.solve_prepared(prepared, builder=lambda **kw: _waived_plan(['beach1'], **kw))
    assert plan['passed'] is True


def test_mandatory_audit_checks_the_whole_multiday_trip():
    prepared = pipeline.prepare(_trip(days=2, must_visit=['beach1']), POIS, CELLS, fetch_weather=False)
    final = _waived_plan(['rest1', 'beach1'])
    final['activities'][0]['day'] = 1
    final['activities'][1]['day'] = 2
    with patch.object(pipeline.multiday, 'build_trip', return_value=final):
        plan = pipeline.solve_prepared(prepared)
    assert plan['passed'] is True


def test_mandatory_audit_covers_diverse_pool_members():
    prepared = pipeline.prepare(_trip(must_visit=['beach1']), POIS, CELLS, fetch_weather=False)

    def builder(**kwargs):
        root = _waived_plan(['beach1'], **kwargs)
        root['_pool_plans'] = [_waived_plan(['rest1'], **kwargs)]
        return root

    plan = pipeline.solve_prepared(prepared, builder=builder)
    assert plan['passed'] is True
    assert plan['_pool_plans'][0]['passed'] is False
    assert plan['_pool_plans'][0]['scores']['excluded'] is True
