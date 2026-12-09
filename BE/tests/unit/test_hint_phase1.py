import json
import pytest
from BE.app.services import optimizer as O,oracle_hint as H


def test_order_only_ignores_reference_start_times(tmp_path,monkeypatch):
    p=tmp_path/'ref.jsonl';p.write_text(json.dumps({'id':'q','solution':[['b','12:00','13:00',1],['a','14:00','15:00',1]]})+'\n')
    monkeypatch.setenv('DAVEL_HINT_ORACLE',str(p));monkeypatch.setenv('DAVEL_HINT_VARIANT','order')
    with H.context('q',1):
        assert O._greedy_hint([O.StubPOI('a'),O.StubPOI('b')],{('b','a'):10},O.StubTrip(origin_id=None),set())==[(2,420),(1,502)]


def test_corruption_is_seeded_and_changes_only_real_candidates():
    from BE.app.services import hint_phase1 as P
    pois=[O.StubPOI(x,score=10-i) for i,x in enumerate('abcdef')]
    for n in (1,2):
        a,ops=P.corrupt(['a','b','c','d'],pois,'q',1,n)
        b,again=P.corrupt(['a','b','c','d'],pois,'q',1,n)
        assert (a,ops)==(b,again) and len(ops)==n
        assert a!=list('abcd') and len(a)==len(set(a))==4
        assert set(a)<=set('abcdef')


def test_pas_allows_one_false_negative_instead_of_fixing_zero(monkeypatch):
    from ortools.sat.python import cp_model
    from BE.app.services import hint_phase1 as P
    m=cp_model.CpModel();vs={1:m.NewBoolVar('a'),2:m.NewBoolVar('b'),3:m.NewBoolVar('must')}
    P.add_region(m,vs,['a','b','must'],{'must'},{'a','b','must'},1)
    m.Add(vs[1]==1);m.Add(vs[2]==0);m.Add(vs[3]==1)
    s=cp_model.CpSolver();assert s.Solve(m) in (cp_model.OPTIMAL,cp_model.FEASIBLE)
    m.Add(vs[2]==1);assert s.Solve(m)==cp_model.INFEASIBLE


def test_pas_off_does_not_load_context_or_change_plain_optimize(monkeypatch):
    from BE.app.services import hint_phase1 as P
    monkeypatch.delenv('DAVEL_PAS_MODE',raising=False)
    monkeypatch.setattr(P,'apply',lambda *a:pytest.fail('PaS hook called when OFF'))
    out=O.optimize([O.StubPOI('a')],{},O.StubTrip(origin_id=None),workers=1,must_visit=['a'])
    assert out['itinerary']['activities'][0]['poi_id']=='a'


def test_pas_features_use_inputs_and_preserve_global_rank():
    from BE.ml.pas import features as F
    from BE.tests.unit.test_template_wiring import POIS,CELLS,_trip
    by={p['poi_id']:p for p in POIS};vocab=F.base.build_vocab(POIS)
    ranked=[[p['poi_id'],1-i*.01] for i,p in enumerate(POIS)]
    ids,x=F.rows(_trip(days=2),{},ranked,['beach1'],by,CELLS,vocab)
    assert ids==['beach1'] and len(x[0])==len(F.FEATURES)
    assert x[0][F.FEATURES.index('pos')]==len(POIS)-1
    assert x[0][F.FEATURES.index('day_count')]==2


def test_oracle_pas_protects_original_must_and_injects_only_one(monkeypatch):
    from ortools.sat.python import cp_model
    from BE.app.services import hint_phase1 as P
    from BE.tests.unit.test_template_wiring import POIS,CELLS,_trip
    by={p['poi_id']:p for p in POIS};ids=list(by)[:4]
    monkeypatch.setenv('DAVEL_PAS_MODE','oracle');monkeypatch.setenv('DAVEL_PAS_REFERENCE','unused')
    monkeypatch.setattr(H,'_load',lambda path:{'q':[[pid,'09:00','10:00',1] for pid in ids[:3]]})
    trip={**_trip(),'must_visit':[ids[0]]}
    m=cp_model.CpModel();visit={i:m.NewBoolVar(pid) for i,pid in enumerate(ids,1)}
    P.reset()
    with P.context('q',trip,[[pid,1] for pid in ids],by,CELLS):
        P.apply(m,visit,ids,{ids[1]},[O.StubPOI(pid,score=i) for i,pid in enumerate(ids)])
    event=P.events()[-1]
    assert set(event['s0'])=={ids[2],ids[3]} and event['injected_false_negative']==ids[2]
    assert event['delta']==1


def test_pas_bottom_recall_is_false_negatives_not_retained_recall():
    import numpy as np
    from BE.ml.pas.train import metrics
    groups=[dict(ids=list(range(24)),must={0},labels=np.asarray([1,1]+[0]*22),offset=0)]
    result=metrics(groups,np.arange(24)/24)
    assert result['bottom_m']['12']['false_negatives']==1
    assert result['bottom_m']['12']['bottom_visited_recall']==.5
    assert result['bottom_m']['12']['retained_visited_recall']==.5
