"""Exercise notebook provenance guards without training or solving trips."""
import json
from pathlib import Path

import pytest

from reports.objective_v1.scripts.build_kaggle_bundle import ROOT, bundle_contract, contract_check, notebook


@pytest.mark.parametrize('name', ['davel_filter_v4_train.ipynb', 'davel_pointer_v1.ipynb'])
@pytest.mark.parametrize('bad', [None, 'source', 'objective_version', 'objective_sha256', 'cap'])
def test_training_notebook_rejects_incompatible_teacher(tmp_path, name, bad):
    contract = bundle_contract()
    row = {'id': 'gv4-300000', 'objective_version': contract['objective_version'],
           'objective_sha256': contract['objective_sha256'],
           'planner': {**contract, 'profile_policy': 'mixed', 'transition_backend': 'model',
                       'order_mode': 'hybrid', 'weather_policy': 'fixed_prior_30c_zero_rain'}}
    if bad == 'source':
        row['planner']['pipeline_sha256'] = 'old-source'
    elif bad == 'cap':
        row['planner']['pool_wall_cap_s'] = 25
    elif bad:
        row[bad] = 'v1' if bad == 'objective_version' else 'old-weights'
    (tmp_path / 'teacher_test.jsonl').write_text(json.dumps(row) + '\n', encoding='utf-8')
    nb = json.loads((ROOT / 'BE/ml/notebooks' / name).read_text(encoding='utf-8'))
    code = ''.join(nb['cells'][3]['source']).replace('300000, 10000', '300000, 1')
    scope = {'repo': ROOT, 'data_dir': tmp_path, 'Path': Path, 'json': json,
             'sys': __import__('sys'), 'DRY_RUN': False}
    if bad:
        with pytest.raises(AssertionError):
            exec(code, scope)
    else:
        exec(code, scope)
        assert scope['seen'] == {'gv4-300000'}


def test_teacher_cells_compile_and_defaults_are_offline_e4():
    nb = notebook([])
    for i, cell in enumerate(nb['cells']):
        if cell['cell_type'] == 'code':
            code = ''.join(line for line in cell['source'] if not line.startswith('%'))
            compile(code, f'cell-{i}', 'exec')
    setup = ''.join(nb['cells'][2]['source'])
    assert 'LOCAL_SMOKE = None' in setup
    assert 'N_REQUESTS = 10000' in setup and 'SHARD_I, SHARD_N = 0, 3' in setup
    assert 'v2_candidate_e4.json' in setup
    assert '--objective' in ''.join(nb['cells'][4]['source'])


def test_published_notebook_refuses_another_bundle(tmp_path):
    expected = bundle_contract()
    manifest = tmp_path / 'bundle_manifest.json'
    scope = {'bundle_repo': tmp_path, 'json': json,
             'expected_source': expected['pipeline_sha256'],
             'expected_objective': expected['objective_sha256']}
    manifest.write_text(json.dumps(expected))
    exec(contract_check(expected), scope)
    manifest.write_text(json.dumps({**expected, 'repo_rev': 'old-bundle'}))
    with pytest.raises(AssertionError, match='Wrong code bundle'):
        exec(contract_check(expected), scope)


def test_generator_manifest_without_solver(tmp_path, monkeypatch):
    from BE.ml.objective import gen_teacher_data_v4 as teacher
    from BE.app.services import scorer
    monkeypatch.setattr(scorer, '_ensure_model', lambda *a: True)
    monkeypatch.setattr('sys.argv', ['gen', '--repo', str(ROOT), '--out', str(tmp_path),
                                   '--count', '0', '--workers', '1', '--repo-rev', 'test', '--tag', 'test'])
    assert teacher.main() == 0
    manifest = json.loads((tmp_path / 'manifest_test.json').read_text())
    expected = bundle_contract()
    for field in ('objective_version', 'objective_sha256', 'pipeline_sha256', 'pipeline_version', 'pool_wall_cap_s'):
        assert manifest[field] == expected[field]
    assert manifest['det_time'] == 5 and manifest['wall_time_s'] == 60
    assert manifest['bucket_percent'] == {'gold_variant': 35, 'conflict': 25, 'multiday': 15, 'random': 25}
