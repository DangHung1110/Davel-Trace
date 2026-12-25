"""Run the existing subscription-only Sonnet protocol; retain every attempt."""
import argparse
import json
from pathlib import Path
import shutil
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from BE.ml.objective.judge_pairs import subscription_login
from reports.objective_v1.scripts.analyze_objective_decision import tally


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--judge-dir', type=Path, required=True)
    parser.add_argument('--max-chunks', type=int)
    args = parser.parse_args()
    subscription_login(shutil.which('claude'))
    folder = args.judge_dir.resolve()
    chunks = json.loads((folder / 'chunks.json').read_text(encoding='utf-8'))['chunks']
    for chunk in chunks[:args.max_chunks]:
        name = chunk['name']
        target = folder / 'labels' / f'{name}.labels.jsonl'
        if target.exists():
            continue
        for attempt in range(1, 4):
            work = folder / 'attempts' / name / f'attempt{attempt}'
            if work.exists():
                continue  # Never overwrite failed raw responses from earlier runs.
            work.mkdir(parents=True)
            labels = work / f'{name}.labels.jsonl'
            command = [sys.executable, str(ROOT / 'BE/ml/objective/judge_pairs.py'),
                '--model', 'sonnet', str(folder / f'{name}.md'), str(labels)]
            with (work / 'runner.log').open('x', encoding='utf-8') as log:
                run = subprocess.run(command, cwd=ROOT, stdout=log, stderr=subprocess.STDOUT, timeout=1500)
            if run.returncode == 0:
                shutil.copy2(labels, target)
                shutil.copy2(Path(str(labels) + '.provenance.json'), Path(str(target) + '.provenance.json'))
                current = tally(folder)
                print('OK', name, 'attempt', attempt, json.dumps(current), flush=True)
                if len(current['actual_models']) > 1:
                    print('STOP: actual judge models differ; inspect provenance', flush=True)
                    return 3
                break
            print('FAIL', name, 'attempt', attempt, 'raw kept at', work, flush=True)
            raw = '\n'.join(p.read_text(encoding='utf-8', errors='replace') for p in work.glob('*.response.json'))
            if any(word in raw.casefold() for word in ('usage limit', 'rate limit', 'hit your limit', 'quota', 'credit balance', 'out of extra usage', 'usage_limit_reached', 'limit reached')):
                print('STOP: subscription limit; no substitute labels', flush=True)
                return 2
        else:
            print('UNJUDGED', name, 'after three attempts', flush=True)
    result = tally(folder)
    with (folder / f'tally_{time.time_ns()}.json').open('x', encoding='utf-8') as stream:
        json.dump(result, stream, indent=2)
    print(json.dumps(result, indent=2), flush=True)
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
