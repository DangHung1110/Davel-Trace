"""Training-derived small-pool boundary, protected POIs and real CP budgets."""
import pytest
from ortools.sat.python import cp_model
from BE.app.services import hint_phase1 as P, objective, optimizer as O
from BE.tests.unit.test_template_wiring import _trip


@pytest.fixture(autouse=True)
def clean(monkeypatch):
    for key in ['DAVEL_PAS_MODE','DAVEL_PAS_MIN_ELIGIBLE','DAVEL_PAS_M','DAVEL_PAS_DELTA','DAVEL_PAS_DET']:
        monkeypatch.delenv(key,raising=False)
    P.reset()
    yield
    P.reset()


def run(monkeypatch,n,protected_count=0):
    monkeypatch.setenv('DAVEL_PAS_MODE','model')
    ids=[f'p{i}' for i in range(n+protected_count)];protected=set(ids[:protected_count])
    monkeypatch.setattr(P,'_score_ordered',lambda *a,**kw:(ids,{'model_sha256':'boundary-test'}))
    model=cp_model.CpModel();visit={i:model.NewBoolVar(pid) for i,pid in enumerate(ids,1)}
    before=str(model.Proto());trip=_trip();spec=objective.build_spec(trip,profile='balanced')
    with P.api_search(5),P.context('small-pool',trip,[],{},{}):
        event=P.apply(model,visit,ids,protected,[])
        budget=P.api_budget(event,objective.search_budget(5,spec),spec)
    return event,budget,before,str(model.Proto())


def test_37_eligible_skips_region_and_keeps_normal_budget(monkeypatch):
    event,budget,before,after=run(monkeypatch,37,protected_count=2)
    assert event['reason']=='small_pool' and event['eligible']==37 and event['threshold']==38
    assert not event['applied'] and event['s0']==[] and before==after
    assert budget==pytest.approx(6) and event['nominal_det']==pytest.approx(5)


def test_38_eligible_applies_default_m28(monkeypatch):
    event,budget,before,after=run(monkeypatch,38,protected_count=2)
    assert event['applied'] and event['s0_size']==28 and len(set(event['s0']))==28
    assert not (set(event['s0']) & {'p0','p1'}) and before!=after
    assert budget==pytest.approx(3.6)


@pytest.mark.parametrize('threshold,applied',[(37,True),(39,False),(0,True)])
def test_env_override(monkeypatch,threshold,applied):
    monkeypatch.setenv('DAVEL_PAS_MIN_ELIGIBLE',str(threshold))
    event,budget,_,_=run(monkeypatch,38 if threshold==39 else 37)
    assert event['applied'] is applied
    assert budget==pytest.approx(3.6 if applied else 6)


@pytest.mark.parametrize('value',['bad','-1'])
def test_invalid_threshold_is_fail_open(monkeypatch,value):
    monkeypatch.setenv('DAVEL_PAS_MIN_ELIGIBLE',value)
    event,budget,before,after=run(monkeypatch,40)
    assert not event['applied'] and event['error'] and before==after and budget==pytest.approx(6)


def test_off_ignores_threshold_and_keeps_normal_solve(monkeypatch):
    monkeypatch.setenv('DAVEL_PAS_MODE','off')
    monkeypatch.setenv('DAVEL_PAS_MIN_ELIGIBLE','bad')
    monkeypatch.setattr(P,'_score_ordered',lambda *a,**k:pytest.fail('PaS off scored candidates'))
    seen=[];original=cp_model.CpSolver.Solve
    def solve(self,model,*a,**k):
        seen.append(self.parameters.max_deterministic_time);return original(self,model,*a,**k)
    monkeypatch.setattr(cp_model.CpSolver,'Solve',solve)
    with P.api_search(5),P.context('off',_trip(),[],{},{}):
        out=O.optimize([O.StubPOI('p',score=1,visit_min=20,open_min=480,close_min=1080)],{},O.StubTrip(480,1080),workers=1,timeout_s=5,deterministic_time=6)
    assert out['itinerary'] is not None and seen==[6] and P.events()==[]
