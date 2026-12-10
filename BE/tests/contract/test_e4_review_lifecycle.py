from BE.tests.contract.test_planning_lifecycle_api import lifecycle, _planner
from BE.app.modules.planning_lifecycle.service import PlanningLifecycleService
from BE.app.services import plan_pipeline
from BE.tests.unit.test_template_wiring import POIS, CELLS
from BE.app.db.session import session_scope
from BE.app.db.models import TripModel


def test_profile_dropped_must_does_not_discard_product_alternative(lifecycle):
    original,owner,_,trip_id,url=lifecycle
    with session_scope(url) as session:
        saved=session.get(TripModel,trip_id)
        saved.profile_snapshot={**saved.profile_snapshot,'must_avoid':['beach']}
    def calculate(trip,target,kind):
        prepared=plan_pipeline.prepare(trip,POIS,CELLS,fetch_weather=False)
        plan=plan_pipeline.solve_prepared(prepared,builder=lambda **kw:{
            **_planner(trip,1,kind)['plans'][0], '_context':{'trip':kw['trip']}})
        plan['warnings']=prepared['retired_warnings']
        return {'plans':[plan]}
    service=PlanningLifecycleService(original.settings,planner=calculate)
    result=service.create_planning_request(owner,trip_id,'profile-drop-review',target_count=1,
        constraint_overrides={'must_visit':['beach1']})
    assert result['returned_count']==1
    assert any('beach1' in w for w in result['alternatives'][0]['plan']['warnings'])


def test_override_is_accepted_and_reaches_trip(lifecycle):
    original,owner,_,trip_id,_=lifecycle
    captured=[]
    def calculate(trip,target,kind):
        captured.append(trip)
        return _planner(trip,target,kind)
    service=PlanningLifecycleService(original.settings,planner=calculate)
    service.create_planning_request(owner,trip_id,'override-review',target_count=1,
        constraint_overrides={'must_visit_override':['beach1']})
    assert captured[0]['must_visit_override']==['beach1']


def test_planning_request_keeps_objective_metadata(lifecycle,monkeypatch):
    original,owner,_,trip_id,_=lifecycle
    monkeypatch.setenv('DAVEL_OBJECTIVE','v2_candidate_e4')
    result=original.create_planning_request(owner,trip_id,'objective-review',target_count=1)
    assert result['objective']['mode']=='v2_candidate_e4'
    monkeypatch.setenv('DAVEL_OBJECTIVE','v1')
    from uuid import UUID
    assert original.get_request(owner,UUID(result['request_id']))['objective']==result['objective']


def test_lifecycle_timeout_is_env_configurable(lifecycle,monkeypatch):
    import BE.app.modules.planning_lifecycle.service as S
    service,*_=lifecycle
    captured=[]
    class Executor:
        def __init__(self,**kw):pass
        def submit(self,*a,**kw):return self
        def result(self,timeout):captured.append(timeout);return {'plans':[]}
        def shutdown(self,**kw):pass
    monkeypatch.setattr(S,'ThreadPoolExecutor',Executor)
    monkeypatch.setattr(S,'with_product_evidence',lambda p,*a:p)
    monkeypatch.setenv('DAVEL_PLANNING_TIMEOUT_S','123.5')
    service._run_legacy_planner({'trip_id':'t','budget':1000000},1,'plan')
    assert captured==[123.5]


def test_override_openapi_is_additive_and_still_forbids_unknown_fields():
    from BE.app.main import app
    from BE.app.modules.planning_lifecycle.api import ConstraintOverrides
    schema=app.openapi()['components']['schemas']['ConstraintOverrides']
    assert schema['properties']['must_visit_override']['type']=='array'
    assert schema['properties']['must_visit_override']['maxItems']==20
    assert schema['additionalProperties'] is False
    assert ConstraintOverrides().must_visit_override==[]
