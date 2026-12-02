#!/usr/bin/env python3
"""Paired held-out E4 evaluation for greedy, LightGBM and NumPy pointer hints."""
from __future__ import annotations

import argparse
import glob
import json
import multiprocessing as mp
import os
import random
import statistics
import sys
import time
from collections import defaultdict
from pathlib import Path

_G = {}


def _init(repo: str, model_dir: str, det: float):
    os.chdir(repo); sys.path.insert(0, repo)
    os.environ["DAVEL_OBJECTIVE"] = "BE/app/services/objective_weights/v2_candidate_e4.json"
    os.environ["DAVEL_SOLVER_CANDIDATES"] = "40"
    os.environ["DAVEL_DETERMINISTIC_TIME"] = str(det)
    if model_dir:
        os.environ["DAVEL_POINTER"] = model_dir
    else:
        os.environ.pop("DAVEL_POINTER", None)
    from BE.eval import baselines as B
    from BE.common import load_matrix_cells, merged_into
    from BE.app.services import gate, objective, profiles, rank, retrieval
    snapshot = "BE/data/snapshots/danang-v2"
    pois = B.load_pois(snapshot); by_id = {p["poi_id"]: p for p in pois}
    _G.update(pois=pois, by_id=by_id, cells=load_matrix_cells(snapshot), gate=gate,
              objective=objective, profiles=profiles, rank=rank, retrieval=retrieval,
              merged_into=merged_into, solver_statuses=[])
    original = profiles.optimize
    def tracked_optimize(*args, **kwargs):
        result = original(*args, **kwargs)
        _G["solver_statuses"].append(result.get("status"))
        return result
    profiles.optimize = tracked_optimize


def _solve(rec: dict) -> dict:
    started = time.perf_counter()
    _G["solver_statuses"].clear()
    trip = {**rec["trip"], "profile": rec.get("profile") or {}, "meals": True}
    from BE.app.services import plan_pipeline
    prepared = plan_pipeline.prepare(trip, _G["pois"], _G["cells"], fetch_weather=False)
    trip = prepared["trip"]
    plan = plan_pipeline.solve_prepared(prepared, rec.get("profile_name") or "balanced",
        workers=1, timeout_s=60, deterministic_time=rec.get("_det") or 5.0, diagnose=False)
    acts = plan.get("activities") or []
    shown = ((plan.get("_features") or {}).get("shown") or {})
    if not shown and plan.get("_features_by_day"):
        days = [(d or {}).get("shown") or {} for d in plan["_features_by_day"]]
        values = [d.get("j") for d in days]
        keys = {k for d in days for k in d.get("features", {})}
        shown = {"j": sum(values) if all(v is not None for v in values) else None,
                 "features": {k: sum(float(d.get("features", {}).get(k) or 0) for d in days) for k in keys}}
    return {"id": rec["id"], "has_plan": bool(acts),
            "solver_status": (_G["solver_statuses"][-1] if _G["solver_statuses"] else None),
            "objective_j": shown.get("j"), "stops": len(acts),
            "solution": [[a.get("poi_id"), a.get("start"), a.get("end")] for a in acts],
            "elapsed_s": round(time.perf_counter()-started, 3)}


def _requests(data: str, ids_file: str, seed: int) -> list[dict]:
    wanted = set(json.loads(Path(ids_file).read_text(encoding="utf-8")))
    rows = {}
    for path in glob.glob(os.path.join(data, "**", "teacher_*.jsonl"), recursive=True):
        with open(path, encoding="utf-8") as stream:
            for line in stream:
                try: row = json.loads(line)
                except json.JSONDecodeError: continue
                if row.get("id") in wanted and row.get("trip") and row.get("solution"):
                    rows[row["id"]] = row
    if wanted - rows.keys():
        raise SystemExit(f"missing held-out records: {sorted(wanted-rows.keys())[:5]}")
    rng = random.Random(seed)
    multi = [r for r in rows.values() if len(r.get("days") or []) > 1]
    single = [r for r in rows.values() if r not in multi]
    by_bucket = defaultdict(list)
    for row in single: by_bucket[row.get("coverage_bucket") or "unknown"].append(row)
    for bucket in by_bucket: rng.shuffle(by_bucket[bucket])
    rng.shuffle(multi)
    selected = multi[:20]
    buckets = sorted(by_bucket)
    while len(selected) < 120 and any(by_bucket.values()):
        for bucket in buckets:
            if by_bucket[bucket] and len(selected) < 120:
                selected.append(by_bucket[bucket].pop())
    return selected[:120]


def _summary(rows: list[dict]) -> dict:
    times = sorted(r["elapsed_s"] for r in rows)
    p90 = times[min(len(times)-1, int((len(times)-1)*.9 + .5))] if times else None
    statuses = defaultdict(int)
    for row in rows: statuses[row.get("solver_status") or "status-unavailable"] += 1
    return {"n": len(rows), "planned": sum(r["has_plan"] for r in rows),
            "first_solution_rate": sum(r["has_plan"] for r in rows)/len(rows) if rows else None,
            "status_mix": dict(statuses), "wall_p50_s": statistics.median(times) if times else None,
            "wall_p90_s": p90, "mean_stops": statistics.mean([r["stops"] for r in rows]) if rows else None}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--repo", required=True); ap.add_argument("--data", required=True)
    ap.add_argument("--test-ids", required=True); ap.add_argument("--model-a", required=True)
    ap.add_argument("--model-b", required=True); ap.add_argument("--out", required=True)
    ap.add_argument("--workers", type=int, default=2); ap.add_argument("--seed", type=int, default=20261201)
    args = ap.parse_args()
    if args.workers != 2: raise SystemExit("pointer evaluation is fixed at two solver workers")
    output = Path(args.out)
    if output.exists(): raise SystemExit(f"refusing to overwrite existing output: {output}")
    output.mkdir(parents=True)
    requests = _requests(args.data, args.test_ids, args.seed)
    arms = [("greedy", "", 5.0), ("greedy", "", 2.5), ("greedy", "", 1.5),
            ("A", args.model_a, 5.0), ("A", args.model_a, 2.5), ("A", args.model_a, 1.5),
            ("B", args.model_b, 5.0), ("B", args.model_b, 2.5), ("B", args.model_b, 1.5)]
    results = {}
    for name, model, det in arms:
        label = f"{name}_det{det:g}"
        batch = [{**r, "_det": det} for r in requests]
        print(f"[pointer-e2e] {label}: {len(batch)} requests, workers=2", flush=True)
        context = mp.get_context("spawn")
        with context.Pool(2, initializer=_init, initargs=(args.repo, model, det)) as pool:
            rows = list(pool.imap(_solve, batch, chunksize=1))
        path = output / f"{label}.jsonl"
        with path.open("x", encoding="utf-8") as stream:
            for row in rows: stream.write(json.dumps(row, ensure_ascii=False)+"\n")
        results[label] = rows
    baseline = {r["id"]: r for r in results["greedy_det5"]}
    report = {"requests": len(requests), "multiday_requests": sum(len(r.get("days") or []) > 1 for r in requests),
              "arms": {name: _summary(rows) for name, rows in results.items()}, "paired_vs_greedy_det5": {}}
    for name, rows in results.items():
        if name == "greedy_det5": continue
        pairs = [(r, baseline[r["id"]]) for r in rows if r.get("objective_j") is not None
                 and baseline[r["id"]].get("objective_j") is not None]
        w = sum(float(a["objective_j"]) > float(b["objective_j"])+1e-8 for a,b in pairs)
        t = sum(abs(float(a["objective_j"])-float(b["objective_j"])) <= 1e-8 for a,b in pairs)
        l = len(pairs)-w-t
        ratios = [float(a["objective_j"])/float(b["objective_j"]) for a,b in pairs
                  if abs(float(b["objective_j"])) > 1e-12]
        report["paired_vs_greedy_det5"][name] = {"n":len(pairs),"wins":w,"ties":t,"losses":l,
            "mean_j_ratio":statistics.mean(ratios) if ratios else None}
    (output / "metrics.json").write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    print(json.dumps(report, ensure_ascii=False, indent=2))


if __name__ == "__main__": main()
