"""Paired v1/E4 evaluation on shared inputs; append-only and resumable.

No runtime/generator changes. Two solver processes at most; arms sequential.
"""
from __future__ import annotations

import argparse
from collections import Counter
import hashlib
import json
import multiprocessing as mp
import os
from pathlib import Path
import statistics
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
DATA = ROOT.parent / 'davel_distill_data'
STATE = {}
CAPS = {1: 60, 2: 90, 3: 120}


def digest(value):
    return hashlib.sha256(json.dumps(value, sort_keys=True, ensure_ascii=False).encode()).hexdigest()


def load_jsonl(path):
    if not path.exists():
        return {}
    rows = {}
    with path.open(encoding='utf-8') as stream:
        for line in stream:
            if line.strip():
                row = json.loads(line)
                if row['id'] in rows:
                    raise ValueError(f'Duplicate ID in {path}: {row["id"]}')
                rows[row['id']] = row
    return rows


def init_worker(arm):
    from reports.objective_v1.scripts import eval_objective as evaluate
    for key in ('DAVEL_POINTER', 'DAVEL_LEARNED_FILTER'):
        os.environ.pop(key, None)
    os.environ['DAVEL_ORDER_MODE'] = 'hybrid'
    config = 'v1' if arm == 'v1' else str(ROOT / 'BE/app/services/objective_weights/v2_candidate_e4.json')
    evaluate.init(str(ROOT), config, '')
    from BE.app.services import plan_pipeline, profiles
    original_prepare, original_build = plan_pipeline.prepare, profiles.build_plan

    def prepare(*args, **kwargs):
        prepared = original_prepare(*args, **kwargs)
        STATE['prepared'] = prepared
        return prepared

    def build(*args, **kwargs):
        plan = original_build(*args, **kwargs)
        STATE['plan'] = plan
        return plan

    plan_pipeline.prepare = prepare
    profiles.build_plan = build
    STATE.update(evaluate=evaluate, arm=arm,
        e4=json.loads((ROOT / 'BE/app/services/objective_weights/v2_candidate_e4.json').read_text(encoding='utf-8')))


def observe(plan, prepared, weights):
    """Same observer for both arms, independent of native objective features."""
    from BE.app.services import objective, soft_rules, matrix
    from BE.app.services.optimizer import poi_to_stub
    from BE.common import to_min
    acts = plan.get('activities') or []
    if not acts:
        return None
    trip = prepared['trip']
    ids = [a['poi_id'] for a in acts]
    by_id = prepared['allowed_by_id']
    stubs = {pid: poi_to_stub(by_id[pid], trip) for pid in ids}
    all_ids = ids + ([trip['origin_id']] if trip.get('origin_id') else [])
    travel = matrix.travel_minutes(prepared['cells'], all_ids)
    spec = objective.build_spec(trip, w=weights, profile='balanced')
    features = objective.features(objective.shown_acts(acts), stubs, travel, spec,
        to_min(trip['start_time']), to_min(trip['end_time']), origin_id=trip.get('origin_id'))
    restaurants = [a for a in acts if soft_rules.poi_category(by_id[a['poi_id']]) == 'restaurant']
    veg_requested = objective._vegetarian_requested(trip)
    tagged_meal = any(objective.stub_keys(by_id[a['poi_id']]).get('vegetarian')
        and (11*60 <= to_min(a['start']) < 14*60 or 17*60+30 <= to_min(a['start']) < 20*60+30)
        for a in restaurants)
    ride = float(features['ride'])
    return {'ride_min': ride, 'ride_cap_days': int(ride > CAPS.get(spec.pace, 90)),
        'repeat_cap': features['repeat_cap'], 'time_window': features['time_window'],
        'meal_missing': features['meal_missing'], 'vegetarian_missing': features['vegetarian_missing'],
        'vegetarian_requested': veg_requested, 'tagged_main_meal': bool(tagged_meal),
        'discretionary_ride_excess': features['ride_cap'], 'long_leg_excess': features['long_leg_cap'],
        'stops': len(acts), 'restaurants': len(restaurants),
        'start_slack': features['start_slack'], 'end_slack': features['end_slack']}


def solve(record):
    STATE.pop('prepared', None)
    STATE.pop('plan', None)
    row = STATE['evaluate'].solve(record)
    p, plan = STATE['prepared'], STATE['plan']
    row.update(arm=STATE['arm'], suite=record['suite'], observer=observe(plan, p, STATE['e4']),
        prepared_hash=digest({'trip': p['trip'], 'ranked': p['ranked'],
                             'template': p['tpl_name'], 'ctx': p['ctx']}),
        solver_pool_ids=[poi['poi_id'] for poi in (plan.get('_context') or {}).get('pois') or []],
        warnings=plan.get('warnings') or [],
        segments=plan.get('segments') or [], has_plan=bool(plan.get('activities')),
        elapsed=row['elapsed'])
    return row


def inputs():
    held = DATA / 'objective_learning/ab_final_20261129/heldout_v2_candidate_e4_fixed.jsonl'
    rows = []
    for row in load_jsonl(held).values():
        rows.append({'id': row['id'], 'trip': row['trip'], 'profile': row['trip'].get('profile') or {},
                     'solution': [], 'elapsed_s': 0, 'det_time': 5, 'suite': 'heldout'})
    for row in json.loads((ROOT / 'BE/eval/gold/t051_scoped_suite.json').read_text(encoding='utf-8')):
        rows.append({'id': row['query_id'], 'trip': row['trip'], 'profile': row.get('profile') or {},
                     'solution': [], 'elapsed_s': 0, 'det_time': 5, 'suite': 'gold'})
    assert len(rows) == len({r['id'] for r in rows}) == 289
    return sorted(rows, key=lambda r: (r['suite'], r['id']))


def metrics(rows):
    planned = [r for r in rows if r.get('has_plan')]
    observed = [r['observer'] for r in planned]
    dinner = [r for r in rows if r.get('evening_day')]
    veg = [r['observer'] for r in planned if r['observer']['vegetarian_requested']]
    times = sorted(r['elapsed'] for r in rows)
    return {'n': len(rows), 'planned': len(planned),
        'gate_pass': sum((r.get('gate') or {}).get('passed') is True for r in rows),
        'no_plan': [r['id'] for r in rows if not r.get('has_plan')],
        'gate_fail': [r['id'] for r in planned if (r.get('gate') or {}).get('passed') is not True],
        'statuses': dict(Counter(r.get('solver_status') or 'status-unavailable' for r in rows)),
        'ride_cap_days': sum(o['ride_cap_days'] for o in observed),
        'repeat_total': sum(o['repeat_cap'] for o in observed),
        'window_total': sum(o['time_window'] for o in observed),
        'ride_mean': statistics.mean(o['ride_min'] for o in observed) if observed else None,
        'stops_mean': statistics.mean(o['stops'] for o in observed) if observed else None,
        'dinner': [sum(bool(r.get('dinner_covered')) for r in dinner), len(dinner)],
        'vegetarian_on_planned': [sum(v['tagged_main_meal'] for v in veg), len(veg)],
        'p50_s': statistics.median(times) if times else None,
        'p95_s': times[int(.95*(len(times)-1))] if times else None}


def summarize(out):
    arms = {arm: load_jsonl(out / f'{arm}.jsonl') for arm in ('v1', 'e4')}
    summary = {'progress': {a: len(r) for a, r in arms.items()}, 'suites': {}}
    for suite in ('gold', 'heldout'):
        selected = {a: {k: v for k, v in rows.items() if v['suite'] == suite} for a, rows in arms.items()}
        paired = selected['v1'].keys() & selected['e4'].keys()
        solved_both = [k for k in paired if selected['v1'][k]['has_plan'] and selected['e4'][k]['has_plan']]
        summary['suites'][suite] = {a: metrics(list(rows.values())) for a, rows in selected.items()}
        summary['suites'][suite]['paired'] = {'n': len(paired), 'solved_both': len(solved_both),
            'preparation_mismatch': [k for k in paired if selected['v1'][k]['prepared_hash'] != selected['e4'][k]['prepared_hash']],
            'v1_only_plan': [k for k in paired if selected['v1'][k]['has_plan'] and not selected['e4'][k]['has_plan']],
            'e4_only_plan': [k for k in paired if selected['e4'][k]['has_plan'] and not selected['v1'][k]['has_plan']],
            'same_solution': sum(selected['v1'][k]['solution'] == selected['e4'][k]['solution'] for k in paired),
            'quality_on_solved_both': {a: metrics([selected[a][k] for k in solved_both]) for a in ('v1', 'e4')}}
    # Progress summaries are derived files; append snapshots rather than overwrite raw data.
    with (out / 'progress.jsonl').open('a', encoding='utf-8') as stream:
        stream.write(json.dumps(summary, ensure_ascii=False) + '\n')
    return summary


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--out', type=Path, required=True)
    parser.add_argument('--workers', type=int, default=2, choices=(1, 2))
    parser.add_argument('--limit', type=int, default=289)
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    os.environ['PYTHONHASHSEED'] = '0'
    from BE.app.services.plan_pipeline import source_fingerprint
    manifest = {'source': source_fingerprint(ROOT), 'input_hash': digest(inputs()),
        'deterministic_time': 5, 'wall_guard_s': 60, 'cap': 40, 'order': 'hybrid',
        'weather': 'fixed_prior_30c_zero_rain', 'python_hash_seed': 0,
        'filter': 'off', 'pointer': 'off', 'profile': 'balanced', 'limit': args.limit}
    path = args.out / 'manifest.json'
    if path.exists():
        if json.loads(path.read_text(encoding='utf-8')) != manifest:
            raise ValueError('Resume manifest mismatch; use a new folder')
    else:
        with path.open('x', encoding='utf-8') as stream:
            json.dump(manifest, stream, indent=2)
        with (args.out / 'input.jsonl').open('x', encoding='utf-8') as stream:
            for row in inputs()[:args.limit]:
                stream.write(json.dumps(row, ensure_ascii=False) + '\n')
    for arm in ('v1', 'e4'):
        target = args.out / f'{arm}.jsonl'
        done = load_jsonl(target)
        todo = [r for r in inputs()[:args.limit] if r['id'] not in done]
        print(f'{arm}: {len(done)} complete, {len(todo)} remaining', flush=True)
        if not todo:
            continue
        with mp.get_context('spawn').Pool(args.workers, initializer=init_worker, initargs=(arm,), maxtasksperchild=16) as pool:
            with target.open('a', encoding='utf-8') as stream:
                for row in pool.imap_unordered(solve, todo, chunksize=1):
                    stream.write(json.dumps(row, ensure_ascii=False) + '\n')
                    stream.flush()
                    done[row['id']] = row
                    print(f'{arm} {len(done)}/{min(args.limit,289)} {row["id"]}: {row["solver_status"]} {row["elapsed"]}s', flush=True)
                    if len(done) % 10 == 0:
                        summarize(args.out)
        summarize(args.out)
    summary = summarize(args.out)
    with (args.out / 'summary.json').open('x', encoding='utf-8') as stream:
        json.dump(summary, stream, ensure_ascii=False, indent=2)
    print('COMPLETE', args.out, flush=True)


if __name__ == '__main__':
    main()
