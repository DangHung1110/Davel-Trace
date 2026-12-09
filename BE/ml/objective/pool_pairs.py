"""Pool collection, deterministic active-pair selection and blinded batch exports."""
import hashlib
import itertools
import json
import math
import multiprocessing as mp
import os
from pathlib import Path
import statistics
import time
from collections import Counter

from BE.app.services import objective, pool as pool_svc
from BE.ml.objective import gen_pairs as gen


def init_worker(repo, config, folder, center_path):
    gen.ev.init(repo, config, folder)
    os.environ['DAVEL_OBJECTIVE'] = center_path
    os.environ['DAVEL_OBJECTIVE_POLISH_POOL_PLANS'] = '1'


def _finite_nonnegative(value):
    if isinstance(value, dict): return all(_finite_nonnegative(v) for v in value.values())
    if isinstance(value, list): return all(_finite_nonnegative(v) for v in value)
    if isinstance(value, (int, float)): return math.isfinite(value) and value >= 0
    return True


def collect_job(job):
    mode, rec, center, center_path, folder, provenance, coef, factor = job
    if mode == 'pool': return collect(rec)
    start=time.monotonic()
    changed=dict(center); changed[coef]=center[coef]*factor
    weights_dir=Path(folder)/'weights'; weights_dir.mkdir(exist_ok=True)
    path=weights_dir/f"{rec['id']}-{coef}-{factor:g}.json"
    path.write_text(json.dumps(changed,sort_keys=True),encoding='utf-8')
    trip,a=gen.solve_plan(rec)
    old=os.environ.get('DAVEL_OBJECTIVE')
    try:
        os.environ['DAVEL_OBJECTIVE']=str(path)
        _,b=gen.solve_plan(rec)
    finally:
        if old is None: os.environ.pop('DAVEL_OBJECTIVE',None)
        else: os.environ['DAVEL_OBJECTIVE']=old
    aa,bb=gen.audit_plan(a),gen.audit_plan(b)
    feature={'dup_same_site':'same_site','dup_umbrella':'umbrella','dup_market':'market',
             'dup_dish':'dish','meal_crowd':'meal_crowd','meal_scale':'meal',
             'rest_scale':'rest','pace_scale':'pace'}[coef]
    valid=lambda x: x['has_plan'] and x['gate_passed'] and abs(x['raw_error'])<=gen.RAW_TOLERANCE and x['final_j']>=x['raw_j']-1e-6
    stops=lambda p:[s['poi_id'] for s in p.get('activities',[])]
    kept=(valid(aa) and valid(bb) and abs(aa['final_features'].get(feature,0)-bb['final_features'].get(feature,0))>1e-8 and stops(a)!=stops(b))
    v1=objective.weights('v1'); specs=[objective.build_spec(trip,w=w,profile='balanced') for w in (center,changed,v1)]
    j=lambda audit,spec: objective.objective_value(audit['final_features'],spec)
    pair=None
    if kept:
        fa,fb=aa['final_features'],bb['final_features']
        pair={'schema_version':gen.SCHEMA_VERSION,'id':rec['id'],'pair_id':f"{rec['id']}:perturb-frozen:{coef}",
              'split':request_split(rec['id']),'trip':trip,'context':{**provenance,'weather':'offline_prior_no_forecast',
              'generation_mode':'perturb-frozen','coefficient':coef,'factor':factor},
              'A':gen.view(a),'B':gen.view(b),'fA':fa,'fB':fb,
              'delta_j_centre':j(aa,specs[0])-j(bb,specs[0]),
              'delta_j_perturbed':j(aa,specs[1])-j(bb,specs[1]),
              'delta_j_v1':j(aa,specs[2])-j(bb,specs[2]),
              'perturbed':{coef:factor}}
        from BE.ml.objective.train_bt import design
        _,x=design(pair,'base',v1)
        pair['learnable_diff']={k:v1[k]*v for k,v in zip(gen.COEFS,x)}
    audits=[{**aa,'learnable_diff':{}},{**bb,'learnable_diff':{}}]
    return {'id':rec['id'],'trip':trip,'plans':[],'audits':audits,'pairs':[pair] if pair else [],
            'elapsed_s':round(time.monotonic()-start,3),'generation_mode':'perturb-frozen',
            'status':'kept' if kept else 'filtered','frozen_coefficient':coef}


def request_split(request_id):
    bucket = int(hashlib.sha256(('objective-bt-42:' + request_id).encode()).hexdigest(), 16) % 10000
    return 'train' if bucket < 6000 else 'validation' if bucket < 8000 else 'test'


def pilot_ids(data):
    paths = sorted((Path(data).resolve().parent / 'objective_learning').glob('*/*.manifest.json'))
    ids = set()
    for path in paths:
        meta = json.loads(path.read_text(encoding='utf-8'))
        if meta.get('purpose') == 'pilot_development_only_not_final_test':
            ids.update(meta.get('request_ids', []))
    if not ids:
        raise ValueError('No pilot manifests found; cannot freeze pilot exclusions')
    return ids, paths


def select_batch_records(records, test_ids, pilot_request_ids, previous_request_ids, count):
    test_ids, pilot_request_ids = set(test_ids), set(pilot_request_ids)
    previous_request_ids = set(previous_request_ids)
    after_id = max(pilot_request_ids | previous_request_ids)
    excluded = test_ids | pilot_request_ids | previous_request_ids
    todo = [r for r in sorted(records, key=lambda row: row['id'])
            if r['id'] > after_id and r['id'] not in excluded][:count]
    if len(todo) != count:
        raise ValueError('Not enough eligible requests after previous batch')
    return todo, after_id


def collect(rec):
    start = time.monotonic()
    trip, plan = gen.solve_plan(rec, pool_size=6)
    v1 = objective.weights('v1')
    v1_spec = objective.build_spec(trip, w=v1, profile='balanced')
    plans = [plan, *plan.get('_pool_plans', [])]
    audits, valid = [], []
    for p in plans:
        audit = gen.audit_plan(p)
        if audit['has_plan']:
            audit['j_v1'] = objective.objective_value(audit['final_features'], v1_spec)
        audits.append(audit)
        if (audit['has_plan'] and audit['gate_passed']
                and abs(audit['raw_error']) <= gen.RAW_TOLERANCE
                and audit['final_j'] >= audit['raw_j'] - 1e-6):
            valid.append({'objective': audit['final_j'], 'plan': p, 'audit': audit,
                          'poi_ids': [a['poi_id'] for a in p['activities']]})
    # Reuse planner MMR, then enforce the task's stricter set/quality filters.
    selected = []
    best = max((p['objective'] for p in valid), default=0)
    for item in pool_svc.mmr_select(valid, k=len(valid)):
        if item['objective'] < .95 * best - 1e-9:
            continue
        if any(pool_svc.jaccard(set(item['poi_ids']), set(p['poi_ids'])) > .8 + 1e-9
               for p in selected):
            continue
        selected.append(item)
        if len(selected) == 6:
            break
    views = [{'view': gen.view(p['plan']), 'features': p['audit']['final_features'],
              'j': p['objective'], 'j_centre': p['audit']['final_j'],
              'j_v1': p['audit']['j_v1']} for p in selected]
    return {'id': rec['id'], 'trip': trip, 'plans': views, 'audits': audits,
            'generation_mode': 'pool',
            'elapsed_s': round(time.monotonic() - start, 3)}


def select_pairs(result, counts, provenance, split, min_abs_dj=.03, stats=None):
    from BE.ml.objective.train_bt import design
    if not math.isfinite(min_abs_dj) or min_abs_dj < 0:
        raise ValueError('min_abs_dj must be a finite nonnegative number')
    stats = stats if stats is not None else {}
    candidates = []
    base = objective.weights('v1')
    for i, j in itertools.combinations(range(len(result['plans'])), 2):
        a, b = result['plans'][i], result['plans'][j]
        delta_center = a.get('j_centre', a['j']) - b.get('j_centre', b['j'])
        delta_v1 = a.get('j_v1', a['j']) - b.get('j_v1', b['j'])
        pair = {'schema_version': gen.SCHEMA_VERSION, 'id': result['id'],
                'pair_id': f"{result['id']}:pool:{i}-{j}", 'split': split,
                'trip': result['trip'], 'context': {**provenance,
                    'weather': 'offline_prior_no_forecast',
                    'generation_mode': result.get('generation_mode', 'pool')},
                'A': a['view'], 'B': b['view'], 'fA': a['features'], 'fB': b['features'],
                'delta_j_v1': delta_v1, 'delta_j_centre': delta_center}
        _, x = design(pair, 'base', base)
        diff = [base[k] * v for k, v in zip(gen.COEFS, x)]
        if not any(abs(v) > 1e-8 for v in diff):
            continue
        pair['learnable_diff'] = dict(zip(gen.COEFS, diff))
        candidates.append(pair)
    eligible = [p for p in candidates if abs(p['delta_j_centre']) >= min_abs_dj]
    stats.update(candidate_pairs=len(candidates), eligible_pairs=len(eligible),
                 skipped_by_min_abs_dj=bool(candidates) and not eligible)
    if not eligible:
        return []
    candidates = eligible
    scales = {k: max((abs(p['learnable_diff'][k]) for p in candidates), default=0)
              for k in gen.COEFS}
    selected = []
    while candidates and len(selected) < 3:
        def score(pair):
            normalized = {k: abs(v) / scales[k] if scales[k] > 1e-8 else 0
                          for k, v in pair['learnable_diff'].items()}
            gain = sum(v / (1 + counts[k]) for k, v in normalized.items())
            # Near ties with broad, large coefficient-sensitive differences first.
            return gain / (1 + abs(pair['delta_j_centre']))
        pair = max(candidates, key=score)
        candidates.remove(pair)
        pair['selection_score'] = score(pair)
        pair['normalized_diff'] = {k: abs(v) / scales[k] if scales[k] > 1e-8 else 0
                                   for k, v in pair['learnable_diff'].items()}
        selected.append(pair)
        counts.update(k for k, v in pair['learnable_diff'].items() if abs(v) > 1e-8)
    return selected


def distribution(values):
    if not values:
        return {'min': None, 'median': None, 'p95': None, 'max': None}
    values = sorted(values)
    return {'min': values[0], 'median': statistics.median(values),
            'p95': values[min(len(values)-1, int(.95 * len(values)))], 'max': values[-1]}


def coverage(pairs, audits, min_abs_dj=.03, skipped_by_floor=0):
    all_plans = [p for a in audits for p in a['audits'] if p['has_plan']]
    shares = {k: sum(abs(p['learnable_diff'][k]) > 1e-8 for p in pairs) / max(1,len(pairs))
              for k in gen.COEFS}
    return {'requests': len(audits), 'pairs': len(pairs),
            'min_abs_dj': min_abs_dj, 'requests_skipped_by_floor': skipped_by_floor,
            'pairs_per_split': dict(Counter(p['split'] for p in pairs)),
            'requests_per_split': dict(Counter(request_split(a['id']) for a in audits)),
            'feature_difference_share': shares,
            'rare_features_under_5pct': [k for k,v in shares.items() if v < .05],
            'abs_delta_j_v1': distribution([abs(p['delta_j_v1']) for p in pairs]),
            'abs_delta_j_centre': distribution([abs(p.get('delta_j_centre', p['delta_j_v1'])) for p in pairs]),
            'request_seconds': distribution([a['elapsed_s'] for a in audits]),
            'plans_audited': len(all_plans),
            'gate_passed': sum(p['gate_passed'] for p in all_plans),
            'gate_pass_rate': sum(p['gate_passed'] for p in all_plans)/max(1,len(all_plans)),
            'max_raw_formula_error': max((abs(p['raw_error']) for p in all_plans),default=0),
            'formula_failed': sum(abs(p['raw_error']) > gen.RAW_TOLERANCE for p in all_plans),
            'polish_decreased_j': sum(p['final_j'] < p['raw_j']-1e-6 for p in all_plans)}


def finish(folder, pairs, audits, meta):
    from BE.ml.objective.render_pairs import render
    report = coverage(pairs, audits, meta['min_abs_dj'], meta['requests_skipped_by_floor'])
    (folder/'coverage.json').write_text(json.dumps(report,indent=2),encoding='utf-8')
    (folder/'keys').mkdir(); (folder/'audit').mkdir()
    chunks=[]
    for start in range(0,len(pairs),50):
        name=f'chunk{start//50+1:02}'
        render(pairs[start:start+50],folder/(name+'.md'))
        (folder/(name+'.md.key.json')).replace(folder/'keys'/(name+'.md.key.json'))
        (folder/(name+'.md')).replace(folder/'audit'/(name+'.md'))
        chunks.append({'name':name,'global_pair_start':start+1,'pairs':min(50,len(pairs)-start)})
    (folder/'chunks.json').write_text(json.dumps(chunks,indent=2),encoding='utf-8')
    text=f"# {meta.get('batch_name', 'Pool preference batch')}\n\n"+json.dumps(report,indent=2)+'\n\n'
    text+='Splits frozen before generation; no labels or training. Each chunk/pass is a fresh judge session. Keys in keys/, combined audit sheets in audit/. Local pair numbers restart per chunk; chunks.json maps to global rows. Do not merge labels without this mapping.\n'
    text+='Selection: relative 95% shown-J floor, pairwise Jaccard <=0.8, at most 6 plans and 3 pairs/request. Sensitivity differences are weighted derivatives of the 15 coefficients, scaled per request; greedy coverage penalizes already-covered coefficients. Zero-signal pairs dropped.\n'
    text+=f"Batch floor: |ΔJ_centre| >= {meta['min_abs_dj']:.3f} U; requests skipped because all signal-bearing pairs fell below the floor: {meta['requests_skipped_by_floor']}.\n"
    text+='Pool enumeration reuses the existing planner (one pool request includes its internal nogood solves); timing is not a production benchmark. Pilot IDs and held-out IDs excluded. Low/negative J can yield a thin/empty relative-quality pool.\n'
    (folder/'README.md').write_text(text,encoding='utf-8')
    meta.update(complete=True,pairs_sha256=gen.file_hash(folder/'pairs.jsonl'),
                audit_sha256=gen.file_hash(folder/'pairs.jsonl.audit.jsonl'),
                pairs=len(pairs),elapsed_s=round(time.monotonic()-meta.pop('_started'),3))
    (folder/'pairs.jsonl.manifest.json').write_text(json.dumps(meta,indent=2),encoding='utf-8')
    print(json.dumps(report,indent=2),flush=True)
    print('Total elapsed seconds:',meta['elapsed_s'],flush=True)


def run(repo,data,test_ids,out,count='120',workers='2',*options):
    parsed={'min_abs_dj':.03,'exclude_manifest':[],'batch_name':'Pool preference batch',
            'center_weights':None,'mix':None,'sampling_mode':'pool','coefs':None,
            'penalty_factor':.1,'bonus_factor':3.0}
    i=0
    while i<len(options):
        if i+1>=len(options) or options[i] not in ('--min-abs-dj','--exclude-manifest','--batch-name',
                '--center-weights','--mix','--sampling-mode','--coefs','--penalty-factor','--bonus-factor'):
            raise ValueError('Unknown/incomplete pool option: '+options[i])
        key={'--min-abs-dj':'min_abs_dj','--exclude-manifest':'exclude_manifest',
             '--batch-name':'batch_name','--center-weights':'center_weights','--mix':'mix',
             '--sampling-mode':'sampling_mode','--coefs':'coefs','--penalty-factor':'penalty_factor',
             '--bonus-factor':'bonus_factor'}[options[i]]
        if key=='exclude_manifest': parsed[key].append(options[i+1])
        else: parsed[key]=options[i+1]
        i+=2
    min_abs_dj=float(parsed['min_abs_dj'])
    exclude_manifests=parsed['exclude_manifest']
    batch_name=parsed['batch_name']
    count,workers=int(count),int(workers)
    if count<1 or workers<1: raise ValueError('Positive count/workers required')
    if parsed['sampling_mode'] not in ('pool','perturb-frozen'):
        raise ValueError('--sampling-mode must be pool or perturb-frozen')
    if any(not math.isfinite(float(parsed[k])) or float(parsed[k])<=0
           for k in ('penalty_factor','bonus_factor')):
        raise ValueError('Perturbation factors must be finite and positive')
    if not math.isfinite(min_abs_dj) or min_abs_dj < 0:
        raise ValueError('min_abs_dj must be a finite nonnegative number')
    out=Path(out).resolve(); folder=out.parent
    if out.exists() or Path(str(out)+'.manifest.json').exists():
        raise FileExistsError('Use a fresh batch path')
    excluded, pilot_paths=pilot_ids(data)
    test_excluded=set(json.loads(Path(test_ids).read_text(encoding='utf-8')))
    previous_ids=set(); previous_hashes={}
    after_id=max(excluded)
    for exclude_manifest in exclude_manifests:
        previous=json.loads(Path(exclude_manifest).read_text(encoding='utf-8'))
        if not previous.get('complete') or previous.get('mode') != 'pool':
            raise ValueError('Batch exclusion manifest must be a complete pool batch')
        ids=previous.get('request_ids', [])
        if not ids: raise ValueError('Exclusion manifest has no request_ids')
        previous_ids.update(ids); after_id=max(after_id,max(ids))
        previous_hashes[str(Path(exclude_manifest).resolve())]=gen.file_hash(exclude_manifest)
    all_records=gen.records(data,test_ids,10**9)
    mix={}
    if parsed['mix']:
        try: mix=dict((name,int(n)) for name,n in (part.split(':',1) for part in parsed['mix'].split(',')))
        except Exception as exc: raise ValueError('--mix must look like pool:80,perturb-frozen:40') from exc
        if set(mix)-{'pool','perturb-frozen'} or sum(mix.values())!=count or any(n<0 for n in mix.values()):
            raise ValueError('--mix counts must be nonnegative, supported, and sum to request count')
    elif parsed['sampling_mode']=='perturb-frozen': mix={'perturb-frozen':count}
    else: mix={'pool':count}
    coefs=tuple((parsed['coefs'] or 'dup_same_site,dup_umbrella,dup_market,dup_dish,meal_crowd,meal_scale,rest_scale,pace_scale').split(','))
    frozen={'dup_same_site':'same_site','dup_umbrella':'umbrella','dup_market':'market','dup_dish':'dish',
            'meal_crowd':'meal_crowd','meal_scale':'meal','rest_scale':'rest','pace_scale':'pace'}
    if mix.get('perturb-frozen') and (not coefs or any(c not in frozen for c in coefs)):
        raise ValueError('--coefs must list frozen coefficients: '+', '.join(frozen))
    center_path=Path(parsed['center_weights'] or (Path(repo)/'BE/app/services/objective_weights/v1.json')).resolve()
    center=json.loads(center_path.read_text(encoding='utf-8'))
    base=objective.weights('v1')
    if set(center)!=set(base) or not _finite_nonnegative(center):
        raise ValueError('Centre weights must have exactly the v1 keys and finite nonnegative values')
    objective.build_spec({},w=center,profile='balanced')
    center_hash=gen.file_hash(center_path)
    todo,after_id=select_batch_records(all_records,test_excluded,excluded,previous_ids,count)
    meta=gen.manifest(repo,data,test_ids,todo,workers)
    meta.update(mode='pool',sampling_modes=mix,center_weights_path=str(center_path),
                center_weights_sha256=center_hash,purpose='preference_batch_frozen_split',
                splits={r['id']:request_split(r['id']) for r in todo},
                excluded_pilot_ids=sorted(excluded),
                pilot_manifest_hashes={str(p):gen.file_hash(p) for p in pilot_paths},
                pool={'plans':6,'band':.95,'jaccard_ceiling':.8,'pairs_per_request':3},
                selection='coverage_weighted_sensitivity_over_1_plus_abs_delta_j',
                min_abs_dj=min_abs_dj, requests_skipped_by_floor=0,
                excluded_test_ids=sorted(test_excluded),
                excluded_batch1_ids=sorted(previous_ids),
                excluded_previous_batch_ids=sorted(previous_ids),
                previous_manifest_sha256=previous_hashes,
                batch_name=batch_name, start_after_id=after_id)
    meta['dataset_sha256']=hashlib.sha256(json.dumps(meta,sort_keys=True).encode()).hexdigest()
    folder.mkdir(parents=True,exist_ok=True)
    meta_path=Path(str(out)+'.manifest.json')
    meta_path.write_text(json.dumps(meta,indent=2),encoding='utf-8')
    provenance={k:meta[k] for k in ('feature_schema','a2_rule','baseline_weights_sha256','dataset_sha256')}
    provenance['center_weights_sha256']=center_hash
    counts=Counter(); pairs=[]; audits=[]; meta['_started']=time.monotonic()
    jobs=[]; n_pool=mix.get('pool',0)
    for i,rec in enumerate(todo):
        mode='pool' if i<n_pool else 'perturb-frozen'
        coef=coefs[i % len(coefs)] if mode=='perturb-frozen' else None
        factor=float(parsed['penalty_factor'] if coef and coef not in ('meal_scale','rest_scale') else parsed['bonus_factor'])
        jobs.append((mode,rec,center,str(center_path),str(folder),provenance,coef,factor))
    with mp.get_context('spawn').Pool(workers,initializer=init_worker,
            initargs=(repo,'v1:balanced',str(folder),str(center_path))) as pool, \
            out.open('x',encoding='utf-8') as fh, Path(str(out)+'.audit.jsonl').open('x',encoding='utf-8') as ah:
        for result in pool.imap(collect_job,jobs):
            selection_stats={}
            if result.get('generation_mode')=='perturb-frozen':
                chosen=result['pairs']; selection_stats={'skipped_by_min_abs_dj':False}
            else:
                chosen=select_pairs(result,counts,provenance,meta['splits'][result['id']],
                                    min_abs_dj,selection_stats)
            meta['requests_skipped_by_floor'] += selection_stats.get('skipped_by_min_abs_dj',False)
            for pair in chosen: fh.write(json.dumps(pair,ensure_ascii=False)+'\n')
            fh.flush(); pairs.extend(chosen)
            audit={k:v for k,v in result.items() if k not in ('trip','plans')}
            audit.update(plans_kept=len(result['plans']),pairs=len(chosen),
                         split=meta['splits'][result['id']],
                         skipped_by_min_abs_dj=selection_stats.get('skipped_by_min_abs_dj',False))
            audits.append(audit); ah.write(json.dumps(audit)+'\n'); ah.flush()
            print(f"[{len(audits)}/{len(todo)}] {result['id']}: {result.get('status', str(len(result['plans']))+' plans')}, {len(chosen)} pairs ({result['elapsed_s']}s)",flush=True)
    finish(folder,pairs,audits,meta)
