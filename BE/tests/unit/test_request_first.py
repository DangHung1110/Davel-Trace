"""User goals outrank profile utility and diversity; no real solver in selection tests."""
from unittest.mock import patch
import pytest

from BE.app.routers import itinerary as api
from BE.app.services import pool, trip_ctx
from BE.tests.unit.test_template_wiring import POIS, CELLS, _trip


def _plan(profile, ids, met, quality=1):
    return {'profile': profile, 'passed': True, '_quality': quality,
            '_rung': 0, 'scores': {'gate': True, 'excluded': False, 'utility': quality},
            'activities': [{'poi_id': pid, 'start': '09:00', 'end': '10:00'} for pid in ids],
            'activity_match': [{'activity': 'tắm biển', 'categories': ['beach'],
                                'status': 'met' if met else 'unmet'}],
            'warnings': [] if met else ['chua dap ung tam bien']}


@pytest.mark.parametrize('diverse', [False, True])
def test_api_returns_full_options_instead_of_padding_with_partial(diverse):
    def builder(**kwargs):
        prof = kwargs['profile']
        if prof == 'savings':
            return _plan(prof, ['cafe1', 'lm1'], False)
        return _plan(prof, ['beach1', 'rest1' if prof == 'balanced' else 'mus1'], True)

    fixed_build = trip_ctx.build
    with patch.object(api.retrieval_svc, 'load_pois_json', return_value=POIS), \
         patch.object(api.matrix_svc, 'load_cells', return_value=CELLS), \
         patch.object(api, 'build_plan', side_effect=builder), \
         patch.object(api.select_svc, 'register'), \
         patch.object(trip_ctx, 'build', side_effect=lambda t, p, **kw:
                      fixed_build(t, p, fetch_weather=False)):
        body = api.itinerary(api.ItineraryIn(trip=_trip(activities=['tắm biển'])), diverse=diverse)
    assert len(body['plans']) == 2
    assert {p['profile'] for p in body['plans']} == {'balanced', 'experience'}
    assert all(p['activity_match'][0]['status'] == 'met' for p in body['plans'])


def test_interactive_app_planning_preserves_all_three_structural_profiles():
    # In the interactive app flow, both direct and AI-guided planning return all 3
    # structural profiles (savings/balanced/experience) whenever each passes the gate.
    def builder(**kwargs):
        prof = kwargs['profile']
        if prof == 'savings':
            return _plan(prof, ['cafe1', 'lm1'], False, quality=0.85)
        if prof == 'balanced':
            return _plan(prof, ['beach1', 'rest1'], True, quality=1.0)
        return _plan(prof, ['beach1', 'mus1'], True, quality=0.95)

    fixed_build = trip_ctx.build
    with patch.object(api.retrieval_svc, 'load_pois_json', return_value=POIS), \
         patch.object(api.matrix_svc, 'load_cells', return_value=CELLS), \
         patch.object(api, 'build_plan', side_effect=builder), \
         patch.object(api.select_svc, 'register'), \
         patch.object(trip_ctx, 'build', side_effect=lambda t, p, **kw:
                      fixed_build(t, p, fetch_weather=False)):
        body = api.plan_itinerary(
            api.ItineraryIn(trip=_trip(activities=['tắm biển'])),
            diverse=False,
            interactive=True,
        )
    assert len(body['plans']) == 3
    assert [p['profile'] for p in body['plans']] == ['savings', 'balanced', 'experience']


def test_diversity_cannot_replace_a_full_plan_with_a_partial_one():
    first = _plan('balanced', ['a', 'b'], True, 1)
    second = _plan('experience', ['a', 'b'], True, .9)
    second['_pool_plans'] = [_plan('experience', ['x', 'y'], False, 1)]
    selected, report = pool.enforce_pairwise([first, second], .6)
    assert all(p['activity_match'][0]['status'] == 'met' for p in selected)
    assert report['exhausted']


def test_refill_cannot_replace_a_full_plan_with_a_partial_one():
    first = _plan('balanced', ['a', 'b'], True, 1)
    second = _plan('experience', ['a', 'b'], True, .9)
    selected, _ = pool.enforce_pairwise([first, second], .6,
        refill=lambda p, others: [_plan('experience', ['x', 'y'], False, 1)])
    assert all(p['activity_match'][0]['status'] == 'met' for p in selected)


def test_all_partial_options_remain_explicit_when_none_is_full():
    plans = [_plan('savings', ['a'], False), _plan('balanced', ['b'], False)]
    assert pool.prefer_complete(plans) == plans
    assert pool.prefer_complete([*plans, _plan('experience', ['c'], True)]) == [
        _plan('experience', ['c'], True)]


def test_partial_options_keep_the_greatest_coverage():
    better = _plan('balanced', ['a'], True)
    better['activity_match'].append({'activity': 'hải sản', 'status': 'unmet'})
    worse = _plan('savings', ['b'], False)
    worse['activity_match'].append({'activity': 'hải sản', 'status': 'unmet'})
    assert pool.prefer_complete([worse, better]) == [better]


def test_fewer_full_options_are_allowed_when_diversity_is_exhausted():
    first = _plan('balanced', ['a', 'b'], True, 1)
    second = _plan('experience', ['a', 'b'], True, .9)
    selected, report = pool.enforce_pairwise([first, second], .6, allow_fewer=True)
    assert len(selected) == 1
    assert report['satisfied'] is True
    assert report['exhausted']


def test_teacher_and_evaluator_audit_original_mandatory_intent():
    # The teacher generator and the evaluator ship in later PRs of this stack.
    pytest.importorskip("BE.ml.objective.gen_teacher_data_v4")
    pytest.importorskip("reports.objective_v1.scripts.eval_objective")
    from types import SimpleNamespace
    from BE.app.services import profiles, gate, soft_rules
    from BE.ml.objective import gen_teacher_data_v4 as teacher
    from reports.objective_v1.scripts import eval_objective as evaluator
    from BE.tests.unit.test_plan_pipeline import _waived_plan

    raw = _trip('09:00', '10:00', must_visit=['beach1'])
    pois = [{**p, 'verified': False} if p['poi_id'] == 'beach1' else p for p in POIS]
    by_id = {p['poi_id']: p for p in pois}
    builder = lambda **kw: _waived_plan(['lm1'], **kw)
    sample = {'trip': raw, 'profile': raw['profile'], 'origin': 'unit',
              'coverage_bucket': 'conflict', 'conflict_tags': []}
    planner = {'objective_version': 'v1', 'objective_sha256': 'unit',
               'repo_rev': 'unit', 'solver_candidate_cap': 40}
    with patch.dict(teacher._G, {'pois': pois, 'by_id': by_id, 'cells': CELLS,
             'calls': [], 'profile': 'balanced', 'profiles': SimpleNamespace(build_plan=builder),
             'det': .1, 'wall': 2, 'snapshot': 'unit', 'planner': planner}, clear=True), \
         patch.object(teacher, 'sample_trip', return_value=sample), \
         patch.object(teacher, 'worker_rss_mb', return_value=0):
        row = teacher.solve_one(0, 1)
    assert 'error' not in row, row
    assert row['gate']['passed'] is False
    assert row['request_complete'] is False
    assert row['prepared_trip']['must_visit'] == []
    with patch.dict(evaluator._G, {'pois': pois, 'by_id': by_id, 'cells': CELLS,
             'profiles': profiles, 'gate': gate, 'soft_rules': soft_rules, 'config': 'v1'}, clear=True), \
         patch.object(profiles, 'build_plan', side_effect=builder):
        row = evaluator.solve({'id': 'unit', 'trip': raw, 'profile': raw['profile'],
                               'solution': [], 'elapsed_s': 0, 'det_time': .1})
    assert row['gate']['passed'] is False
    assert row['trip']['must_visit'] == ['beach1']
