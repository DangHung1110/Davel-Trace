from BE.app.services import optimizer as O
from BE.app.services import objective, pointer_hint
from dataclasses import replace
import pytest


def test_pointer_does_not_mask_low_value_feasible_stop():
    poi=O.StubPOI('a',score=-1,open_min=420,close_min=1080)
    def choose(state):
        if state['progress']:
            return None
        assert [item[4].poi_id for item in state['candidates']]==['a']
        return 1
    assert O._greedy_hint([poi],{},O.StubTrip(origin_id=None),set(),_select=choose)==[(1,420)]


def test_soft_meal_rest_do_not_become_hard_pointer_masks():
    pois=[O.StubPOI('a',score=5,restaurant=True,category='restaurant',visit_min=60,open_min=660,close_min=1000),
          O.StubPOI('b',score=5,restaurant=True,category='restaurant',visit_min=60,open_min=660,close_min=1000)]
    spec=objective.build_spec({'meals':True},w=objective.weights('v2_candidate_e4'))
    for strict in (False,True):
        states=[]
        def choose(state):
            states.append(state)
            return [1,2,None][state['progress']]
        actual=replace(spec,strict=frozenset({'A1','REST_FOLLOWS_LUNCH'}) if strict else frozenset())
        hint=O._greedy_hint(pois,{('a','b'):10},O.StubTrip(660,1000,None),set(),
                            rest_after_lunch=60,objective=actual,_select=choose)
        assert states[1]['clock']==(780 if strict else 732)
        assert hint[1][1] >= 840 if strict else hint[1][1]==742


def test_hard_budget_hours_order_and_missing_leg_still_mask():
    pois=[O.StubPOI('a',score=5),O.StubPOI('b',score=5,fee=100),
          O.StubPOI('closed',visit_min=600),O.StubPOI('second',score=5)]
    seen=[]
    O._greedy_hint(pois,{},O.StubTrip(420,800,'depot'),{'a'},max_fee=50,
                  precedence=[('a','second')],_select=lambda s:seen.append(s))
    assert not seen[0]['candidates']
    assert seen[0]['rejections']['b']=='budget'
    assert seen[0]['rejections']['a']=='missing_matrix_leg'
    assert seen[0]['rejections']['second']=='must_visit_order'
    closed=[]
    O._greedy_hint([O.StubPOI('closed',visit_min=120,open_min=420,close_min=480)],{},
                  O.StubTrip(420,800,None),set(),_select=lambda s:closed.append(s))
    assert not closed[0]['candidates']
    assert closed[0]['rejections']['closed']=='closed_or_window'


def test_bad_model_uses_original_greedy_fallback(monkeypatch):
    pois=[O.StubPOI('low',score=-1),O.StubPOI('good',score=4)]
    trip=O.StubTrip(origin_id=None)
    monkeypatch.delenv('DAVEL_POINTER',raising=False)
    expected=O._greedy_hint(pois,{},trip,set())
    monkeypatch.setenv('DAVEL_POINTER','bad-model')
    def fail(state):
        raise ValueError('old policy')
    monkeypatch.setattr(pointer_hint,'score_group',fail)
    assert O._greedy_hint(pois,{},trip,set())==expected


def test_old_aligned_policy_model_is_refused(tmp_path):
    import json
    from BE.ml.pointer.features import FEATURES,FEATURE_SCHEMA
    (tmp_path/'meta.json').write_text(json.dumps({'feature_schema':FEATURE_SCHEMA,'features':list(FEATURES)}))
    with pytest.raises(ValueError,match='candidate_policy'):
        pointer_hint._load(str(tmp_path))


def test_learned_choice_is_not_overridden_by_greedy_priority(monkeypatch):
    pois=[O.StubPOI('must',score=5),O.StubPOI('optional',score=-1)]
    monkeypatch.setenv('DAVEL_POINTER','new-model')
    def scores(state):
        return [10. if item[4].poi_id=='optional' else 1. for item in state['candidates']]+[-1.]
    monkeypatch.setattr(pointer_hint,'score_group',scores)
    travel={('must','optional'):10,('optional','must'):10}
    hint=O._greedy_hint(pois,travel,O.StubTrip(origin_id=None),{'must'})
    assert [node for node,start in hint]==[2,1]


def test_recorded_order_recovery_is_explicit_and_day_scoped():
    from BE.ml.pointer.train import recorded_order_fallback
    text='da thu lai lich sau khi noi long thu tu yeu cau: A truoc B'
    row={'warnings':['ngay 2: '+text]}
    assert not recorded_order_fallback(row,{'day':1})
    assert recorded_order_fallback(row,{'day':2})
    assert recorded_order_fallback({'warnings':[text]},{'day':1})
    assert not recorded_order_fallback({'warnings':['infeasible']},{'day':1})
