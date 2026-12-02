"""Build next-stop ranking groups and train the CPU LightGBM pointer baseline."""
from __future__ import annotations

import argparse
import glob
import json
from collections import Counter
from pathlib import Path

import numpy as np

from BE.common import load_matrix_cells, load_pois, to_min
from BE.app.services.optimizer import poi_to_stub
from BE.app.services.soft_rules import poi_category
from BE.ml.filter.train import SPLIT_SEED, split_ids
from BE.ml.pointer.features import FEATURES, encode_candidate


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


def _minutes(cells: dict, a: str | None, b: str) -> int:
    if not a:
        return 0
    value = cells.get(f"{a}->{b}")
    if isinstance(value, dict):
        value = value.get("minutes")
    return max(0, int(float(value))) if value is not None else 0


def request_groups(row: dict, by_id: dict, cells: dict, cat_vocab: dict) -> tuple[list[list[float]], list[int], list[int]]:
    """One group per teacher action; returns flattened X, relevance, group sizes."""
    all_x, all_y, groups = [], [], []
    for day in row["days"]:
        matched = next((d for d in reversed(row.get("day_solves") or [])
                        if d.get("solution") == day.get("solution")), None)
        context = {**row, **(matched or {})}
        ranked = context.get("ranked") or []
        score_map = {item[0]: float(item[1] or 0) for item in ranked if isinstance(item, list) and len(item) > 1}
        pool = [p for p in context["pool"] if p in by_id] or [p for p in score_map if p in by_id]
        trip = {**(context.get("prepared_trip") or row["trip"]), "profile": row.get("profile") or {}}
        stubs = {pid: poi_to_stub(by_id[pid], trip, score_map.get(pid, 0.0)) for pid in pool}
        start_min, end_min = to_min(trip.get("start_time", "07:00")), to_min(trip.get("end_time", "18:00"))
        solution = day.get("solution") or []
        steps = [(stop[0], to_min(stop[1])) for stop in solution if len(stop) >= 2]
        visited: set[str] = set()
        cats: Counter = Counter()
        previous = None
        clock = start_min
        for progress in range(len(steps) + 1):
            target = steps[progress][0] if progress < len(steps) else "__END__"
            current = [p for p in pool if p not in visited]
            if target != "__END__" and target not in current:
                visited.add(target)
                previous = target
                clock = steps[progress][1]
                continue
            x, y = [], []
            prev_zone = (by_id.get(previous) or {}).get("zone")
            for pos, pid in enumerate(current):
                poi = by_id[pid]
                stub = stubs[pid]
                cat = stub.category or "unknown"
                leg = _minutes(cells, previous, pid)
                arrival = clock + leg
                features = encode_candidate(
                    {"visit_min": stub.visit_min, "open_min": stub.open_min,
                     "close_min": stub.close_min, "windows": stub.windows,
                     "fee": stub.fee}, category_id=cat_vocab.get(cat, len(cat_vocab)),
                    score=score_map.get(pid, 0.0), leg_min=leg, arrival_min=arrival,
                    clock=clock, end_min=end_min,
                    is_must=pid in (trip.get("must_visit") or []),
                    must_remaining=sum(p not in visited for p in trip.get("must_visit") or []),
                    same_zone=bool(previous and prev_zone == poi.get("zone")),
                    restaurant=stub.restaurant,
                    category_count=cats[cat], progress=progress, pool_position=pos,
                    meal_due=(stub.restaurant and (11*60 <= clock < 14*60 or 17*60 <= clock < 21*60)),
                    precedence_satisfied=not any(
                        len(pair) == 2 and pair[1] == pid and pair[0] in pool and pair[0] not in visited
                        for pair in (trip.get("order_prefs") or [])),
                    budget_m=float(trip.get("budget") or 0) / 1e6,
                    travelers=int(trip.get("travelers") or 1),
                    pace=int((row.get("profile") or {}).get("pace") or 2),
                    outdoor_bias=float((row.get("profile") or {}).get("outdoor_bias") or 0.0))
                if not features[2]:
                    continue
                x.append(features)
                y.append(3 if pid == target else 0)
            x.append(encode_candidate({}, category_id=0, score=0, leg_min=0,
                       arrival_min=clock, clock=clock, end_min=end_min, is_must=False,
                       must_remaining=0, same_zone=False, restaurant=False, meal_due=False,
                       category_count=0, progress=progress, pool_position=len(current), end_token=True))
            y.append(3 if target == "__END__" else 0)
            all_x.extend(x)
            all_y.extend(y)
            groups.append(len(x))
            if target != "__END__":
                poi = by_id[target]
                stub = stubs[target]
                cats[stub.category or "unknown"] += 1
                visited.add(target)
                previous = target
                clock = steps[progress][1] + stub.visit_min
    return all_x, all_y, groups


def train(data: str, snapshot: str, out: str, limit: int | None = None) -> dict:
    import lightgbm as lgb
    records = list(_records(data))
    test_ids = split_ids(data, seed=SPLIT_SEED, gen="v4")
    train_records = [r for r in records if r["id"] not in test_ids]
    test_records = [r for r in records if r["id"] in test_ids]
    if limit:
        train_records, test_records = train_records[:limit], test_records[:max(1, limit // 5)]
    pois = load_pois(snapshot)
    by_id = {p["poi_id"]: p for p in pois}
    cells = load_matrix_cells(snapshot)
    categories = sorted({poi_category(p) or "unknown" for p in pois})
    vocab = {name: i for i, name in enumerate(categories)}

    def dataset(rows):
        xs, ys, gs, weights = [], [], [], []
        for row in rows:
            x, y, groups = request_groups(row, by_id, cells, vocab)
            xs.extend(x); ys.extend(y); gs.extend(groups)
            weight = 1.0 if row.get("solver_status") == "optimal" else .5
            for size in groups:
                weights.extend([weight] * size)
        return np.asarray(xs, dtype=np.float32), np.asarray(ys, dtype=np.int32), gs, weights

    x, y, groups, weights = dataset(train_records)
    if not len(x) or not groups:
        raise SystemExit("no usable teacher action groups")
    model = lgb.LGBMRanker(objective="lambdarank", n_estimators=300, learning_rate=.05,
                           num_leaves=31, random_state=SPLIT_SEED, verbosity=-1)
    model.fit(x, y, group=groups, eval_at=(1, 3), sample_weight=weights,
              feature_name=list(FEATURES))
    top1 = top3 = group_n = exact_requests = requests_with_groups = 0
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
        exact_requests += int(request_exact)
    metrics = {"test_requests": len(test_records), "test_action_groups": group_n,
               "top1": top1 / group_n if group_n else None,
               "top3": top3 / group_n if group_n else None,
               "exact_sequence_rate": exact_requests / requests_with_groups if requests_with_groups else None,
               "kendall_tau_vs_teacher": tau_total / group_n if group_n else None,
               "features": list(FEATURES), "split_seed": SPLIT_SEED}
    out_path = Path(out); out_path.mkdir(parents=True, exist_ok=True)
    model.booster_.save_model(str(out_path / "model.txt"))
    (out_path / "meta.json").write_text(json.dumps({"features": FEATURES, "category_vocab": vocab,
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
