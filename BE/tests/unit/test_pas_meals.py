"""Restaurant reservations use the model ordering and never shrink the guard count."""
import pytest
from ortools.sat.python import cp_model
from BE.app.services import hint_phase1 as P

@pytest.fixture(autouse=True)
def clean(monkeypatch):
    for key in ['DAVEL_PAS_MODE','DAVEL_PAS_MEAL_KEEP','DAVEL_PAS_MIN_ELIGIBLE','DAVEL_PAS_M','DAVEL_PAS_DELTA']:
        monkeypatch.delenv(key,raising=False)
    P.reset()
    yield
    P.reset()

def apply(monkeypatch,restaurant_positions,n=40,protected=(),trip=None):
    ids=[f'p{i}' for i in range(n)]
    by={p:{'poi_id':p,'cat':'restaurant' if i in restaurant_positions else 'park'} for i,p in enumerate(ids)}
    monkeypatch.setattr(P,'_score_ordered',lambda *a,**k:(ids,{'model_sha256':'meals-test'}))
    m=cp_model.CpModel();v={i:m.NewBoolVar(p) for i,p in enumerate(ids,1)}
    with P.context('meals',trip or {},[],by,{}):event=P.apply(m,v,ids,set(protected),[])
    return event,ids

def test_top_three_restaurants_cannot_enter_s0_and_size_stays_m(monkeypatch):
    e,ids=apply(monkeypatch,[0,1,2,3,4,5])
    # All six restaurants would otherwise fall in the first28 low-score slots.
    assert e['meal_kept']==['p3','p4','p5']
    assert not set(e['meal_kept']) & set(e['s0'])
    assert e['s0_size']==28 and set(e['s0'])==set(ids[:31])-{'p3','p4','p5'}

@pytest.mark.parametrize('count',[0,1,2,3])
def test_at_most_three_restaurants_are_all_kept(monkeypatch,count):
    e,_=apply(monkeypatch,list(range(count)))
    assert e['meal_kept']==[f'p{i}' for i in range(count)]
    assert not set(e['meal_kept']) & set(e['s0']) and e['s0_size']==28

def test_zero_is_exact_old_s0(monkeypatch):
    monkeypatch.setenv('DAVEL_PAS_MEAL_KEEP','0');e,ids=apply(monkeypatch,list(range(15)))
    assert e['meal_kept']==[] and set(e['s0'])==set(ids[:28])

def test_guard_counts_before_reserving_restaurants(monkeypatch):
    e,_=apply(monkeypatch,[0,1,2],n=38)
    assert e['applied'] and e['s0_size']==28 and len(e['meal_kept'])==3
    e,_=apply(monkeypatch,[0,1,2],n=37)
    assert not e['applied'] and e['reason']=='small_pool' and e['eligible']==37 and e['meal_kept']==[]

def test_protected_restaurant_is_never_in_s0(monkeypatch):
    e,_=apply(monkeypatch,[0,1,2,3,4],n=40,protected=['p4'])
    assert e['meal_kept']==['p1','p2','p3'] and 'p4' not in e['s0']

def test_s0_caps_when_not_enough_candidates_remain(monkeypatch):
    e,_=apply(monkeypatch,list(range(20)))
    assert e['s0_size']==28
    monkeypatch.setenv('DAVEL_PAS_M','40');e,_=apply(monkeypatch,list(range(20)))
    assert e['s0_size']==37 and e['applied']

@pytest.mark.parametrize('value',['bad','-1'])
def test_invalid_keep_fails_open(monkeypatch,value):
    monkeypatch.setenv('DAVEL_PAS_MEAL_KEEP',value);e,_=apply(monkeypatch,[0,1,2])
    assert not e['applied'] and e['error']

def test_group_picks_are_never_in_s0(monkeypatch):
    e,_=apply(monkeypatch,[],trip={'soft_poi_weights':{'p0':3,'p5':1}})
    assert e['s0_size']==28 and not {'p0','p5'} & set(e['s0'])
