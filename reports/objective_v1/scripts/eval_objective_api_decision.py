"""Real HTTP pilot after paired solver evaluation; fixed weather, no contract edits."""
import argparse
import json
import os
from pathlib import Path
import socket
import statistics
import subprocess
import sys
import threading
import time
import urllib.error
import urllib.request
from urllib.parse import quote

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from dotenv import dotenv_values
from reports.objective_v1.scripts.e4_default_checks import signature, schema_equal


def request(base, path, payload=None):
    req = urllib.request.Request(base + path,
        data=None if payload is None else json.dumps(payload).encode(),
        headers={'Content-Type': 'application/json'})
    try:
        with urllib.request.urlopen(req, timeout=900) as response:
            return response.status, json.load(response)
    except urllib.error.HTTPError as exc:
        return exc.code, json.load(exc)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--out', type=Path, required=True)
    parser.add_argument('--standard-ids', nargs='+', help='Focused gold IDs; default first 10')
    parser.add_argument('--diverse-ids', nargs='+', help='Focused gold IDs; default first 3')
    args = parser.parse_args()
    args.out.mkdir(parents=True, exist_ok=True)
    calls_path = args.out / 'api_calls.jsonl'
    rows = [json.loads(l) for l in calls_path.open(encoding='utf-8')] if calls_path.exists() else []
    gold = json.loads((ROOT / 'BE/eval/gold/t051_scoped_suite.json').read_text(encoding='utf-8'))
    by_id = {row['query_id']: row for row in gold}
    standard = [by_id[rid] for rid in args.standard_ids] if args.standard_ids else gold[:10]
    diverse = [by_id[rid] for rid in args.diverse_ids] if args.diverse_ids else gold[:3]
    from BE.app.services.plan_pipeline import source_fingerprint
    manifest = {'source': source_fingerprint(ROOT), 'weather': 'fixed_prior_30c_zero_rain',
                'standard_ids': [r['query_id'] for r in standard],
                'diverse_ids': [r['query_id'] for r in diverse]}
    manifest_path = args.out / 'api_manifest.json'
    if manifest_path.exists():
        if json.loads(manifest_path.read_text(encoding='utf-8')) != manifest:
            raise ValueError('API resume source/case mismatch; use a new folder')
    elif rows:
        raise ValueError('Existing calls have no source manifest; use a new folder')
    else:
        with manifest_path.open('x', encoding='utf-8') as stream:
            json.dump(manifest, stream, indent=2)
    entry = args.out / 'fixed_weather_server.py'
    if not entry.exists():
        with entry.open('x', encoding='utf-8') as stream:
            stream.write('import sys\nsys.path.insert(0, ' + repr(str(ROOT)) + ')\n'
                'from BE.app.services import trip_ctx\n'
                'original = trip_ctx.build\n'
                'def fixed(trip, profile=None, **kwargs):\n'
                '    kwargs["fetch_weather"] = False\n'
                '    return original(trip, profile, **kwargs)\n'
                'trip_ctx.build = fixed\n'
                'from BE.app.main import app\nimport uvicorn\n'
                'uvicorn.run(app, host="127.0.0.1", port=int(sys.argv[1]))\n')
    secrets = []
    for k, v in dotenv_values(ROOT / 'BE/.env').items():
        if v and any(word in k for word in ('PASSWORD', 'SECRET', 'API_KEY', 'DATABASE_URL', 'TOKEN')):
            secrets += [v, quote(v, safe='')]

    def capture(pipe, path):
        with path.open('x', encoding='utf-8') as log:
            for line in pipe:
                for secret in secrets:
                    line = line.replace(secret, '[REDACTED]')
                log.write(line)
                log.flush()

    summary = {'weather': 'fixed_prior_30c_zero_rain', 'readiness': {}, 'error': None}
    for arm in ('v1', 'e4'):
        with socket.socket() as sock:
            sock.bind(('127.0.0.1', 0))
            port = sock.getsockname()[1]
        env = os.environ.copy()
        env.update(PYTHONHASHSEED='0', DAVEL_ORDER_MODE='hybrid', DAVEL_SOLVER_CANDIDATES='40', RANKER_SHADOW='0')
        for key in ('DAVEL_POINTER', 'DAVEL_LEARNED_FILTER', 'DAVEL_OBJECTIVE'):
            env.pop(key, None)
        if arm == 'e4':
            env['DAVEL_OBJECTIVE'] = str(ROOT / 'BE/app/services/objective_weights/v2_candidate_e4.json')
        process = subprocess.Popen([sys.executable, str(entry), str(port)], cwd=ROOT, env=env,
            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding='utf-8', errors='replace',
            creationflags=getattr(subprocess, 'CREATE_NO_WINDOW', 0))
        reader = threading.Thread(target=capture, args=(process.stdout, args.out / f'{arm}_server_{time.time_ns()}.log'))
        reader.start()
        base = f'http://127.0.0.1:{port}'
        try:
            for _ in range(120):
                if process.poll() is not None:
                    raise RuntimeError('Server exited; inspect sanitized server log')
                try:
                    if request(base, '/v1/health')[0] == 200:
                        break
                except (OSError, ValueError):
                    pass
                time.sleep(.5)
            code, ready = request(base, '/v1/ready')
            summary['readiness'][arm] = {'http': code, 'body': ready}
            if code != 200:
                raise RuntimeError('PostgreSQL/schema readiness failed')
            for mode, cases in (('standard', standard), ('diverse', diverse)):
                for case in cases:
                    rid = case['query_id']
                    if any(r['arm'] == arm and r['mode'] == mode and r['id'] == rid for r in rows):
                        continue
                    started = time.perf_counter()
                    code, body = request(base, '/v1/itinerary' + ('?diverse=true' if mode == 'diverse' else ''),
                        {'trip': {**case['trip'], 'profile': case.get('profile') or {}}})
                    prior = next((r for r in rows if r['arm'] == 'v1' and r['mode'] == mode and r['id'] == rid), None)
                    # `solution_pool` is optional: main omits it when one plan is returned
                    # (request-first may return fewer complete options), so it is not a
                    # contract difference between arms.
                    strip = lambda b: {k: v for k, v in b.items() if k != 'solution_pool'}
                    schema_ok = prior is None or schema_equal(signature(strip(prior['body'])),
                                                              signature(strip(body)))
                    row = {'arm': arm, 'mode': mode, 'id': rid, 'http': code,
                        'elapsed_s': round(time.perf_counter()-started, 4), 'schema_equal_v1': schema_ok,
                        'gate_pass': bool(body.get('plans')) and all(p.get('passed') is True for p in body.get('plans', [])),
                        'body': body}
                    with calls_path.open('a', encoding='utf-8') as stream:
                        stream.write(json.dumps(row, ensure_ascii=False) + '\n')
                    rows.append(row)
                    print(arm, mode, rid, code, row['elapsed_s'], 'schema', schema_ok, 'gate', row['gate_pass'], flush=True)
                    if code != 200 or not schema_ok:
                        raise RuntimeError(f'HTTP/schema regression: {arm}/{mode}/{rid}')
        except Exception as exc:
            summary['error'] = str(exc)
            break
        finally:
            process.terminate()
            try:
                process.wait(timeout=20)
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait()
            reader.join(timeout=10)
    summary['metrics'] = []
    for arm in ('v1', 'e4'):
        for mode in ('standard', 'diverse'):
            selected = [r for r in rows if r['arm'] == arm and r['mode'] == mode]
            if not selected:
                continue
            times = sorted(r['elapsed_s'] for r in selected)
            summary['metrics'].append({'arm': arm, 'mode': mode, 'n': len(selected),
                'http200': sum(r['http'] == 200 for r in selected),
                'gate_pass': sum(r['gate_pass'] for r in selected),
                'schema_equal_v1': all(r['schema_equal_v1'] for r in selected),
                'p50_s': statistics.median(times), 'p95_s': times[int(.95*(len(times)-1))], 'max_s': max(times)})
    with (args.out / f'api_summary_{time.time_ns()}.json').open('x', encoding='utf-8') as stream:
        json.dump(summary, stream, ensure_ascii=False, indent=2)
    print('API PILOT COMPLETE', summary['error'], flush=True)
    return 1 if summary['error'] else 0


if __name__ == '__main__':
    raise SystemExit(main())
