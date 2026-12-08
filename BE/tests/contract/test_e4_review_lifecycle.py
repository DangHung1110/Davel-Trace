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
