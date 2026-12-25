"""Analyze paired shared-pipeline results and render independent blind sheets."""
from __future__ import annotations

import argparse
from collections import Counter
import json
import math
from pathlib import Path
import random
import re
import statistics
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from reports.objective_v1.scripts.eval_objective_decision import load_jsonl, metrics


def sign_p(a, b):
    n = a + b
    return min(1.0, 2 * sum(math.comb(n, i) for i in range(min(a, b)+1)) / 2**n) if n else None


def render(arms, target, chunk_size=6):
    if target.exists():
        raise FileExistsError(target)
    target.mkdir(parents=True)
    (target / 'keys').mkdir()
    (target / 'labels').mkdir()
    pairs = [rid for rid in sorted(arms['v1']) if arms['v1'][rid]['solution'] != arms['e4'][rid]['solution']]
    rng = random.Random(20261202)
    manifest = []
    for start in range(0, len(pairs), chunk_size):
        group = pairs[start:start+chunk_size]
        chunk = f'chunk{len(manifest)+1:02d}'
        mapping, passes = {}, {1: [], 2: []}
        for number, rid in enumerate(group, 1):
            first = rng.choice(('v1', 'e4'))
            for attempt, left in ((1, first), (2, 'e4' if first == 'v1' else 'v1')):
                right = 'e4' if left == 'v1' else 'v1'
                mapping[f'P{number}-{attempt}'] = {'id': rid, 'left': 'base' if left == 'v1' else 'perturbed'}
                blocks = [f'## P{number}-{attempt}', '',
                    f'Return integer pair={number}, integer pass={attempt}, winner left/right/tie, short reason.',
                    'Trip: ' + json.dumps(arms['v1'][rid]['trip'], ensure_ascii=False), '']
                for arm, title in ((left, 'Left'), (right, 'Right')):
                    row = arms[arm][rid]
                    plan = row['judge_plan']
                    blocks.append('### ' + title)
                    if not plan.get('stops'):
                        blocks.append('No itinerary generated.')
                    for stop in plan.get('stops') or []:
                        blocks.append(f"{stop['start']}–{stop['end']} {stop['name']} [{stop['poi_id']}] "
                            f"({stop['category']}, {stop['zone']}; travel from previous={stop['ride_min_from_prev']} min)")
                    blocks += ['Rest: ' + json.dumps(plan.get('rest'), ensure_ascii=False),
                        'Totals: ' + json.dumps(plan.get('totals'), ensure_ascii=False),
                        'Hard gate: ' + str((row.get('gate') or {}).get('passed')), '']
                passes[attempt].append('\n'.join(blocks))
        rubric = ('Judge each pair independently using only the request and the two plans. '
                  'Prefer request satisfaction, feasibility, usable meal/rest timing, sensible pacing, '
                  'variety and less unnecessary travel. Tie when unclear. Return ONLY a JSON array '
                  'of objects with integer pair, integer pass, winner left/right/tie, and reason.\n\n')
        for attempt in (1, 2):
            rng.shuffle(passes[attempt])
            (target / f'{chunk}.pass{attempt}.md').write_text(rubric + '\n\n'.join(passes[attempt]), encoding='utf-8')
        (target / 'keys' / f'{chunk}.md.key.json').write_text(json.dumps(mapping, ensure_ascii=False, indent=2), encoding='utf-8')
        manifest.append({'name': chunk, 'pairs': len(group), 'ids': group})
    (target / 'chunks.json').write_text(json.dumps({'pairs': len(pairs), 'chunks': manifest}, indent=2), encoding='utf-8')
    return manifest


def tally(folder, allowed_ids=None):
    counts = Counter()
    model_counts = Counter()
    manifest = json.loads((folder / 'chunks.json').read_text(encoding='utf-8'))
    expected = sum(allowed_ids is None or rid in allowed_ids
                   for chunk in manifest['chunks'] for rid in chunk['ids'])
    for path in sorted((folder / 'labels').glob('chunk*.labels.jsonl')):
        chunk = path.name.split('.')[0]
        keys = json.loads((folder / 'keys' / f'{chunk}.md.key.json').read_text(encoding='utf-8'))
        votes = {}
        for row in load_label_rows(path):
            key = f'P{row["pair"]}-{row["pass"]}'
            if key not in keys:
                raise ValueError(f'Unexpected judge key {key}')
            if allowed_ids is not None and keys[key]['id'] not in allowed_ids:
                continue
            vote = row['winner']
            if vote != 'tie':
                left = keys[key]['left']
                vote = left if vote == 'left' else ('perturbed' if left == 'base' else 'base')
            votes.setdefault(row['pair'], []).append(vote)
        for values in votes.values():
            if len(values) != 2:
                raise ValueError(f'Incomplete paired vote in {path}')
            counts[values[0] if values[0] == values[1] else 'disagree'] += 1
        provenance = Path(str(path) + '.provenance.json')
        if provenance.exists():
            record = json.loads(provenance.read_text(encoding='utf-8'))
            for session in record.get('sessions', []):
                model_counts.update((session.get('model_usage') or {}).keys())
    return {'expected_pairs': expected, 'unjudged': expected-sum(counts.values()),
        'v1': counts['base'], 'e4': counts['perturbed'], 'tie': counts['tie'],
        'disagree': counts['disagree'], 'judged': sum(counts.values()),
        'p': sign_p(counts['base'], counts['perturbed']) if len(model_counts) == 1 else None,
        'single_actual_model_verified': len(model_counts) == 1, 'actual_models': dict(model_counts)}


def load_label_rows(path):
    seen = set()
    with path.open(encoding='utf-8') as stream:
        for line in stream:
            if not line.strip():
                continue
            row = json.loads(line)
            key = row['pair'], row['pass']
            if key in seen or row['winner'] not in ('left', 'right', 'tie'):
                raise ValueError(f'Invalid/duplicate label {path}')
            seen.add(key)
            yield row


def paired_effect(arms, ids, key):
    values = [float(arms['e4'][rid]['observer'][key])-float(arms['v1'][rid]['observer'][key]) for rid in ids]
    if not values:
        return None
    rng = random.Random(20261202)
    draws = sorted(statistics.mean(rng.choices(values, k=len(values))) for _ in range(2000))
    return {'mean_delta_e4_minus_v1': statistics.mean(values),
        'bootstrap95': [draws[49], draws[1949]],
        'e4_lower': sum(v < 0 for v in values), 'equal': sum(v == 0 for v in values),
        'e4_higher': sum(v > 0 for v in values)}


def summarize(arms):
    from BE.app.services.objective import _vegetarian_requested
    calibration = json.loads((ROOT.parent / 'davel_distill_data/objective_learning/ab_final_20261129/e4_calibration_ids_40.json').read_text(encoding='utf-8'))
    calibration_ids = set(calibration['ids'])
    result = {}
    for suite in ('gold', 'heldout', 'heldout_outside_e4_calibration', 'e4_calibration_overlap'):
        def selected_row(row):
            if suite == 'heldout_outside_e4_calibration':
                return row['suite'] == 'heldout' and row['id'] not in calibration_ids
            if suite == 'e4_calibration_overlap':
                return row['suite'] == 'heldout' and row['id'] in calibration_ids
            return row['suite'] == suite
        selected = {a: {k: r for k, r in rows.items() if selected_row(r)} for a, rows in arms.items()}
        paired = sorted(selected['v1'].keys() & selected['e4'].keys())
        both = [k for k in paired if selected['v1'][k]['has_plan'] and selected['e4'][k]['has_plan']]
        item = {a: metrics(list(rows.values())) for a, rows in selected.items()}
        for a, rows in selected.items():
            veg = [r for r in rows.values() if _vegetarian_requested(r['trip'])]
            item[a]['vegetarian_all_requests'] = [sum(bool(r.get('observer') and r['observer']['tagged_main_meal']) for r in veg), len(veg)]
            observed = [r['observer'] for r in rows.values() if r.get('observer')]
            item[a]['start_slack_mean'] = statistics.mean(o['start_slack'] for o in observed) if observed else None
            item[a]['end_slack_mean'] = statistics.mean(o['end_slack'] for o in observed) if observed else None
        item['paired'] = {'n': len(paired), 'solved_both': len(both),
            'prepared_mismatch': [k for k in paired if selected['v1'][k]['prepared_hash'] != selected['e4'][k]['prepared_hash']],
            'solver_pool_mismatch': sum(selected['v1'][k]['solver_pool_ids'] != selected['e4'][k]['solver_pool_ids'] for k in paired),
            'v1_only_plan': [k for k in paired if selected['v1'][k]['has_plan'] and not selected['e4'][k]['has_plan']],
            'e4_only_plan': [k for k in paired if selected['e4'][k]['has_plan'] and not selected['v1'][k]['has_plan']],
            'dinner_regressions': [k for k in paired if selected['v1'][k].get('dinner_covered') and not selected['e4'][k].get('dinner_covered')],
            'dinner_gains': [k for k in paired if selected['e4'][k].get('dinner_covered') and not selected['v1'][k].get('dinner_covered')],
            'start_slack_increases_120min': [k for k in both if selected['e4'][k]['observer']['start_slack']-selected['v1'][k]['observer']['start_slack'] >= 120],
            'effects': {key: paired_effect(selected, both, key) for key in
                ('repeat_cap', 'time_window', 'meal_missing', 'vegetarian_missing', 'ride_min', 'stops', 'start_slack', 'end_slack')}}
        result[suite] = item
    return result


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--run', type=Path, required=True)
    parser.add_argument('--judge', type=Path, required=True)
    parser.add_argument('--render', action='store_true')
    parser.add_argument('--report', type=Path)
    args = parser.parse_args()
    arms = {a: load_jsonl(args.run / f'{a}.jsonl') for a in ('v1', 'e4')}
    assert all(len(r) == 289 for r in arms.values()), 'Full paired evaluation is required'
    if args.render:
        manifest = render(arms, args.judge)
        print('Blind sheets:', len(manifest), 'chunks')
    result = summarize(arms)
    votes = tally(args.judge) if args.judge.exists() else None
    if votes is not None:
        calibration_ids = set(json.loads((ROOT.parent / 'davel_distill_data/objective_learning/ab_final_20261129/e4_calibration_ids_40.json').read_text(encoding='utf-8'))['ids'])
        votes['outside_e4_calibration'] = tally(args.judge, set(arms['v1'])-calibration_ids)
    print(json.dumps({'metrics': result, 'judge': votes}, ensure_ascii=False, indent=2))
    if args.report:
        with args.report.open('x', encoding='utf-8') as stream:
            stream.write('# v1 / E4 trên shared pipeline — 02/12/2026\n\n')
            stream.write('259 held-out + 30 gold; balanced, fixed weather, HYBRID, cap 40, det=5, hai solver process.\n\n')
            stream.write('| Suite | Arm | Có lịch / gate | Repeat tổng | Window tổng | Ride-cap ngày | Ride TB | Stops TB | Dinner | Bữa chính có tag chay / request chay | Solve p50/p95 s |\n|---|---|---|---:|---:|---:|---:|---:|---|---|---|\n')
            for suite, data in result.items():
                for a in ('v1', 'e4'):
                    m = data[a]
                    stream.write(f"| {suite} | {a} | {m['planned']}/{m['n']} · {m['gate_pass']}/{m['n']} | {m['repeat_total']} | {m['window_total']} | {m['ride_cap_days']} | {m['ride_mean']:.2f} | {m['stops_mean']:.2f} | {m['dinner'][0]}/{m['dinner'][1]} | {m['vegetarian_all_requests'][0]}/{m['vegetarian_all_requests'][1]} | {m['p50_s']:.2f}/{m['p95_s']:.2f} |\n")
            stream.write('\nRide-cap dùng tổng matrix ride > cap pace 60/90/120; không dùng penalty native. Quality có điều kiện trên lịch có lời giải; phân tích paired/IDs bên dưới. Không so native J của hai objective.\n\n')
            stream.write('Nhóm outside calibration loại 40 ID calibration E4 đã ghi; không tuyên bố đây là tập chưa từng ảnh hưởng các thế hệ objective trước. Chay đo coverage tag, không khẳng định các venue thiếu tag thực tế không phục vụ món chay.\n\n')
            stream.write('## Paired effects và ca hồi quy\n\n```json\n' + json.dumps({s: d['paired'] for s, d in result.items()}, ensure_ascii=False, indent=2) + '\n```\n')
            stream.write('\nBootstrap 95% mang tính mô tả, chưa điều chỉnh multiple comparisons; delta là E4 trừ v1.\n')
            stream.write('\n## Sonnet blind\n\n```json\n' + json.dumps(votes, ensure_ascii=False, indent=2) + '\n```\n')
            api_files = sorted((args.run / 'api_pilot').glob('api_summary_*.json'))
            if api_files:
                api = json.loads(api_files[-1].read_text(encoding='utf-8'))
                stream.write('\n## HTTP pilot: Uvicorn + PostgreSQL, fixed weather\n\n')
                stream.write('| Arm | Mode | n | HTTP 200 | Gate pass | Schema = v1 | p50 / max s |\n|---|---|---:|---:|---:|---|---|\n')
                for m in api['metrics']:
                    stream.write(f"| {m['arm']} | {m['mode']} | {m['n']} | {m['http200']} | {m['gate_pass']} | {m['schema_equal_v1']} | {m['p50_s']:.2f}/{m['max_s']:.2f} |\n")
                stream.write('\nAPI pilot error: ' + str(api.get('error')) + '\n')
                stream.write('\nPilot 10 standard + 3 diverse mỗi arm, không phải phép đo SLA toàn bộ; thời tiết cố định để cô lập khác biệt objective. Không gồm latency lấy thời tiết live.\n')
            stream.write('\nGate trong bảng solver được tính lại trên prepared request, còn HTTP pilot dùng gate trả về bởi API. Nếu có must-visit bị runtime loại với cảnh báo, cần đọc request/warnings trước khi diễn giải gate strict là lỗi thời gian/địa điểm.\n')
            stream.write('\nRaw: ' + str(args.run) + '\n\nJudge: ' + str(args.judge) + '\n')


if __name__ == '__main__':
    main()
