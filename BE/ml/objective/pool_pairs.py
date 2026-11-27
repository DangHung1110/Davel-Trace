"""Pool collection, deterministic active-pair selection and blinded batch exports."""
import hashlib
import itertools
import json
import math
import multiprocessing as mp
from pathlib import Path
import statistics
import time
from collections import Counter

from BE.app.services import objective, pool as pool_svc
from BE.ml.objective import gen_pairs as gen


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
    plans = [plan, *plan.get('_pool_plans', [])]
    audits, valid = [], []
    for p in plans:
        audit = gen.audit_plan(p)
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
              'j': p['objective']} for p in selected]
    return {'id': rec['id'], 'trip': trip, 'plans': views, 'audits': audits,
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
        pair = {'schema_version': gen.SCHEMA_VERSION, 'id': result['id'],
                'pair_id': f"{result['id']}:pool:{i}-{j}", 'split': split,
                'trip': result['trip'], 'context': {**provenance,
                    'weather': 'offline_prior_no_forecast', 'generation_mode': 'pool'},
                'A': a['view'], 'B': b['view'], 'fA': a['features'], 'fB': b['features'],
                'delta_j_v1': a['j'] - b['j']}
        _, x = design(pair, 'base', base)
        diff = [base[k] * v for k, v in zip(gen.COEFS, x)]
        if not any(abs(v) > 1e-8 for v in diff):
            continue
        pair['learnable_diff'] = dict(zip(gen.COEFS, diff))
        candidates.append(pair)
    eligible = [p for p in candidates if abs(p['delta_j_v1']) >= min_abs_dj]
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
            return gain / (1 + abs(pair['delta_j_v1']))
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
    text+=f"Batch floor: |ΔJ_v1| >= {meta['min_abs_dj']:.3f} U; requests skipped because all signal-bearing pairs fell below the floor: {meta['requests_skipped_by_floor']}.\n"
    text+='Pool enumeration reuses the existing planner (one pool request includes its internal nogood solves); timing is not a production benchmark. Pilot IDs and held-out IDs excluded. Low/negative J can yield a thin/empty relative-quality pool.\n'
    (folder/'README.md').write_text(text,encoding='utf-8')
    meta.update(complete=True,pairs_sha256=gen.file_hash(folder/'pairs.jsonl'),
                audit_sha256=gen.file_hash(folder/'pairs.jsonl.audit.jsonl'),
                pairs=len(pairs),elapsed_s=round(time.monotonic()-meta.pop('_started'),3))
    (folder/'pairs.jsonl.manifest.json').write_text(json.dumps(meta,indent=2),encoding='utf-8')
    print(json.dumps(report,indent=2),flush=True)
    print('Total elapsed seconds:',meta['elapsed_s'],flush=True)


def run(repo,data,test_ids,out,count='120',workers='2',*options):
    parsed={'min_abs_dj':.03,'exclude_manifest':None,'batch_name':'Pool preference batch'}
    for i in range(0,len(options),2):
        if i+1>=len(options) or options[i] not in ('--min-abs-dj','--exclude-manifest','--batch-name'):
            raise ValueError('Pool options: --min-abs-dj N --exclude-manifest PATH --batch-name NAME')
        key={'--min-abs-dj':'min_abs_dj','--exclude-manifest':'exclude_manifest',
             '--batch-name':'batch_name'}[options[i]]
        parsed[key]=options[i+1]
    min_abs_dj=float(parsed['min_abs_dj'])
    exclude_manifest=parsed['exclude_manifest']
    batch_name=parsed['batch_name']
    count,workers=int(count),int(workers)
    if count<1 or workers<1: raise ValueError('Positive count/workers required')
    if not math.isfinite(min_abs_dj) or min_abs_dj < 0:
        raise ValueError('min_abs_dj must be a finite nonnegative number')
    out=Path(out).resolve(); folder=out.parent
    if out.exists() or Path(str(out)+'.manifest.json').exists():
        raise FileExistsError('Use a fresh batch path')
    excluded, pilot_paths=pilot_ids(data)
    test_excluded=set(json.loads(Path(test_ids).read_text(encoding='utf-8')))
    batch1_ids=[]
    after_id=max(excluded)
    previous_hash=None
    if exclude_manifest:
        previous=json.loads(Path(exclude_manifest).read_text(encoding='utf-8'))
        if not previous.get('complete') or previous.get('mode') != 'pool':
            raise ValueError('Batch exclusion manifest must be a complete pool batch')
        batch1_ids=previous.get('request_ids', [])
        if not batch1_ids: raise ValueError('Exclusion manifest has no request_ids')
        after_id=max(after_id,max(batch1_ids))
        previous_hash=gen.file_hash(exclude_manifest)
    all_records=gen.records(data,test_ids,10**9)
    todo,after_id=select_batch_records(all_records,test_excluded,excluded,batch1_ids,count)
    meta=gen.manifest(repo,data,test_ids,todo,workers)
    meta.update(mode='pool',purpose='preference_batch_frozen_split',
                splits={r['id']:request_split(r['id']) for r in todo},
                excluded_pilot_ids=sorted(excluded),
                pilot_manifest_hashes={str(p):gen.file_hash(p) for p in pilot_paths},
                pool={'plans':6,'band':.95,'jaccard_ceiling':.8,'pairs_per_request':3},
                selection='coverage_weighted_sensitivity_over_1_plus_abs_delta_j',
                min_abs_dj=min_abs_dj, requests_skipped_by_floor=0,
                excluded_test_ids=sorted(test_excluded),
                excluded_batch1_ids=sorted(batch1_ids),
                batch1_manifest_sha256=previous_hash,
                batch_name=batch_name, start_after_id=after_id)
    meta['dataset_sha256']=hashlib.sha256(json.dumps(meta,sort_keys=True).encode()).hexdigest()
    folder.mkdir(parents=True,exist_ok=True)
    meta_path=Path(str(out)+'.manifest.json')
    meta_path.write_text(json.dumps(meta,indent=2),encoding='utf-8')
    provenance={k:meta[k] for k in ('feature_schema','a2_rule','baseline_weights_sha256','dataset_sha256')}
    counts=Counter(); pairs=[]; audits=[]; meta['_started']=time.monotonic()
    with mp.get_context('spawn').Pool(workers,initializer=gen.ev.init,
            initargs=(repo,'v1:balanced',str(folder))) as pool, \
            out.open('x',encoding='utf-8') as fh, Path(str(out)+'.audit.jsonl').open('x',encoding='utf-8') as ah:
        for result in pool.imap(collect,todo):
            selection_stats={}
            chosen=select_pairs(result,counts,provenance,meta['splits'][result['id']],
                                min_abs_dj,selection_stats)
            meta['requests_skipped_by_floor'] += selection_stats['skipped_by_min_abs_dj']
            for pair in chosen: fh.write(json.dumps(pair,ensure_ascii=False)+'\n')
            fh.flush(); pairs.extend(chosen)
            audit={k:v for k,v in result.items() if k not in ('trip','plans')}
            audit.update(plans_kept=len(result['plans']),pairs=len(chosen),
                         split=meta['splits'][result['id']],
                         skipped_by_min_abs_dj=selection_stats['skipped_by_min_abs_dj'])
            audits.append(audit); ah.write(json.dumps(audit)+'\n'); ah.flush()
            print(f"[{len(audits)}/{len(todo)}] {result['id']}: {len(result['plans'])} plans, {len(chosen)} pairs ({result['elapsed_s']}s)",flush=True)
    finish(folder,pairs,audits,meta)
