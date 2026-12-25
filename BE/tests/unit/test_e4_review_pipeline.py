import pytest
from BE.app.services import plan_pipeline, profiles, gate
from BE.tests.unit.test_template_wiring import POIS,CELLS,_trip


@pytest.mark.parametrize('pid,profile',[('beach1',{'party_type':'solo','pace':2,'fitness':2,'must_avoid':['beach']}),
                                     ('bar1',{'party_type':'family','pace':2,'fitness':2})])
def test_real_profile_and_template_override_survive_to_gate(pid,profile,monkeypatch):
    monkeypatch.setenv('DAVEL_OBJECTIVE','v2_candidate_e4')
    raw=_trip('18:00','21:00',must_visit=[pid],must_visit_override=[pid.upper()],profile=profile)
    prepared=plan_pipeline.prepare(raw,POIS,CELLS,fetch_weather=False)
    plan=plan_pipeline.solve_prepared(prepared,workers=1,timeout_s=5,deterministic_time=.2,diagnose=False)
    assert pid in {a['poi_id'] for a in plan['activities']}
    report=gate.report(plan,plan_pipeline.requested_trip(prepared),prepared['allowed_by_id'],prepared['cells'])
    assert report['checks']['HCS'] and report['checks']['PROFILE_SAFE']
    assert plan['request_complete'] is True


def test_gone_must_is_not_reintroduced_by_final_audit():
    prepared=plan_pipeline.prepare(_trip(must_visit=['beach1']),POIS,CELLS,fetch_weather=False)
    plan=plan_pipeline.solve_prepared(prepared,builder=lambda **kw:{'activities':[], 'passed':True,
        '_dropped_must':['beach1'],'_context':{'trip':{**kw['trip'],'must_visit':[]}}})
    assert plan['passed'] is True
    assert plan['resolved_constraints']['must_visit']==[]
    assert plan['request_complete'] is False


def test_profile_gate_keeps_allergy_rule_without_explicit_override():
    pois={'p':{'poi_id':'p','name':'Seafood place','cat':'restaurant','tags':['seafood']}}
    trip={'profile':{'allergy':['seafood']}}
    assert not gate.check_profile_safe({'activities':[{'poi_id':'p'}]},trip,pois,{})['passed']
