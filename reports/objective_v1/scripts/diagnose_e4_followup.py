"""Sequential, append-only profiling of the recorded objective regression cases.

Instrumentation lives in a fresh worker per case, never in the runtime service.
Both arms keep the existing work budgets, candidate cap and fixed weather.
"""
import argparse
import hashlib
import json
import multiprocessing as mp
import os
from pathlib import Path
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from reports.objective_v1.scripts import eval_objective_decision as evaluate


def profile_case(job):
    arm, record, profile, pool_size, output = job
    evaluate.init_worker(arm)
    from BE.app.services import optimizer, profiles
    from ortools.sat.python import cp_model

    trace_path = Path(output) / f'{arm}_{record["id"]}_{profile}_k{pool_size}.trace.jsonl'
    optimize, solve, polish = optimizer.optimize, cp_model.CpSolver.Solve, profiles._polished
    stack = []
    serial = 0

    with trace_path.open('x', encoding='utf-8') as stream:
        def emit(event):
            stream.write(json.dumps(event, ensure_ascii=False) + '\n')
            stream.flush()

        def traced_opt(pois, travel, trip, **kwargs):
            nonlocal serial
            serial += 1
            call_id = serial
            parent = stack[-1] if stack else None
            stack.append(call_id)
            started = time.perf_counter()
            emit({'event': 'opt_start', 'call': call_id, 'parent': parent,
                  'poi_ids': [p.poi_id for p in pois],
                  **{k: kwargs.get(k) for k in ('min_stops', 'max_stops', 'required_any',
                     'must_visit', 'precedence', 'deterministic_time', 'timeout_s', 'solution_pool')},
                  'forbidden_sets': len(kwargs.get('forbidden_sets') or [])})
            try:
                out = optimize(pois, travel, trip, **kwargs)
                emit({'event': 'opt_end', 'call': call_id, 'elapsed_s': time.perf_counter()-started,
                      'status': out.get('status'), 'reason': out.get('reason'),
                      'has_plan': out.get('itinerary') is not None,
                      'objective': out.get('objective'), 'pool_stats': out.get('pool_stats')})
                return out
            finally:
                stack.pop()

        def traced_solve(solver, model, *args, **kwargs):
            started = time.perf_counter()
            status = solve(solver, model, *args, **kwargs)
            response = solver.ResponseProto()
            emit({'event': 'cp_solve', 'call': stack[-1] if stack else None,
                  'elapsed_s': time.perf_counter()-started,
                  'status': solver.StatusName(status),
                  'deterministic_time': response.deterministic_time,
                  'branches': response.num_branches,
                  'objective': response.objective_value, 'bound': response.best_objective_bound})
            return status

        def traced_polish(*args, **kwargs):
            started = time.perf_counter()
            out = polish(*args, **kwargs)
            emit({'event': 'polish', 'elapsed_s': time.perf_counter()-started})
            return out

        optimizer.optimize = profiles.optimize = traced_opt
        cp_model.CpSolver.Solve = traced_solve
        profiles._polished = traced_polish
        build = profiles.build_plan

        def with_pool(*args, **kwargs):
            kwargs['pool_size'] = pool_size
            return build(*args, **kwargs)

        profiles.build_plan = with_pool
        evaluate.STATE['evaluate']._G['profile_name'] = profile
        row = evaluate.solve(record)
        plan = evaluate.STATE['plan']
        row.update(profile_name=profile, requested_pool=pool_size,
                   rung=plan.get('_rung'), activity_match=plan.get('activity_match'),
                   scores=plan.get('scores'), pool_stats=plan.get('solution_pool'),
                   native_features=plan.get('_features'), trace=str(trace_path))
        return row


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--out', type=Path, required=True)
    parser.add_argument('--cases', nargs='+', default=[
        'q06:savings:1', 'q25:balanced:1', 'gv2-000295:balanced:1',
        'q01:savings:8', 'q01:balanced:1', 'q01:experience:1', 'q02:savings:8'])
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    os.environ['PYTHONHASHSEED'] = '0'
    from BE.app.services.plan_pipeline import source_fingerprint
    records = {r['id']: r for r in evaluate.inputs()}
    manifest = {'source': source_fingerprint(ROOT),
                'head': subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=ROOT, text=True).strip(),
                'cases': args.cases, 'workers': 1, 'deterministic_time': 5,
                'hash_seed': 0, 'weather': 'fixed_prior_30c_zero_rain',
                'weights': {a: hashlib.sha256((ROOT / 'BE/app/services/objective_weights' / name).read_bytes()).hexdigest()
                            for a, name in (('v1', 'v1.json'), ('e4', 'v2_candidate_e4.json'))}}
    with (args.out / 'manifest.json').open('x', encoding='utf-8') as f:
        json.dump(manifest, f, indent=2)
    jobs = []
    for arm in ('v1', 'e4'):
        for case in args.cases:
            rid, profile, size = case.split(':')
            jobs.append((arm, records[rid], profile, int(size), str(args.out)))
    with mp.get_context('spawn').Pool(1, maxtasksperchild=1) as pool:
        with (args.out / 'results.jsonl').open('x', encoding='utf-8') as stream:
            for row in pool.imap(profile_case, jobs):
                stream.write(json.dumps(row, ensure_ascii=False) + '\n')
                stream.flush()
                print(row['arm'], row['id'], row['profile_name'], 'k='+str(row['requested_pool']),
                      row['elapsed'], 'rung='+str(row['rung']), flush=True)
    print('COMPLETE', args.out, flush=True)


if __name__ == '__main__':
    main()
