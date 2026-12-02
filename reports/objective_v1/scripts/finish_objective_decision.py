"""Wait for paired solver completion, then run HTTP pilot, blind judge and report.

Only start this once for a new run. It never starts additional solvers until the
paired run has written its final summary. No runtime source/default changes.
"""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--run', type=Path, required=True)
    parser.add_argument('--judge', type=Path, required=True)
    parser.add_argument('--report', type=Path, required=True)
    args = parser.parse_args()
    lock = args.run / 'finish_started.json'
    with lock.open('x', encoding='utf-8') as stream:
        json.dump({'started': time.time(), 'judge': str(args.judge), 'report': str(args.report)}, stream)

    def run(stage, command):
        print('START', stage, flush=True)
        with (args.run / f'{stage}.log').open('x', encoding='utf-8') as log:
            child = subprocess.Popen(command, cwd=ROOT, stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT, text=True, encoding='utf-8', errors='replace')
            for line in child.stdout:
                log.write(line)
                log.flush()
                # Analysis JSON is retained in the log without flooding live output.
                if stage not in ('render_metrics', 'final_report'):
                    print(line.rstrip(), flush=True)
            code = child.wait()
        print('END', stage, 'exit', code, flush=True)
        return code

    print('Waiting for both 289-request arms; no solver started here yet.', flush=True)
    deadline = time.monotonic() + 8*3600
    while not (args.run / 'summary.json').exists():
        if time.monotonic() > deadline:
            raise RuntimeError('No final paired summary after eight hours; inspect primary run')
        time.sleep(15)
    summary = json.loads((args.run / 'summary.json').read_text(encoding='utf-8'))
    if summary.get('progress') != {'v1': 289, 'e4': 289}:
        raise RuntimeError('Incomplete paired summary')
    from BE.app.services.plan_pipeline import source_fingerprint
    manifest = json.loads((args.run / 'manifest.json').read_text(encoding='utf-8'))
    if source_fingerprint(ROOT) != manifest['source']:
        raise RuntimeError('Planner source changed during evaluation')
    provenance = json.loads((args.run / 'provenance.json').read_text(encoding='utf-8'))
    for name, expected in provenance['weights'].items():
        actual = hashlib.sha256((ROOT / 'BE/app/services/objective_weights' / f'{name}.json').read_bytes()).hexdigest()
        if actual != expected:
            raise RuntimeError('Objective weights changed during evaluation')
    analysis = ROOT / 'reports/objective_v1/scripts/analyze_objective_decision.py'
    command = [sys.executable, str(analysis), '--run', str(args.run), '--judge', str(args.judge)]
    if run('render_metrics', command + ['--render', '--report', str(args.run / 'metrics_before_judge.md')]):
        raise RuntimeError('Analysis/render failed')
    run('api_pilot', [sys.executable, str(ROOT / 'reports/objective_v1/scripts/eval_objective_api_decision.py'),
                     '--out', str(args.run / 'api_pilot')])
    run('sonnet_judge', [sys.executable, str(ROOT / 'reports/objective_v1/scripts/judge_objective_decision.py'),
                        '--judge-dir', str(args.judge)])
    if run('final_report', command + ['--report', str(args.report)]):
        raise RuntimeError('Final report failed')
    print('FINISH COMPLETE', args.report, flush=True)


if __name__ == '__main__':
    main()
