import copy
import json
from pathlib import Path

import numpy as np
import pytest

from BE.app.services import optimizer as O, pointer_hint
from BE.ml.pointer.features import FEATURES, FEATURE_SCHEMA, candidate_group
from BE.ml.pointer.train import request_groups, replay_day


def test_runtime_scores_end_and_old_schema_is_refused(tmp_path, monkeypatch):
    (tmp_path/'meta.json').write_text(json.dumps({'features':list(FEATURES)}))
    with pytest.raises(ValueError,match='feature_schema 2'):
        pointer_hint._load(str(tmp_path))
    poi = O.StubPOI('a', score=5)
    monkeypatch.setenv('DAVEL_POINTER','test')
    calls=[]
    def scores(state):
        rows=candidate_group(state,{})
        assert rows[-1][-1] == 1
        assert all(row[-1] == 0 for row in rows[:-1])
        calls.append(state)
        return [0.]*(len(rows)-1)+[10.]
    monkeypatch.setattr(pointer_hint,'score_group',scores)
    assert O._greedy_hint([poi],{},O.StubTrip(origin_id=None),set()) == []
    assert len(calls)==1


def test_replay_uses_opening_rest_overhead_and_stable_pool_position():
    pois=[O.StubPOI('lunch',restaurant=True,category='restaurant',score=8,
                   visit_min=60,windows=((660,780),(1020,1260))),
          O.StubPOI('museum',category='museum',score=9,visit_min=60,
                    windows=((540,600),(840,1080)))]
    seen=[]
    def choose(state):
        seen.append(copy.deepcopy(state))
        return [1,2,None][state['progress']]
    hint=O._greedy_hint(pois,{('lunch','museum'):10},O.StubTrip(660,1080,None),set(),
                        rest_after_lunch=60,_select=choose)
    assert hint==[(1,660),(2,840)]
    assert [s['clock'] for s in seen]==[660,780,912]
    rows=candidate_group(seen[1],{'restaurant':0,'museum':1})
    assert rows[0][FEATURES.index('pool_position')] == 1/40
    assert rows[0][FEATURES.index('arrival_min')] == 840/1440
    assert seen[1]['candidates'][0][4].windows == ((540,600),(840,1080))


def test_teacher_replay_rows_equal_runtime_for_same_prefix(monkeypatch):
    from BE.common import load_pois, load_matrix_cells
    root=Path(__file__).resolve().parents[3]
    rows=json.loads((root/'BE/tests/fixtures/pointer_teacher_prefixes.json').read_text(encoding='utf-8'))
    pois=load_pois(str(root/'BE/data/snapshots/danang-v2'))
    by_id={p['poi_id']:p for p in pois}
    cells=load_matrix_cells(str(root/'BE/data/snapshots/danang-v2'))
    vocab={c:i for i,c in enumerate(sorted({p.get('cat','') for p in pois}))}
    monkeypatch.delenv('DAVEL_POINTER',raising=False)
    import BE.ml.pointer.train as T
    original=T.candidate_group
    captured=[]
    def capture(state,cat_vocab):
        captured.append((copy.deepcopy(state),original(state,cat_vocab)))
        return captured[-1][1]
    monkeypatch.setattr(T,'candidate_group',capture)
    compared_records=0
    emitted=total_actions=0
    for row in rows:
        captured.clear()
        audit={}
        x,y,groups=request_groups(row,by_id,cells,vocab,audit)
        emitted+=len(groups)
        total_actions+=audit['teacher_actions_including_end']
        if not groups:
            assert audit['masked_target_prefixes'] > 0
            continue
        compared_records+=1
        # Call the real runtime scorer on every emitted teacher-prefix state.
        class Model:
            def predict(self,features):
                self.rows=features.copy()
                return np.zeros(len(features))
        model=Model()
        monkeypatch.setenv('DAVEL_POINTER','test')
        monkeypatch.setattr(pointer_hint,'_load',lambda _:('a',model,{'category_vocab':vocab}))
        offset=0
        for (state,expected),size in zip(captured,groups):
            pointer_hint.score_group(state)
            assert np.array_equal(model.rows,np.asarray(expected,dtype=np.float32))
            assert x[offset:offset+size]==expected
            assert sum(v==3 for v in y[offset:offset+size])==1
            offset+=size
        monkeypatch.delenv('DAVEL_POINTER',raising=False)
    assert compared_records >= 3
    assert emitted/total_actions >= .8  # Frozen teacher regression: previously 10/41 groups.


def test_frozen_teacher_allow_list_keeps_objective_guard():
    from BE.ml.pointer.provenance import FROZEN_TEACHER_SOURCES, validate_teacher
    source,weights=next(iter(FROZEN_TEACHER_SOURCES.items()))
    row={'objective_version':'v2_candidate_e4','objective_sha256':weights,
         'planner':{'pipeline_sha256':source,'objective_version':'v2_candidate_e4','objective_sha256':weights}}
    validate_teacher(row,'new-source','new-weights')
    row['objective_sha256']='wrong'
    with pytest.raises(AssertionError,match='weights'):
        validate_teacher(row,'new-source','new-weights')
    row['planner']['pipeline_sha256']='unlisted'
    with pytest.raises(AssertionError,match='fingerprint'):
        validate_teacher(row,'new-source','new-weights')
