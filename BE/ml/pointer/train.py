"""Build next-stop ranking groups and train the CPU LightGBM pointer baseline."""
from __future__ import annotations

import argparse
import glob
import json
from pathlib import Path

import numpy as np

from BE.common import load_matrix_cells, load_pois
from BE.app.services.soft_rules import poi_category
from BE.ml.filter.train import SPLIT_SEED, split_ids
from BE.ml.pointer.features import FEATURES, FEATURE_SCHEMA, CANDIDATE_POLICY, candidate_group


def _records(folder: str):
    for path in sorted(glob.glob(str(Path(folder) / "**" / "teacher_*.jsonl"), recursive=True)):
        with open(path, encoding="utf-8") as stream:
            for line in stream:
                try:
                    row = json.loads(line)
                except json.JSONDecodeError:
                    continue
                if (row.get("id") and row.get("trip") and row.get("pool") and row.get("days")
                        and row.get("solver_status") in {"optimal", "feasible-timeout", "feasible"}):
                    yield row


def training_records(data: str, limit: int | None = None):
    """Keep the shared full-data split, while bounding dry-run record memory."""
    test_ids = split_ids(data, seed=SPLIT_SEED, gen="v4")
    train_rows, test_rows = [], []
    for row in _records(data):
        target = test_rows if row["id"] in test_ids else train_rows
        cap = max(1, limit//5) if target is test_rows and limit else limit
        if cap is None or len(target) < cap:
            target.append(row)
        if limit and len(train_rows) >= limit and len(test_rows) >= max(1,limit//5):
            break
    return train_rows, test_rows, test_ids


def recorded_order_fallback(row: dict, day: dict) -> bool:
    """Recover only the explicit HYBRID warning, including multiday scoping.

    _merge_warnings leaves a warning unprefixed only if it occurs on every day.
    Other rung parameters cannot be recovered from the frozen teacher format.
    """
    text = 'da thu lai lich sau khi noi long thu tu yeu cau: '
    day_text = f"ngay {day.get('day',1)}: {text}"
    return any(w.startswith(text) or w.startswith(day_text) for w in row.get('warnings') or [])


def replay_day(row: dict, day: dict, by_id: dict, cells: dict, *, recover_recorded=True):
    """Canonical hint walk inputs over the stored day pool, without running CP-SAT.

    Old teacher files store the final pool, not the ladder rung. Replay the base
    E4 hard limits. A teacher target masked by the hint is audited and truncates
    that prefix; it is never inserted into the group or mislabeled as END.
    """
    from BE.app.services import profiles, templates, objective, value, soft_rules
    from BE.app.services.optimizer import stubs_from_pois, _hint_dup_kinds
    from BE.common import deadline, poi_on_date
    matched = next((d for d in reversed(row.get('day_solves') or [])
                    if d.get('solution') == day.get('solution')), None)
    context = {**row, **(matched or {})}
    trip = {**(context.get('prepared_trip') or row['trip']), 'profile': row.get('profile') or {}, 'meals': True}
    dated = {pid: poi_on_date(p, trip.get('date')) if trip.get('date') else p for pid,p in by_id.items()}
    pool = [dated[pid] for pid in context['pool'] if pid in dated]
    template = templates.select_template(trip['profile']) if trip['profile'] else None
    limits = profiles._limits(template, trip, profiles._all_day_minutes(trip.get('must_visit'), dated))
    spec = objective.build_spec(trip, limits, w=objective.weights('v2_candidate_e4'),
                                profile=row.get('profile_name') or 'balanced')
    limits = profiles._v1_limits(limits)
    # T1 is scored on the pre-cap ranked candidates, like profiles.build_plan.
    candidates = [dated[r[0]] for r in context.get('ranked') or [] if r[0] in dated]
    scores = value.score(candidates or pool, trip, spec.value).values
    must = set(trip.get('must_visit') or [])
    stubs = stubs_from_pois(pool, trip, lambda p: scores.get(p['poi_id'], 0.0),
        deadline=deadline(trip), any_hour_ids=must, pois_by_id=dated)
    ids = [p.poi_id for p in stubs]
    travel = profiles._travel_from_cells(cells, [*ids, *([trip['origin_id']] if trip.get('origin_id') else [])])
    taste = soft_rules.solver_taste_args(trip)
    options = dict(rest_after_lunch=limits.get('rest_minutes') if limits.get('rest_after_lunch') else None,
        lunch_required=bool(limits.get('lunch_required')), dinner_required=bool(limits.get('dinner_required')),
        cafe_cap=soft_rules.cafe_cap(trip['profile']) if 'CAFE_CAP' in spec.strict else None,
        category_cap=taste['category_cap'], no_consecutive=taste['no_consecutive'],
        no_adjacent_food=bool({'NO_ADJACENT_FOOD','NO_CONSECUTIVE'} & spec.strict),
        max_fee=profiles._max_fee(trip), precedence=[tuple(p) for p in trip.get('order_prefs') or [] if len(p)==2],
        dup_free=_hint_dup_kinds(spec), objective=spec)
    if recover_recorded and recorded_order_fallback(row,day):
        options['precedence'] = []
    return stubs, travel, profiles._to_trip(trip, dated), must, options


def request_groups(row: dict, by_id: dict, cells: dict, cat_vocab: dict,
                   audit: dict | None = None, *, pointer_mask=None) -> tuple[list[list[float]], list[int], list[int]]:
    """Teacher-force POI order through the optimizer walk; timestamps are not state."""
    from BE.app.services.optimizer import _greedy_hint
    all_x, all_y, groups = [], [], []
    audit = audit if audit is not None else {}
    for day in row['days']:
        if not day.get('solution'):
            continue
        stubs, travel, trip, must, options = replay_day(row, day, by_id, cells,
            recover_recorded=pointer_mask is not False)
        if pointer_mask is not False and recorded_order_fallback(row,day):
            audit['recorded_order_relaxation_days'] = audit.get('recorded_order_relaxation_days',0)+1
        steps = [stop[0] for stop in day['solution']]
        audit['days'] = audit.get('days',0)+1
        audit['teacher_actions_including_end'] = audit.get('teacher_actions_including_end',0)+len(steps)+1
        def choose(state):
            progress = state['progress']
            target = steps[progress] if progress < len(steps) else None
            items = state['candidates']
            action = next((i for i,item in enumerate(items) if item[4].poi_id == target), None)
            if target is not None and action is None:
                audit['masked_target_prefixes'] = audit.get('masked_target_prefixes',0)+1
                why = state['rejections'].get(target, 'missing_pool_or_no_candidate')
                rules = audit.setdefault('cut_rules', {})
                rules[why] = rules.get(why,0)+1
                from BE.common import to_min
                stub = next((p for p in stubs if p.poi_id == target), None)
                teacher_start = to_min(day['solution'][progress][1])
                teacher_end = to_min(day['solution'][progress][2])
                audit.setdefault('cuts', []).append(dict(id=row.get('id'),day=day.get('day'),
                    progress=progress,target=target,rule=why,clock=state['clock'],
                    teacher_start=day['solution'][progress][1],
                    teacher_end=day['solution'][progress][2],
                    candidate_count=len(items),rung_recovered=False,
                    clock_ahead_of_teacher=state['clock'] > teacher_start,
                    stub_visit_min=stub.visit_min if stub else None,
                    teacher_visit_min=teacher_end-teacher_start,
                    teacher_shorter_than_stub=bool(stub and teacher_end-teacher_start < stub.visit_min),
                    teacher_start_fits_base_windows=bool(stub and any(
                        lo <= teacher_start and teacher_start+stub.visit_min <= min(hi,trip.end_min)
                        for lo,hi in (stub.windows or ((stub.open_min,stub.close_min),))))))
                return None
            x = candidate_group(state, cat_vocab)
            y = [0]*len(x)
            y[action if target is not None else -1] = 3
            all_x.extend(x); all_y.extend(y); groups.append(len(x))
            audit['groups'] = audit.get('groups',0)+1
            if target is None:
                audit['end_groups'] = audit.get('end_groups',0)+1
                return None
            from BE.common import to_min
            if items[action][2] != to_min(day['solution'][progress][1]):
                audit['replaced_teacher_timestamp_with_feasible_start'] = audit.get('replaced_teacher_timestamp_with_feasible_start',0)+1
            return items[action][1]
        extra = {} if pointer_mask is None else {'_pointer_mask':pointer_mask}
        _greedy_hint(stubs, travel, trip, must, **options, _select=choose, **extra)
    return all_x, all_y, groups


def train(data: str, snapshot: str, out: str, limit: int | None = None) -> dict:
    import lightgbm as lgb
    train_records, test_records, test_ids = training_records(data, limit)
    pois = load_pois(snapshot)
    by_id = {p["poi_id"]: p for p in pois}
    cells = load_matrix_cells(snapshot)
    categories = sorted({poi_category(p) or "unknown" for p in pois})
    vocab = {name: i for i, name in enumerate(categories)}

    replay_audit = {}
    def dataset(rows):
        xs, ys, gs, weights = [], [], [], []
        for row in rows:
            x, y, groups = request_groups(row, by_id, cells, vocab, replay_audit)
            xs.extend(x); ys.extend(y); gs.extend(groups)
            weight = 1.0 if row.get("solver_status") == "optimal" else .5
            for size in groups:
                weights.extend([weight] * size)
        return np.asarray(xs, dtype=np.float32), np.asarray(ys, dtype=np.int32), gs, weights

    x, y, groups, weights = dataset(train_records)
    if not len(x) or not groups:
        raise SystemExit("no usable teacher action groups")
    model = lgb.LGBMRanker(objective="lambdarank", n_estimators=300, learning_rate=.05,
                           num_leaves=31, random_state=SPLIT_SEED, verbosity=-1, n_jobs=1)
    model.fit(x, y, group=groups, eval_at=(1, 3), sample_weight=weights,
              feature_name=list(FEATURES))
    top1 = top3 = group_n = exact_requests = requests_with_groups = fully_replayed = 0
    tau_total = 0.0
    for row in test_records:
        tx, ty, tg = request_groups(row, by_id, cells, vocab)
        if not tg:
            continue
        requests_with_groups += 1
        pred = model.booster_.predict(np.asarray(tx, dtype=np.float32))
        offset = 0
        request_exact = True
        for size in tg:
            truth = np.flatnonzero(np.asarray(ty[offset:offset+size]) == 3)
            scores = pred[offset:offset+size]
            order = np.argsort(-scores)
            if len(truth):
                group_n += 1
                rank = int(np.flatnonzero(order == truth[0])[0])
                hit = rank == 0
                top1 += int(hit)
                top3 += int(rank < 3)
                request_exact &= hit
                # Kendall tau-b of model ranking against the one-hot next-action label.
                negatives = size - 1
                ties = negatives * max(0, negatives - 1) / 2
                denom = ((negatives * (negatives + ties)) ** .5) if negatives else 1.0
                tau_total += (negatives - 2 * rank) / denom if denom else 0.0
            offset += size
        full = len(tg) == sum(len(d.get('solution') or [])+1 for d in row['days'] if d.get('solution'))
        fully_replayed += int(full)
        exact_requests += int(request_exact and full)
    metrics = {"test_requests": len(test_records), "test_action_groups": group_n,
               "top1": top1 / group_n if group_n else None,
               "top3": top3 / group_n if group_n else None,
               "exact_sequence_rate": exact_requests / len(test_records) if test_records else None,
               "test_requests_with_groups": requests_with_groups, "fully_replayed_test_requests": fully_replayed,
               "kendall_tau_vs_teacher": tau_total / group_n if group_n else None,
               "features": list(FEATURES), "feature_schema": FEATURE_SCHEMA, "candidate_policy": CANDIDATE_POLICY, "split_seed": SPLIT_SEED,
               "replay_audit": replay_audit}
    out_path = Path(out); out_path.mkdir(parents=True, exist_ok=True)
    model.booster_.save_model(str(out_path / "model.txt"))
    (out_path / "meta.json").write_text(json.dumps({"features": FEATURES, "feature_schema": FEATURE_SCHEMA, "candidate_policy": CANDIDATE_POLICY, "category_vocab": vocab,
        "k": 40, "metrics": metrics}, indent=2), encoding="utf-8")
    return metrics


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--data", required=True); parser.add_argument("--snapshot", default="BE/data/snapshots/danang-v2")
    parser.add_argument("--out", required=True); parser.add_argument("--limit", type=int)
    args = parser.parse_args()
    print(json.dumps(train(args.data, args.snapshot, args.out, args.limit), indent=2))


if __name__ == "__main__":
    main()
