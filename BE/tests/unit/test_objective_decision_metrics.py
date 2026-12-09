from pathlib import Path
import json
import re

from BE.app.services.plan_pipeline import prepare
from BE.tests.unit.test_template_wiring import POIS, CELLS, _trip
from reports.objective_v1.scripts.eval_objective_decision import observe, metrics
from reports.objective_v1.scripts.analyze_objective_decision import render, sign_p


def test_common_ride_observer_counts_total_not_native_penalty():
    cells = {**CELLS, 'mus1->park1': {'minutes': 95, 'km': 30}}
    p = prepare(_trip(), POIS, cells, fetch_weather=False)
    weights = json.loads(Path('BE/app/services/objective_weights/v2_candidate_e4.json').read_text())
    observation = observe({'activities': [
        {'poi_id': 'mus1', 'start': '08:00', 'end': '09:00'},
        {'poi_id': 'park1', 'start': '11:00', 'end': '12:00'}],
        '_features': {'shown': {'features': {'ride_cap': 0}}}}, p, weights)
    assert observation['ride_min'] == 95
    assert observation['ride_cap_days'] == 1  # pace 2: cap=90, despite native penalty=0


def test_no_plan_is_counted_but_not_a_zero_quality_observation():
    o = {'ride_cap_days': 1, 'repeat_cap': 2, 'time_window': 0,
         'ride_min': 95, 'stops': 2, 'vegetarian_requested': False}
    result = metrics([
        {'id': 'a', 'has_plan': True, 'gate': {'passed': True}, 'observer': o, 'elapsed': 2},
        {'id': 'b', 'has_plan': False, 'gate': None, 'observer': None, 'elapsed': 1}])
    assert result['n'] == 2 and result['planned'] == result['gate_pass'] == 1
    assert result['ride_mean'] == 95
    assert result['no_plan'] == ['b']


def test_blind_sheets_swap_sides_and_keep_exact_heading_protocol(tmp_path):
    base = {'trip': {'budget': 1000}, 'judge_plan': {'stops': [], 'totals': {}}, 'gate': None}
    arms = {'v1': {'r1': {**base, 'solution': []}},
            'e4': {'r1': {**base, 'solution': [['p', '09:00', '10:00']]}}}
    target = tmp_path / 'judge'
    render(arms, target)
    keys = json.loads((target / 'keys/chunk01.md.key.json').read_text())
    assert keys['P1-1']['left'] != keys['P1-2']['left']
    for attempt in (1, 2):
        content = (target / f'chunk01.pass{attempt}.md').read_text()
        assert re.findall(r'^## P(\d+)-(\d+)$', content, re.M) == [('1', str(attempt))]
        assert '### Left' in content and '### Right' in content
    assert sign_p(3, 0) == .25
    assert sign_p(0, 0) is None
