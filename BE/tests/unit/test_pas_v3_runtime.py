"""Schema 3 preserves schema 2 and carries real day/type inputs fail-open."""
import hashlib
import json
import numpy as np
import pytest
from ortools.sat.python import cp_model
from BE.app.services import hint_phase1 as P
from BE.ml.pas import features as F
from BE.ml.pas.features_v2 import FEATURES_V2, rows_v2
from BE.ml.pas.features_v3 import FEATURES_V3, rows_v3
from BE.tests.unit.test_template_wiring import CELLS, POIS, _trip
from BE.tests.unit.test_pas_v2_runtime import _make_tiny_lgbm_v2_dir

@pytest.mark.parametrize('plan_type',['savings','balanced','experience'])
def test_absent_optional_context_and_type(plan_type):
    by={p['poi_id']:p for p in POIS}; ids=list(by)[:6]
    trip={**_trip(days=1),'must_visit':[],'activities':[]}
    vocab=F.base.build_vocab(POIS); ranked=[[p,1.] for p in ids]
    got,x=rows_v3(trip,{},ranked,ids,by,CELLS,vocab,plan_type=plan_type)
    assert got==ids and x.shape==(len(ids),91)
    idx={n:i for i,n in enumerate(FEATURES_V3)}
    for name in ['origin_minutes','origin_same_zone','min_to_must','same_zone_as_must','wish_hits']:
        for prefix in ['pool_rank_','pool_z_']: assert np.all(x[:,idx[prefix+name]]==-1)
    assert np.all(x[:,idx['plan_type_'+plan_type]]==1)
    assert np.all(x[:,-3:].sum(axis=1)==1)

def test_resume_effective_day_window_and_origin():
    by={p['poi_id']:p for p in POIS}; ids=list(by)[:6]; vocab=F.base.build_vocab(POIS)
    trip={**_trip(days=2),'resume':{'start_time':'14:00','origin_id':ids[0]}}
    _,x=rows_v3(trip,{},[[p,1] for p in ids],ids,by,CELLS,vocab,plan_type='balanced')
    assert np.all(x[:,FEATURES_V3.index('start_min')]==840)
    assert x[0,FEATURES_V3.index('origin_minutes')]==0
    day={**trip,'start_time':'09:00','origin_id':ids[1]}
    _,y=rows_v3(trip,{},[[p,1] for p in ids],ids,by,CELLS,vocab,plan_type='balanced',day_trip=day,day_index=2)
    assert np.all(y[:,FEATURES_V3.index('start_min')]==540)
    assert y[1,FEATURES_V3.index('origin_minutes')]==0

def test_schema3_model_load_and_runtime(tmp_path,monkeypatch):
    monkeypatch.setenv('DAVEL_PAS_MIN_ELIGIBLE','0')  # tiny schema fixture, not the guard boundary
    import lightgbm as lgb
    by={p['poi_id']:p for p in POIS}; ids=list(by)[:6]; vocab=F.base.build_vocab(POIS)
    rng=np.random.default_rng(5); x=rng.normal(size=(40,91)); y=np.array([0,1]*20)
    model=lgb.LGBMClassifier(n_estimators=3,num_leaves=4,min_child_samples=3,n_jobs=1,verbosity=-1).fit(x,y)
    model.booster_.save_model(str(tmp_path/'model.txt'))
    meta={'schema':3,'features':list(FEATURES_V3),'vocab':vocab,'model_kind':'lgbm_binary',
          'model_sha256':hashlib.sha256((tmp_path/'model.txt').read_bytes()).hexdigest()}
    (tmp_path/'meta.json').write_text(json.dumps(meta),encoding='utf-8')
    P._load.cache_clear(); monkeypatch.setenv('DAVEL_PAS_MODEL',str(tmp_path)); monkeypatch.setenv('DAVEL_PAS_MODE','model')
    m=cp_model.CpModel(); visit={i:m.NewBoolVar(p) for i,p in enumerate(ids,1)}
    with P.context('q',_trip(days=1),[[p,1] for p in ids],by,CELLS,plan_type='experience'):
        ev=P.apply(m,visit,ids,set(),[])
    assert ev['applied'] and ev['model_sha256']==meta['model_sha256']
    # A schema-3 model must refuse unknown/missing type and leave CP model intact.
    m=cp_model.CpModel(); visit={i:m.NewBoolVar(p) for i,p in enumerate(ids,1)}; before=str(m.Proto())
    with P.context('q',_trip(days=1),[[p,1] for p in ids],by,CELLS):
        ev=P.apply(m,visit,ids,set(),[])
    assert not ev['applied'] and 'Unknown structural' in ev['error'] and str(m.Proto())==before

@pytest.mark.parametrize('key,value',[('DAVEL_PAS_M','bad'),('DAVEL_PAS_DELTA','-1'),('DAVEL_PAS_MODE','bad')])
def test_invalid_configuration_is_fail_open(monkeypatch,key,value):
    monkeypatch.setenv('DAVEL_PAS_MODE','model');monkeypatch.setenv(key,value)
    m=cp_model.CpModel();v={1:m.NewBoolVar('x')};before=str(m.Proto())
    with P.context('q',_trip(days=1),[],{},{}): ev=P.apply(m,v,['x'],set(),[])
    assert not ev['applied'] and str(m.Proto())==before
