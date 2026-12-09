import hashlib
import sys
from collections import Counter
from unittest.mock import patch

from BE.app.services import objective, profiles
from BE.ml.objective import pool_pairs as pp, gen_pairs as gen
from BE.tests.unit.test_profile_objectives import COST_TRIP, COST_RANKED, COST_BY_ID, COST_CELLS


def test_pool_members_share_shown_extraction_and_gate():
    with patch.dict('os.environ', {'DAVEL_OBJECTIVE':'v1'}):
        p=profiles.build_plan('balanced',COST_TRIP,COST_RANKED,COST_BY_ID,COST_CELLS,
                              template='',workers=1,pool_size=6,deterministic_time=.2)
    assert p['_pool_plans']
    for member in p['_pool_plans']:
        assert member['passed']
        f=member['_features']
        assert abs(f['raw']['j']-f['solver_j'])<.03
        assert f['shown']['j']>=f['raw']['j']-1e-6
        assert member['_context']['stubs']
        assert set(objective.plan_features(member))==set(objective.FEATURES)


def test_default_v1_pool_members_skip_polish_but_pool_tool_can_enable_it(monkeypatch):
    calls=[]
    polish=profiles._polished
    monkeypatch.setattr(profiles,'_polished',lambda *args,**kwargs:
                        (calls.append(True),polish(*args,**kwargs))[1])
    monkeypatch.setenv('DAVEL_OBJECTIVE','v1')
    monkeypatch.delenv('DAVEL_OBJECTIVE_POLISH_POOL_PLANS',raising=False)
    profiles.build_plan('balanced',COST_TRIP,COST_RANKED,COST_BY_ID,COST_CELLS,
                        template='',workers=1,pool_size=6,deterministic_time=.2)
    assert len(calls)==1  # the primary plan is polished; pool members are not

    calls.clear()
    monkeypatch.setenv('DAVEL_OBJECTIVE_POLISH_POOL_PLANS','1')
    profiles.build_plan('balanced',COST_TRIP,COST_RANKED,COST_BY_ID,COST_CELLS,
                        template='',workers=1,pool_size=6,deterministic_time=.2)
    assert len(calls)>1


def test_pool_selection_split_and_coverage():
    plans=[]
    for i in range(5):
        f=dict.fromkeys(objective.FEATURES,0.)
        f.update(value=5.,ride=float(i),state=i*.01)
        plans.append({'view':{'stops':[],'totals':{}},'features':f,'j':5-i*.04})
    r={'id':'gv2-000100','trip':{},'plans':plans}
    counts=Counter()
    pairs=pp.select_pairs(r,counts,{},pp.request_split(r['id']))
    assert len(pairs)==3
    assert len({p['pair_id'] for p in pairs})==3
    assert counts['tau']==3
    assert all(p['split']==pp.request_split(r['id']) for p in pairs)
    assert all(p['normalized_diff']['tau']>0 for p in pairs)
    assert pairs==pp.select_pairs(r,Counter(),{},pp.request_split(r['id']))
    assert pp.select_pairs({**r,'plans':[plans[0],plans[0]]},Counter(),{},'train')==[]
    bucket=int(hashlib.sha256(('objective-bt-42:'+r['id']).encode()).hexdigest(),16)%10000
    assert pp.request_split(r['id'])==('train' if bucket<6000 else 'validation' if bucket<8000 else 'test')


def test_pool_selection_minimum_abs_delta_j_floor():
    plans=[]
    for i, j in enumerate((5.,4.98,4.9,4.89)):
        f=dict.fromkeys(objective.FEATURES,0.)
        f.update(value=5.,ride=float(i),state=i*.01)
        plans.append({'view':{'stops':[],'totals':{}},'features':f,'j':j})
    result={'id':'gv2-000101','trip':{},'plans':plans}
    stats={}
    selected=pp.select_pairs(result,Counter(),{},'train',min_abs_dj=.05,stats=stats)
    assert selected
    assert all(abs(p['delta_j_v1']) >= .05 for p in selected)
    assert not stats['skipped_by_min_abs_dj']

    result['plans']=[{**p,'j':5.-i*.01} for i,p in enumerate(plans)]
    stats={}
    assert pp.select_pairs(result,Counter(),{},'train',min_abs_dj=.05,stats=stats)==[]
    assert stats['candidate_pairs'] > 0 and stats['eligible_pairs'] == 0
    assert stats['skipped_by_min_abs_dj']


def test_pool_floor_uses_centre_j_and_keeps_both_deltas():
    plans=[]
    for i in range(4):
        f=dict.fromkeys(objective.FEATURES,0.)
        f.update(value=5.,ride=float(i),state=i*.01)
        plans.append({'view':{'stops':[],'totals':{}},'features':f,'j':5-i*.01,
                      'j_v1':5-i*.1,'j_centre':5-i*.01})
    result={'id':'gv2-000102','trip':{},'plans':plans}
    stats={}
    assert pp.select_pairs(result,Counter(),{},'train',.05,stats)==[]
    assert stats['skipped_by_min_abs_dj']
    result['plans']=[{**p,'j_centre':p['j_v1']} for p in plans]
    selected=pp.select_pairs(result,Counter(),{},'train',.05,{})
    assert selected and all(abs(p['delta_j_centre'])>=.05 for p in selected)
    assert all(abs(p['delta_j_v1'])>=.05 for p in selected)


def test_batch2_ids_start_after_batch1_and_exclude_test_and_pilot():
    records=[{'id':f'gv2-{i:06d}'} for i in range(1,11)]
    selected,after=pp.select_batch_records(records,{'gv2-000006'},
                                           {'gv2-000002','gv2-000004'},
                                           {'gv2-000003','gv2-000005'},3)
    assert after=='gv2-000005'
    assert [r['id'] for r in selected]==['gv2-000007','gv2-000008','gv2-000009']


def test_pool_generator_cli_forwards_floor_and_batch_exclusions(monkeypatch):
    monkeypatch.setattr(sys,'argv',['gen_pairs.py','repo','data','test_ids','pairs.jsonl',
                                   '120','2','--mode','pool','--min-abs-dj','.03',
                                   '--exclude-manifest','batch1.manifest.json',
                                   '--batch-name','Batch 2'])
    with patch.object(pp,'run') as run:
        gen.main()
    assert run.call_args.args==('repo','data','test_ids','pairs.jsonl','120','2',
                                '--min-abs-dj','.03','--exclude-manifest',
                                'batch1.manifest.json','--batch-name','Batch 2')


def test_perturb_frozen_generator_cli_forwards_mode_options(monkeypatch):
    monkeypatch.setattr(sys,'argv',['gen_pairs.py','repo','data','test_ids','pairs.jsonl',
                                   '120','2','--mode','perturb-frozen','--coefs','meal_scale,rest_scale',
                                   '--center-weights','centre.json','--bonus-factor','2.5'])
    with patch.object(pp,'run') as run:
        gen.main()
    assert run.call_args.args==('repo','data','test_ids','pairs.jsonl','120','2',
        '--coefs','meal_scale,rest_scale','--center-weights','centre.json',
        '--bonus-factor','2.5','--sampling-mode','perturb-frozen')


def test_batch_selection_excludes_union_of_previous_batches():
    records=[{'id':f'gv2-{i:06d}'} for i in range(1,12)]
    selected,after=pp.select_batch_records(records,set(),{'gv2-000002'},
        {'gv2-000003','gv2-000005','gv2-000007'},2)
    assert after=='gv2-000007'
    assert [r['id'] for r in selected]==['gv2-000008','gv2-000009']

def test_pool_collection_filters_band_duplicates_and_failed_gate():
    def plan(ids,j,passed=True):
        return {'activities':[{'poi_id':p} for p in ids], 'j':j, 'passed':passed}
    a=plan(['a','b'],10)
    a['_pool_plans']=[plan(['a','b'],9.99),plan(['c','d'],9.8),
                      plan(['e','f'],9.4),plan(['g','h'],20,False)]
    def audit(p):
        return {'has_plan':True,'gate_passed':p['passed'],'raw_error':0.,
                'raw_j':p['j'],'final_j':p['j'],
                'final_features':dict.fromkeys(objective.FEATURES,0.)}
    with patch.object(gen,'solve_plan',return_value=({},a)) as solve, \
         patch.object(gen,'audit_plan',side_effect=audit), \
         patch.object(gen,'view',side_effect=lambda p:{'stops':p['activities']}):
        r=pp.collect({'id':'x'})
    assert solve.call_args.kwargs['pool_size']==6
    assert len(r['plans'])==2
    assert all(p['j']>=9.5 for p in r['plans'])
    assert any(not p['gate_passed'] for p in r['audits'])
