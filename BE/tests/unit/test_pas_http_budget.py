"""Actual CP budgets, fail-open and replan/thread isolation for opt-in HTTP PaS."""
from contextlib import nullcontext
from concurrent.futures import ThreadPoolExecutor
from types import SimpleNamespace
import importlib
import os

import pytest
from ortools.sat.python import cp_model
from BE.app.services import hint_phase1 as P, optimizer as O, objective
from BE.tests.unit.test_template_wiring import POIS, CELLS, _trip


@pytest.fixture(autouse=True)
def clean_pas(monkeypatch):
    monkeypatch.setenv("DAVEL_PAS_MIN_ELIGIBLE", "0")  # existing six-POI budget fixture
    for key in ("DAVEL_PAS_MODE", "DAVEL_PAS_MODEL", "DAVEL_PAS_M", "DAVEL_PAS_DELTA", "DAVEL_PAS_DET"):
        monkeypatch.delenv(key, raising=False)
    P.reset()
    yield
    P.reset()


def measured(monkeypatch, *, mode="model", scope=True, api=True, broken=False, nominal=5, allowed=True):
    monkeypatch.setenv("DAVEL_PAS_MODE", mode or "off")  # unset now means on
    ids=[p["poi_id"] for p in POIS[:6]]
    by={p["poi_id"]:p for p in POIS}
    trip=_trip(); spec=objective.build_spec(trip,profile="balanced")
    def score(*args, **kwargs):
        if broken: raise OSError("test unavailable scorer")
        return ids, {"model_sha256":"test"}
    monkeypatch.setattr(P,"_score_ordered",score)
    monkeypatch.setattr(O,"_greedy_hint",lambda *a,**k:None)
    if "DAVEL_PAS_M" not in os.environ:
        monkeypatch.setenv("DAVEL_PAS_M","3")
    seen=[]; solve=cp_model.CpSolver.Solve
    def observed(self,model,*args,**kwargs):
        seen.append(self.parameters.max_deterministic_time)
        return solve(self,model,*args,**kwargs)
    monkeypatch.setattr(cp_model.CpSolver,"Solve",observed)
    stubs=[O.StubPOI(pid,score=1+i,visit_min=20,open_min=480,close_min=1080) for i,pid in enumerate(ids)]
    with (P.api_search(5,allowed=allowed) if api else nullcontext()):
        with (P.context("budget",trip,[],by,CELLS) if scope else nullcontext()):
            out=O.optimize(stubs,{},O.StubTrip(480,1080),workers=1,timeout_s=5,
                           deterministic_time=objective.search_budget(nominal,spec),objective=spec)
    assert out["itinerary"] is not None
    assert len(seen)==1
    return seen[0]


def test_applied_main_search_is_nominal_three(monkeypatch):
    assert measured(monkeypatch)==pytest.approx(3.6)
    assert P.events()[-1]["nominal_det"]==pytest.approx(3)


@pytest.mark.parametrize("kwargs",[{"mode":""},{"broken":True},{"scope":False},{"allowed":False}])
def test_off_failed_skipped_keep_five(monkeypatch,kwargs):
    assert measured(monkeypatch,**kwargs)==pytest.approx(6)


@pytest.mark.parametrize("name,value",[("DAVEL_PAS_M","0"),("DAVEL_PAS_DELTA","99")])
def test_empty_or_nonrestrictive_region_keeps_five(monkeypatch,name,value):
    monkeypatch.setenv(name,value)
    assert measured(monkeypatch)==pytest.approx(6)
    assert not P.events()[-1]["applied"]


def test_configured_budget_is_objective_scaled(monkeypatch):
    monkeypatch.setenv("DAVEL_PAS_DET","2.5")
    assert measured(monkeypatch)==pytest.approx(3)


@pytest.mark.parametrize("value",["0","-1","nan","inf","invalid"])
def test_invalid_budget_keeps_normal_budget(monkeypatch,value):
    monkeypatch.setenv("DAVEL_PAS_DET",value)
    assert measured(monkeypatch)==pytest.approx(6)


@pytest.mark.parametrize("kwargs,expected",[({"api":False},6),({"nominal":.25},.3),({"nominal":3},3.6)])
def test_offline_diagnostics_and_refill_budgets_unchanged(monkeypatch,kwargs,expected):
    assert measured(monkeypatch,**kwargs)==pytest.approx(expected)


def test_disabled_region_does_not_mutate_model_or_load(monkeypatch):
    monkeypatch.setenv("DAVEL_PAS_MODE","model")
    monkeypatch.setattr(P,"_load",lambda *a:pytest.fail("replan loaded a model"))
    m=cp_model.CpModel();v={i:m.NewBoolVar(str(i)) for i in range(1,4)};before=str(m.Proto())
    with P.context("ambient",{},[],{},{}),P.disabled():
        assert P.apply(m,v,["a","b","c"],set(),[]) is None
    assert str(m.Proto())==before and P.events()==[] and not P.is_disabled()


def test_rolling_replan_blocks_ambient_pas_and_keeps_two(monkeypatch):
    mod=importlib.import_module("BE.app.services.replan")
    from BE.tests.unit.test_replan import fresh_state,POIS as rp,TRAVEL,TRIP
    original=mod.optimize;budgets=[]
    def checked(*args,**kwargs):
        assert P.is_disabled()
        budgets.append(kwargs["deterministic_time"])
        return original(*args,**kwargs)
    monkeypatch.setattr(mod,"optimize",checked)
    monkeypatch.setenv("DAVEL_PAS_MODE","model")
    with P.context("ambient",{},[],{},{}):
        mod.replan(fresh_state(),{"type":"rain","at":"13:00"},rp,TRAVEL,TRIP)
    assert budgets and all(x==pytest.approx(2.4) for x in budgets)
    assert not P.events()


# New app plans may use PaS; a replan of the rest of a trip never does.
@pytest.mark.parametrize("kind,disabled",[("plan",False),("replan",True)])
def test_lifecycle_replan_scope_enters_planner_thread(monkeypatch,kind,disabled):
    from BE.app.modules.planning_lifecycle import service as s
    monkeypatch.setattr(s,"legacy_itinerary",lambda *a,**k: {"disabled":P.is_disabled()})
    monkeypatch.setattr(s,"with_product_evidence",lambda result,*a:result)
    obj=s.PlanningLifecycleService(settings=SimpleNamespace(snapshot_name="test"))
    assert obj._run_legacy_planner(_trip(),3,kind)["disabled"] is disabled


def test_app_fast_budget_is_never_cut(monkeypatch):
    from BE.app.routers import itinerary as router
    monkeypatch.setenv("DAVEL_PAS_MODE","model")
    with P.api_search(router.PLAN_DETERMINISTIC_TIME):
        for det in (router.APP_PLAN_DETERMINISTIC_TIME,router.APP_DISTINCT_DETERMINISTIC_TIME):
            assert P.api_budget({"applied":True},det,None)==det


def test_itinerary_carries_replan_suppression_to_profile_threads(monkeypatch):
    from BE.app.routers import itinerary as router
    by={p["poi_id"]:p for p in POIS}
    prepared=dict(trip=_trip(),profile={},by_id=by,pois=POIS,allowed_by_id=by,cells=CELLS,
                  profile_drops=[],tpl_name="",retired_warnings=[],retrieval={"candidates":[]},ctx={},ranked=[],gps_report=None,
                  must_visit_conflicts=[])
    monkeypatch.setattr(router.retrieval_svc,"load_pois_json",lambda *a:POIS)
    monkeypatch.setattr(router.matrix_svc,"load_cells",lambda *a:CELLS)
    monkeypatch.setattr(router.plan_pipeline,"prepare",lambda *a,**k:prepared)
    seen=[]
    def solve(*a,**kwargs):
        seen.append(P.is_disabled());return {"activities":[],"passed":False}
    monkeypatch.setattr(router.plan_pipeline,"solve_prepared",solve)
    monkeypatch.setattr(router,"_retrieval_report",lambda *a:{})
    monkeypatch.setattr(router.select_svc,"register",lambda *a:None)
    with P.disabled():router.itinerary(router.ItineraryIn(trip=_trip()))
    assert seen==[True,True,True]


def test_api_context_is_thread_local_and_restored(monkeypatch):
    monkeypatch.setenv("DAVEL_PAS_MODE","model")
    def run(allowed):
        with P.api_search(5,allowed=allowed):
            return P.is_disabled(),P.api_budget({"applied":not P.is_disabled()},5,None)
    with ThreadPoolExecutor(max_workers=2) as executor:
        assert list(executor.map(run,[True,False]))==[(False,3),(True,5)]
    assert P.api_budget({"applied":True},5,None)==5 and not P.is_disabled()
