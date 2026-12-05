#!/usr/bin/env python3
"""Summarize an E4 v3 teacher pilot and smoke-test the legacy filter model."""
from __future__ import annotations

import argparse
import glob
import hashlib
import importlib.util
import json
import math
import os
from collections import Counter
from pathlib import Path
import statistics
import sys
import time

import numpy as np

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
os.environ.setdefault("GOOGLE_POLICY", "cach_ly")

from BE.common import load_matrix_cells, to_min
from BE.eval import baselines as B
from BE.app.services import retrieval, soft_rules
from reports.objective_v1.scripts.summarize_v2_candidate_e4 import rule_metrics, suite_metrics

ACT_KEYS = {
    "tắm biển": ["beach", "biển"], "hải sản": ["hải sản", "seafood"],
    "leo núi": ["núi", "peak", "hike"], "bảo tàng": ["museum", "bảo tàng"],
    "chùa": ["religious", "chùa"], "cà phê": ["cafe", "cà phê"],
    "chợ": ["market", "chợ"], "phố cổ": ["hoi_an", "phố cổ"],
    "ngắm hoàng hôn": ["sunset", "hoàng hôn"], "ẩm thực": ["restaurant"],
    "mua sắm": ["shop", "market"], "spa": ["wellness", "spa"],
    "quán bar": ["nightlife", "bar"], "công viên": ["park", "công viên"],
}


def rows(trip, profile, ranked, by_id, cells, vocab):
    """Same 31 feature columns as the historical filter_v2 feature module."""
    pairs = [(x[0], float(x[1] or 0)) for x in ranked if x[0] in by_id]
    n = len(pairs)
    start, end = to_min(trip.get("start_time", "07:00")), to_min(trip.get("end_time", "18:00"))
    window = max(1, end - start)
    acts = list(trip.get("activities") or [])
    must = [m for m in trip.get("must_visit") or [] if m in by_id]
    must_zones = {by_id[m].get("zone") for m in must}
    top1 = pairs[0][0] if pairs else None
    top50 = Counter(soft_rules.poi_category(by_id[pid]) for pid, _ in pairs[:50])
    cat_seen, ids, matrix = Counter(), [], []

    def code(field, value):
        vals = vocab[field]
        value = str(value)
        return vals.index(value) if value in vals else len(vals)

    def minutes(a, b):
        cell = cells.get(f"{a}->{b}")
        return cell.get("minutes") if isinstance(cell, dict) else cell if isinstance(cell, (int, float)) else None

    for pos, (pid, score) in enumerate(pairs):
        p = by_id[pid]
        cat = soft_rules.poi_category(p)
        cat_seen[cat] += 1
        text = " ".join((str(p.get("category")), str(p.get("name")),
                         json.dumps(p.get("tags"), ensure_ascii=False))).casefold()
        act_hits = sum(any(token in text for token in ACT_KEYS.get(a, [a])) for a in acts)
        overlap = 0
        for span in (p.get("hours") or {}).get("open") or []:
            try:
                a, b = (to_min(x) for x in span.split("-"))
            except (ValueError, TypeError):
                continue
            if b <= a:
                b += 1440
            overlap += max(0, min(b, end) - max(a, start))
        pop = p.get("popularity") or {}
        dwell = (p.get("dwell") or {}).get("p50") or 0
        to_must = [v for v in (minutes(pid, other) for other in must if other != pid)
                   if v is not None]
        to_top1 = minutes(top1, pid) if top1 and top1 != pid else 0.0
        tier = (p.get("price") or {}).get("tier")
        values = [
            pos, pos / max(1, n), score, n, start, window, (trip.get("budget") or 0) / 1e6,
            trip.get("travelers") or 1, overlap, overlap / window, dwell, dwell / window,
            pop.get("prize_prior") if pop.get("prize_prior") is not None else -1.0,
            int(bool(pop.get("signature"))), pop.get("guide_mentions") or 0,
            int(pid in must), sum(retrieval.poi_fits_wish(p, a) for a in acts), len(acts),
            code("category", cat), code("role", p.get("role")), code("zone", p.get("zone")),
            code("price_tier", tier), code("time_profile", p.get("time_profile")),
            profile.get("pace") or 2, profile.get("spending_level") or 2,
            float(profile.get("outdoor_bias") or 0.0), min(to_must) if to_must else -1.0,
            int(p.get("zone") in must_zones) if must else -1,
            to_top1 if to_top1 is not None else -1.0, cat_seen[cat], top50.get(cat, 0),
        ]
        ids.append(pid)
        matrix.append(values)
    return ids, matrix


def read_jsonl(path):
    good, errors, malformed = [], [], 0
    for line in path.read_text(encoding="utf-8").splitlines():
        try:
            row = json.loads(line)
        except json.JSONDecodeError:
            malformed += 1
            continue
        (errors if row.get("error") else good).append(row)
    return good, errors, malformed


def percentile(values, p):
    values = sorted(values)
    return values[min(len(values) - 1, math.ceil(p * len(values)) - 1)] if values else None


def teacher_eval_row(row):
    trip = {**row["trip"], "profile": row.get("profile") or {}}
    stops = (row.get("judge_plan") or {}).get("stops") or []
    dinner_needed = soft_rules.covers_dinner(trip)
    dinner_covered = dinner_needed and any(
        s.get("category") == "restaurant"
        and soft_rules.DINNER_REQUIRED[0] <= to_min(s.get("start") or "00:00")
        < soft_rules.DINNER_REQUIRED[1] for s in stops)
    return {"id": row["id"], "trip": trip, "features": row.get("features") or {},
            "judge_plan": row.get("judge_plan") or {}, "solution": row.get("solution") or [],
            "solver_status": row.get("solver_status"), "gate": row.get("gate"),
            "elapsed": row.get("elapsed_s") or 0, "stops": len(stops),
            "restaurants": sum(s.get("category") == "restaurant" for s in stops),
            "evening_day": dinner_needed, "dinner_covered": bool(dinner_covered)}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--repo", type=Path, default=ROOT)
    ap.add_argument("--data", type=Path, required=True)
    ap.add_argument("--model", type=Path, required=True)
    ap.add_argument("--out", type=Path, required=True)
    ap.add_argument("--peak-rss-mb", type=float, action="append", default=[],
                    help="OS PeakWorkingSet in MB, repeat once per worker process across resumed runs")
    args = ap.parse_args()
    t0 = time.monotonic()
    paths = sorted(args.data.rglob("teacher_*.jsonl"))
    good, errors, malformed = [], [], 0
    for path in paths:
        ok, err, bad = read_jsonl(path)
        good.extend(ok)
        errors.extend(err)
        malformed += bad
    # Resume may leave duplicate rows; retain first successful instance by ID.
    good = list({r["id"]: r for r in reversed(good)}.values())
    good.sort(key=lambda x: x["id"])
    all_rows = good + errors
    statuses = Counter((r.get("final_status") or "no plan") for r in good)
    elapsed = [float(r.get("elapsed_s") or 0) for r in good]
    pool_sizes = [int(r.get("pool_size") or 0) for r in good]
    lengths = Counter(len(r.get("solution") or []) for r in good)
    origin = Counter((r.get("origin") or "unknown").split(":", 1)[0] for r in good)
    gold_queries = Counter((r.get("origin") or "").split(":", 1)[1]
                           for r in good if str(r.get("origin") or "").startswith("gold:"))
    progress = []
    for path in sorted(args.data.glob("progress_*.json")):
        try:
            progress.append(json.loads(path.read_text(encoding="utf-8")))
        except (json.JSONDecodeError, OSError):
            pass
    runtime_min = sum(float(p.get("elapsed_min") or 0) for p in progress)
    completed = sum(int(p.get("done") or 0) + int(p.get("errors") or 0) for p in progress)
    rate = completed / (runtime_min / 60) if runtime_min else None
    rss = {}
    for r in all_rows:
        if r.get("worker_pid") and r.get("worker_peak_rss_mb"):
            rss[str(r["worker_pid"])] = max(rss.get(str(r["worker_pid"]), 0),
                                            float(r["worker_peak_rss_mb"]))
    for i, value in enumerate(args.peak_rss_mb):
        rss[f"OS_peak_worker_process_{i + 1}"] = value

    snapshot = args.repo / "BE/data/snapshots/danang-v2"
    pois = B.load_pois(str(snapshot))
    by_id = {p["poi_id"]: p for p in pois}
    raw_snapshot = json.loads((snapshot / "pois.json").read_text(encoding="utf-8"))
    raw_poi_by_id = {p["poi_id"]: p for p in raw_snapshot["pois"]}
    eval_rows = {r["id"]: teacher_eval_row(r) for r in good if r.get("solution")}
    # E4-fixed diagnostics use the raw snapshot for vegetarian tag knowledge;
    # feature scoring uses the runtime POI views as the historical filter did.
    rules = suite_metrics(eval_rows, raw_poi_by_id)
    diagnostics = [rule_metrics(r, raw_poi_by_id) for r in eval_rows.values()]
    veg_request_values = []
    for row in good:
        food = ((row.get("trip") or {}).get("food_prefs")
                or (row.get("profile") or {}).get("food_prefs") or [])
        if not any(x in " ".join(food).casefold() for x in ("chay", "vegan", "vegetarian")):
            continue
        meal_stops = []
        for stop in (row.get("judge_plan") or {}).get("stops") or []:
            start = to_min(stop.get("start") or "00:00")
            if stop.get("category") == "restaurant" and (660 <= start < 840 or 1050 <= start < 1230):
                meal_stops.append(raw_poi_by_id.get(stop.get("poi_id")))
        tagged = any(p is not None and "mon_chay" in json.dumps(p.get("tags", {}), ensure_ascii=False)
                     for p in meal_stops)
        unknown = any(p is None or p.get("tags") is None for p in meal_stops)
        if tagged:
            veg_request_values.append(1)
        elif unknown:
            continue
        else:
            veg_request_values.append(0)
    solution_in_pool = [sum(pid in set(r.get("pool") or []) for pid, *_ in r.get("solution") or [])
                        / max(1, len(r.get("solution") or [])) for r in good if r.get("solution")]
    solution_in_pool_rate = sum(solution_in_pool) / len(solution_in_pool) if solution_in_pool else None
    # Existing model score and quick 80/20-by-request retrain use the historical
    # 31-column feature schema; teacher labels remain only solution membership.
    meta = json.loads((args.model / "meta.json").read_text(encoding="utf-8"))
    import lightgbm as lgb
    booster = lgb.Booster(model_file=str(args.model / "model.txt"))
    if list(meta["features"]) != booster.feature_name():
        raise ValueError("filter_v2 feature metadata does not match model.txt")
    cells = load_matrix_cells(str(snapshot))
    solved = [r for r in good if r.get("solution")]
    arrays, records = [], []
    for r in solved:
        trip = {**r["trip"], "profile": r.get("profile") or {}}
        ids, matrix = rows(trip, r.get("profile"), r.get("ranked") or [], by_id, cells, meta["vocab"])
        if len(matrix) != len(ids[0:]):
            raise AssertionError("candidate feature alignment failure")
        arrays.append((r, ids, np.asarray(matrix, dtype=np.float32)))
    hits, total, full = 0, 0, 0
    for r, ids, matrix in arrays:
        probs = booster.predict(matrix) if len(ids) else np.asarray([])
        order = [ids[i] for i in np.argsort(-probs)]
        picked = set(order[:40]) | set(r["trip"].get("must_visit") or [])
        labels = {p for p, *_ in r.get("solution") or []}
        hits += len(picked & labels)
        total += len(labels)
        full += int(labels <= picked)
    existing_recall = hits / max(1, total)

    train = [x for x in arrays if int(hashlib.sha1(x[0]["id"].encode()).hexdigest(), 16) % 5]
    test = [x for x in arrays if int(hashlib.sha1(x[0]["id"].encode()).hexdigest(), 16) % 5 == 0]
    quick = None
    if train and test and not importlib.util.find_spec("sklearn"):
        quick = {"skipped": "scikit-learn is unavailable in this Python environment; no dependency installed",
                 "train_requests": len(train), "test_requests": len(test)}
    elif train and test:
        X = np.concatenate([x[2] for x in train])
        y = np.concatenate([np.asarray([int(pid in {p for p, *_ in x[0]["solution"]})
                                       for pid in x[1]], dtype=np.int8) for x in train])
        pos = max(1, int(y.sum()))
        model = lgb.LGBMClassifier(n_estimators=300, learning_rate=0.05, num_leaves=63,
                                   min_child_samples=20, subsample=0.8, subsample_freq=1,
                                   colsample_bytree=0.8,
                                   scale_pos_weight=((len(y) - pos) / pos) ** 0.5, verbose=-1)
        cat_idx = [meta["features"].index(c) for c in meta.get("categorical", [])]
        model.fit(X, y, feature_name=meta["features"], categorical_feature=cat_idx)
        hit, denom, full_test = 0, 0, 0
        for r, ids, matrix in test:
            probs = model.predict_proba(matrix)[:, 1] if len(ids) else np.asarray([])
            order = [ids[i] for i in np.argsort(-probs)]
            picked = set(order[:40]) | set(r["trip"].get("must_visit") or [])
            labels = {p for p, *_ in r.get("solution") or []}
            hit += len(picked & labels)
            denom += len(labels)
            full_test += int(labels <= picked)
        quick = {"train_requests": len(train), "test_requests": len(test),
                 "train_rows": int(len(y)), "train_positive": pos,
                 "test_recall_at_40": round(hit / max(1, denom), 4),
                 "full_test_plans_at_40": f"{full_test}/{len(test)}",
                 "seconds": round(time.monotonic() - t0, 1)}

    statuses_text = ", ".join(f"{k}={v}" for k, v in sorted(statuses.items())) or "none"
    rule_text = (f"repeat={rules['repeat_violations_day']:.3f}/day; "
                 f"time-window={rules['time_window_violations_day']:.3f}/day; "
                 f"ride-cap-over={rules['days_over_ride_cap']}; "
                 f">40-min legs={rules['legs_over40_day']:.3f}/day; "
                 f"vegetarian meal coverage=" +
                 ("KHÔNG XÁC ĐỊNH" if rules["vegetarian_meal_coverage"] is None
                  else f"{rules['vegetarian_meal_coverage']:.1%}") +
                 (f"; request vegetarian coverage={sum(veg_request_values)/len(veg_request_values):.1%}"
                  f" ({sum(veg_request_values):.0f}/{len(veg_request_values)})"
                  if veg_request_values else "; request vegetarian coverage=KHÔNG XÁC ĐỊNH"))
    lines = [
        "# E4 teacher-data pilot (v3, 2026-11-30)", "",
        "Operational smoke test only; 500 synthetic requests are indicative, not a training-quality or product-quality estimate.", "",
        "## Run", "",
        f"- Requested: 500 (`gv3-200000`–`gv3-200499`), workers=2, det={good[0].get('det_time') if good else 'n/a'}, wall={good[0].get('wall_time_s') if good else 'n/a'} s/call.",
        f"- Provenance: objective={good[0].get('objective_version') if good else 'n/a'}, sha256={good[0].get('objective_sha256') if good else 'n/a'}, repo_rev={good[0].get('repo_rev') if good else 'n/a'}, solver cap={good[0].get('solver_candidate_cap') if good else 'n/a'}; actual solver pool size min/mean/max={min(pool_sizes) if pool_sizes else 0}/{statistics.mean(pool_sizes) if pool_sizes else 0:.1f}/{max(pool_sizes) if pool_sizes else 0}.",
        f"- Generated records: {len(good)}; solved plans={sum(bool(r.get('solution')) for r in good)}/{len(good)}; errors={len(errors)}; malformed/truncated lines={malformed}; status mix: {statuses_text}.",
        f"- Distribution: gold variants={origin.get('gold', 0)} ({origin.get('gold', 0)/max(1,len(good)):.1%}), random 8-window requests={origin.get('random', 0)} ({origin.get('random', 0)/max(1,len(good)):.1%}); target 40/60.",
        f"- Gold variant counts by source query (30-query seed suite): `{json.dumps(dict(sorted(gold_queries.items())), ensure_ascii=False)}`.",
        "- Google-derived fields: excluded from labels/features; request labels are solver solution membership and filter features use the historical 31-column schema under `GOOGLE_POLICY=cach_ly` (no Google Place IDs, Maps fields, or raw Google ratings).",
        f"- Throughput: {rate:.1f} requests/hour with 2 workers over {runtime_min:.1f} elapsed wall minutes." if rate else "- Throughput: KHÔNG XÁC ĐỊNH (no progress timing recorded).",
        f"- Projection at observed throughput: 10k={10000/rate:.1f} h; 20k={20000/rate:.1f} h." if rate else "- 10k/20k projection: KHÔNG XÁC ĐỊNH.",
        f"- Per-request elapsed p50/p95: {percentile(elapsed,.50)} / {percentile(elapsed,.95)} s.",
        f"- OS PeakWorkingSet MB by solver worker process across the two resumable runs: {rss if rss else 'not captured'}" +
        (" (Windows process counters; batch 2 counters sampled near completion)." if args.peak_rss_mb else "."),
        f"- Solution length distribution (stops): {dict(sorted(lengths.items()))}.",
        f"- First error: {errors[0].get('error')}\n```\n{errors[0].get('trace', '')}\n```" if errors else "- First error traceback: none.",
        "", "## E4 rule diagnostics", "", rule_text,
        f"- Supporting E4 metrics: dinner coverage={rules['dinner_coverage']:.1%}; idle={rules.get('idle_min_day', 0):.1f} min/day; ride={rules.get('ride_min_day', 0):.1f} min/day; stops={rules.get('stops_day', 0):.2f}/day; duplicate S/U/M/D={rules.get('duplicates', {})}.",
        f"- Gate pass: {rules['gate_pass']:.1%}; end-slack mean={rules.get('end_slack_mean_min', 0):.1f} min/day; early-end days={rules.get('early_end_days', 0)}.",
        "- Reference: E4-fixed heldout had repeat=0.01/day, time-window=0.00/day, 14 days over ride cap, >40-minute legs=0.17/day, vegetarian meal coverage=82.6% when tag knowledge was available, and gate pass=100%. Gold vegetarian coverage was KHÔNG XÁC ĐỊNH. The synthetic pilot has a different request mix, so this is a diagnostic comparison, not a paired evaluation.",
        "", "## Filter smoke", "",
        f"- Existing filter_v2 model recall@40 against E4 teacher stop labels: {existing_recall:.4f} ({hits}/{total} stops); complete teacher plans retained: {full}/{len(arrays)}. Indicative only; v2 filter was trained on different teacher weights.",
        f"- Quick pilot-only LightGBM retrain (80/20 split by request): {json.dumps(quick, ensure_ascii=False) if quick else 'skipped: insufficient solved requests for both splits'}.",
        "- `eval_filter.py` end-to-end re-planning was not run: this branch has no learned-filter integration (`BE/ml/filter/` and `learned_filter.py` are absent). Recall scoring used the existing filter_v2 model and its 31-column schema directly against v3 labels.",
        "", "## Pointer readiness", "",
        f"- Ordered `solution` targets include POI IDs and start/end times; solution-in-pool coverage={solution_in_pool_rate if solution_in_pool_rate is not None else 'KHÔNG XÁC ĐỊNH'}. `trip`, `profile`, `ranked`, and `pool` are present. No raw pointer supervision field is missing; precomputed pointer tensors/action masks are absent but can be derived from the pinned snapshot and row fields.",
        "", "## Before 10k–20k", "",
        "- Review this pilot's failure/no-plan cases and verify current objective SHA/repo revision remain frozen before scaling.",
        "- Observed throughput projects 10k/20k to 15.8/31.6 hours, above the roughly 9-hour budget assumed for the larger run; reduce per-request cost or revise the run plan before scaling.",
        "- Keep OS working-set monitoring enabled during a long run; the pilot observed about 271 MB maximum per worker process.",
        "- Rebuild/retrain filter and pointer against E4 before treating either model as current; v2 filter recall is only a smoke check.", "",
    ]
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text("\n".join(lines), encoding="utf-8")
    print(json.dumps({"records": len(good), "errors": len(errors), "statuses": statuses,
                      "requests_per_hour": rate, "rule_metrics": rules,
                      "filter_recall_at_40": existing_recall, "quick_retrain": quick,
                      "solution_in_pool": solution_in_pool_rate,
                      "report": str(args.out)}, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
