"""Parity boundaries for API and offline teacher inputs."""
from copy import deepcopy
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
    model = root / 'BE/ml/patm/model.txt'
    before = pipeline.source_fingerprint(root)
    read_bytes = Path.read_bytes
    with patch.object(Path, 'read_bytes', lambda path: read_bytes(path) + (b'\n' if path == model else b'')):
        assert pipeline.source_fingerprint(root) != before
