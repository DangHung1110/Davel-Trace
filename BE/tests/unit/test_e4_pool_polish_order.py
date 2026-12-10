from copy import deepcopy
import pytest
from BE.app.services import profiles
from BE.tests.unit.test_template_wiring import _poi


@pytest.mark.parametrize('mode,expected_calls',[('v2_candidate_e4',2),('v1',1)])
def test_pool_polish_uses_member_order_not_argmax(mode,expected_calls,monkeypatch):
    monkeypatch.setenv('DAVEL_OBJECTIVE',mode)
    monkeypatch.delenv('DAVEL_OBJECTIVE_POLISH_POOL_PLANS',raising=False)
    pois=[_poi(k,cat,visit=15) for k,cat in [('a','temple'),('b','museum'),('c','beach'),('d','market')]]
    by={p['poi_id']:p for p in pois}
    cells={f'{a}->{b}':{'minutes':1,'km':.1} for a in by for b in by if a!=b}
    def acts(ids):
        return [{'poi_id':p,'start':s,'end':e} for p,s,e in zip(ids,['08:00','08:30','09:00'],['08:15','08:45','09:15'])]
    raw=acts(['a','b','c']);member=acts(['b','a','d'])
    out={'status':'optimal','itinerary':{'activities':raw},'pool':[{'activities':member,'poi_ids':['b','a','d'],'objective':10}],
         'objective':11,'pool_stats':{}}
    monkeypatch.setattr(profiles,'optimize',lambda *a,**kw:deepcopy(out))
    calls=[]
    original=profiles._polished
    def polished(acts,stubs,travel,trip,limits,order,*a,**kw):
        calls.append(list(order))
        return original(acts,stubs,travel,trip,limits,order,*a,**kw)
    monkeypatch.setattr(profiles,'_polished',polished)
    result=profiles.build_plan('balanced',{'start_time':'08:00','end_time':'10:00','budget':1000000,'must_visit':[],
                                   'avoid':[],'activities':[]},[{'poi_id':p} for p in by],by,cells,template='',pool_size=2)
    assert len(calls)==expected_calls
    if mode=='v2_candidate_e4':
        assert ('b','a') in calls[1] and ('a','b') not in calls[1]
        assert result['solution_pool']['polish']['attempted']==1
    else:
        assert 'polish' not in result['solution_pool']


def test_polish_fallback_is_logged(monkeypatch,caplog):
    monkeypatch.setattr(profiles.route_order,'best_order',lambda *a,**kw:None)
    acts=[{'poi_id':'a'},{'poi_id':'b'}]
    with caplog.at_level('INFO',logger=profiles.__name__):
        result=profiles._polished(acts,[],{}, {'start_time':'08:00','end_time':'10:00'}, {},[],{}, {})
    assert result is acts
    assert 'plan_polish_fallback reason=no_feasible_order' in caplog.text
