#!/usr/bin/env python3
"""Resumable paired E4 pointer evaluation; runtime and trained features unchanged."""
from __future__ import annotations

import argparse
import ctypes
import hashlib
import json
import math
import multiprocessing as mp
import os
import random
import statistics
import subprocess
import sys
import time
import traceback
import zipfile
from collections import Counter, defaultdict
from pathlib import Path

G = {}
ARMS = (("reference_det5", "", 5.0), ("control_det2.5", "", 2.5),
        ("pointer_a_det2.5", "a", 2.5), ("pointer_b_det2.5", "b", 2.5))


def free_mb():
    if os.name == "nt":
        class Memory(ctypes.Structure):
            _fields_ = [("length", ctypes.c_ulong), ("load", ctypes.c_ulong),
                        *[(k, ctypes.c_ulonglong) for k in
                          ("total", "available", "page", "free_page", "virtual", "free_virtual", "extended")]]
        state = Memory()
        state.length = ctypes.sizeof(state)
        if not ctypes.windll.kernel32.GlobalMemoryStatusEx(ctypes.byref(state)):
            raise OSError("Cannot read free physical RAM")
        return state.available / 1048576
    for line in Path("/proc/meminfo").read_text().splitlines():
        if line.startswith("MemAvailable:"):
            return int(line.split()[1]) / 1024
    raise OSError("Cannot read available RAM")


def check_memory():
    available = free_mb()
    if available < 500:
        raise MemoryError(f"STOP: available RAM {available:.1f} MB < 500 MB; no automatic restart")
    return available


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def load_outputs(path):
    rows = {}
    if path.exists():
        for line in path.read_text(encoding="utf-8").splitlines():
            row = json.loads(line)
            if row["id"] in rows:
                raise ValueError(f"Duplicate id in {path}: {row['id']}")
            rows[row["id"]] = row
    return rows


def requests(data, ids_file, seed, count):
    wanted = set(json.loads(Path(ids_file).read_text(encoding="utf-8")))
    rows = {}
    def streams():
        for path in sorted(Path(data).rglob("teacher_*.jsonl")):
            with path.open(encoding="utf-8") as stream:
                yield str(path), stream
        for path in sorted(Path(data).glob("teacher_shared_shard*.zip")):
            with zipfile.ZipFile(path) as archive:
                for name in sorted(archive.namelist()):
                    if Path(name).match("teacher_*.jsonl"):
                        with archive.open(name) as stream:
                            yield f"{path}:{name}", stream
    for path, stream in streams():
        for line in stream:
            row = json.loads(line)
            if row.get("id") in wanted:
                if row["id"] in rows:
                    raise ValueError(f"Duplicate held-out record {row['id']} ({path})")
                rows[row["id"]] = row
    if wanted - rows.keys():
        raise ValueError(f"Missing {len(wanted-rows.keys())} held-out requests")
    if not 1 <= count <= len(rows):
        raise ValueError("Invalid sample size")
    groups = defaultdict(list)
    for row in sorted(rows.values(), key=lambda r: r["id"]):
        groups[row["coverage_bucket"]].append(row)
    exact = {b: count * len(rs) / len(rows) for b, rs in groups.items()}
    sizes = {b: int(n) for b, n in exact.items()}
    for b in sorted(groups, key=lambda b: (-(exact[b] - sizes[b]), b))[:count-sum(sizes.values())]:
        sizes[b] += 1
    rng = random.Random(seed)
    selected = []
    for bucket in sorted(groups):
        selected.extend(rng.sample(groups[bucket], sizes[bucket]))
    return sorted(selected, key=lambda r: r["id"]), dict(Counter(r["coverage_bucket"] for r in rows.values()))


def init_worker(repo, model):
    os.chdir(repo)
    sys.path.insert(0, repo)
    os.environ.update(DAVEL_OBJECTIVE="v2_candidate_e4", DAVEL_SOLVER_CANDIDATES="40",
                      DAVEL_ORDER_MODE="hybrid", OMP_NUM_THREADS="1", OPENBLAS_NUM_THREADS="1",
                      MKL_NUM_THREADS="1")
    os.environ.pop("DAVEL_LEARNED_FILTER", None)
    os.environ.pop("DAVEL_POINTER", None)
    if model:
        os.environ["DAVEL_POINTER"] = model
    from BE.eval import baselines
    from BE.common import load_matrix_cells
    from BE.app.services import profiles
    snapshot = "BE/data/snapshots/danang-v2"
    G.update(pois=baselines.load_pois(snapshot), cells=load_matrix_cells(snapshot), calls=[], hint_calls=0)
    original = profiles.optimize
    def tracked(*args, **kwargs):
        result = original(*args, **kwargs)
        G["calls"].append(result.get("status"))
        return result
    profiles.optimize = tracked
    if model:
        from BE.app.services import pointer_hint
        pointer_hint._load(model)  # Fail explicitly instead of silently benchmarking a missing artifact.
        score_group = pointer_hint.score_group
        def tracked_score(items):
            scores = score_group(items)
            if scores is not None:
                G["hint_calls"] += 1
            return scores
        pointer_hint.score_group = tracked_score


def solve(row):
    started = time.perf_counter()
    G["calls"].clear()
    G["hint_calls"] = 0
    try:
        check_memory()
        from BE.app.services import plan_pipeline, gate, pool
        trip = {**row["trip"], "profile": row.get("profile") or {}, "meals": True}
        prepared = plan_pipeline.prepare(trip, G["pois"], G["cells"], fetch_weather=False)
        plan = plan_pipeline.solve_prepared(prepared, row.get("profile_name") or "balanced",
            workers=1, timeout_s=60, deterministic_time=row["_det"], pool_wall_cap_s=0.0)
        acts = plan.get("activities") or []
        shown = ((plan.get("_features") or {}).get("shown") or {})
        if not shown and plan.get("_features_by_day"):
            days = [(day or {}).get("shown") or {} for day in plan["_features_by_day"]]
            values = [day.get("j") for day in days]
            shown = {"j": sum(values) if all(v is not None for v in values) else None}
        report = gate.report({"activities": [dict(a) for a in acts]},
            plan_pipeline.requested_trip(prepared), prepared["allowed_by_id"], prepared["cells"]) if acts else None
        return dict(id=row["id"], coverage_bucket=row["coverage_bucket"], has_plan=bool(acts),
            request_complete=bool(acts) and pool.request_complete(plan), gate=report,
            solver_status=next((s for s in reversed(G["calls"]) if s in ("optimal", "feasible-timeout")),
                               G["calls"][-1] if G["calls"] else None),
            solver_calls=list(G["calls"]), pointer_score_calls=G["hint_calls"],
            objective_j=shown.get("j"), stops=len(acts), activity_match=plan.get("activity_match") or [],
            warnings=plan.get("warnings") or [],
            solution=[[a.get("poi_id"), a.get("start"), a.get("end"), a.get("day", 1)] for a in acts],
            elapsed_s=round(time.perf_counter()-started, 3))
    except Exception:
        return dict(id=row["id"], error=traceback.format_exc(), elapsed_s=round(time.perf_counter()-started, 3))


def percentile(values, p):
    return sorted(values)[math.ceil((len(values)-1)*p)] if values else None


def paired(rows, reference):
    common = [(row, reference[row["id"]]) for row in rows if row["id"] in reference]
    pairs = [(a, b) for a, b in common if a.get("has_plan") and b.get("has_plan")
             and a.get("objective_j") is not None and b.get("objective_j") is not None]
    ratios = [a["objective_j"]/b["objective_j"] for a, b in pairs if abs(b["objective_j"]) > 1e-9]
    # Raw J ratio reverses ordering when reference J is negative. Keep it for audit,
    # but apply the 1% loss gate to signed, reference-magnitude-normalized deltas.
    retention = [1+(a["objective_j"]-b["objective_j"])/abs(b["objective_j"])
                 for a, b in pairs if abs(b["objective_j"]) > 1e-9]
    losses = [a["id"] for a, b in pairs
              if a["objective_j"] < b["objective_j"]-.01*abs(b["objective_j"])-1e-8]
    return dict(n=len(common), paired_j_n=len(pairs), raw_ratio_n=len(ratios),
        negative_reference_n=sum(b["objective_j"] < 0 for _, b in pairs),
        j_ratio_mean=statistics.mean(ratios) if ratios else None, j_ratio_p5=percentile(ratios,.05),
        signed_retention_mean=statistics.mean(retention) if retention else None,
        signed_retention_p5=percentile(retention,.05), j_ge_99_n=len(pairs)-len(losses),
        j_ge_99_pct=100*(len(pairs)-len(losses))/len(pairs) if pairs else None,
        quality_loss_ids=losses,
        extra_no_plan_ids=[a["id"] for a,b in common if b.get("has_plan") and not a.get("has_plan")],
        complete_regression_ids=[a["id"] for a,b in common if b.get("request_complete") and not a.get("request_complete")],
        wins=sum(a["objective_j"] > b["objective_j"]+1e-8 for a,b in pairs),
        ties=sum(abs(a["objective_j"]-b["objective_j"]) <= 1e-8 for a,b in pairs),
        losses=sum(a["objective_j"] < b["objective_j"]-1e-8 for a,b in pairs))


def metrics(output, selected):
    arms = {name: list(load_outputs(output/f"{name}.jsonl").values()) for name, _, _ in ARMS}
    reference = {r["id"]: r for r in arms["reference_det5"]}
    result = {"target_n": len(selected), "arms": {}, "paired_vs_reference": {}, "paired_vs_control": {}}
    for name, rows in arms.items():
        times = [r["elapsed_s"] for r in rows]
        result["arms"][name] = dict(n=len(rows), errors=sum("error" in r for r in rows),
            planned=sum(bool(r.get("has_plan")) for r in rows),
            request_complete=sum(bool(r.get("request_complete")) for r in rows),
            hard_gate_pass=sum(bool((r.get("gate") or {}).get("passed")) for r in rows),
            status_mix=dict(Counter(r.get("solver_status") or "status-unavailable" for r in rows)),
            wall_p50_s=statistics.median(times) if times else None, wall_p95_s=percentile(times,.95),
            wall_max_s=max(times) if times else None,
            pointer_score_calls=sum(r.get("pointer_score_calls",0) for r in rows))
        comparison = paired(rows, reference)
        full = len(rows) == len(reference) == len(selected)
        comparison["passes_gate"] = bool(full and not result["arms"][name]["errors"]
            and not comparison["quality_loss_ids"] and not comparison["extra_no_plan_ids"]
            and not comparison["complete_regression_ids"]
            and comparison["paired_j_n"] == result["arms"]["reference_det5"]["planned"]
            and result["arms"][name]["hard_gate_pass"] == result["arms"][name]["planned"])
        result["paired_vs_reference"][name] = comparison
    control = {r["id"]: r for r in arms["control_det2.5"]}
    for name in ("pointer_a_det2.5", "pointer_b_det2.5"):
        result["paired_vs_control"][name] = paired(arms[name], control)
    (output/"metrics.json").write_text(json.dumps(result, ensure_ascii=False, indent=2),encoding="utf-8")
    return result


def main():
    ap = argparse.ArgumentParser()
    for option in ("repo", "data", "test-ids", "model-a", "model-b", "out"):
        ap.add_argument("--"+option, required=True)
    ap.add_argument("--workers", type=int, default=2)
    ap.add_argument("--seed", type=int, default=20261201)
    ap.add_argument("--count", type=int, default=200)
    ap.add_argument("--summary-only", action="store_true")
    args = ap.parse_args()
    if not 1 <= args.workers <= 2:
        raise SystemExit("At most two solver workers")
    sys.path.insert(0, args.repo)
    from BE.app.services.plan_pipeline import source_fingerprint
    selected, population = requests(args.data, args.test_ids, args.seed, args.count)
    output = Path(args.out)
    output.mkdir(parents=True,exist_ok=True)
    contract = dict(repo=str(Path(args.repo).resolve()), revision=subprocess.check_output(
        ["git","rev-parse","HEAD"],cwd=args.repo,text=True).strip(),
        source_sha256=source_fingerprint(args.repo), script_sha256=sha(__file__),
        test_ids_sha256=sha(args.test_ids), seed=args.seed, workers=args.workers,
        objective="v2_candidate_e4", objective_sha256=sha(Path(args.repo)/"BE/app/services/objective_weights/v2_candidate_e4.json"),
        pool_wall_cap_s=0.0, wall_s=60, order_mode="hybrid", weather="fixed_prior_30c_zero_rain",
        population=population, sample=dict(Counter(r["coverage_bucket"] for r in selected)),
        requests_sha256=hashlib.sha256(json.dumps(selected,sort_keys=True).encode()).hexdigest(),
        ids=[r["id"] for r in selected], models={})
    for name, path in (("a", args.model_a),("b", args.model_b)):
        contract["models"][name] = {p.name: sha(p) for p in sorted(Path(path).iterdir()) if p.is_file()}
    manifest = output/"manifest.json"
    if manifest.exists():
        if json.loads(manifest.read_text(encoding="utf-8")) != contract:
            raise ValueError("Resume contract changed; use a new output directory")
    else:
        manifest.write_text(json.dumps(contract,indent=2),encoding="utf-8")
    if args.summary_only:
        print(json.dumps(metrics(output,selected),indent=2))
        return
    if os.name == "nt":
        ctypes.windll.kernel32.SetThreadExecutionState(0x80000001)
    try:
        for name, kind, det in ARMS:
            check_memory()
            path = output/f"{name}.jsonl"
            done = load_outputs(path)
            if set(done)-set(contract["ids"]) or any("error" in r for r in done.values()):
                raise ValueError("Unexpected ids/errors in existing output; inspect without rewriting")
            pending = [{**r,"_det":det} for r in selected if r["id"] not in done]
            print(f"{name}: {len(done)} done, {len(pending)} pending; available RAM {free_mb():.0f} MB",flush=True)
            if not pending:
                continue
            model = {"a":args.model_a,"b":args.model_b}.get(kind,"")
            pool = mp.get_context("spawn").Pool(args.workers,initializer=init_worker,initargs=(args.repo,model))
            try:
                batch = iter(pending)
                active = []
                with path.open("a",encoding="utf-8") as stream:
                    while True:
                        check_memory()
                        while len(active) < args.workers:
                            row = next(batch,None)
                            if row is None:
                                break
                            active.append(pool.apply_async(solve,(row,)))
                        if not active:
                            break
                        for job in list(active):
                            if job.ready():
                                result = job.get()
                                stream.write(json.dumps(result,ensure_ascii=False)+"\n")
                                stream.flush()
                                done[result["id"]] = result
                                active.remove(job)
                                print(f"{name} {len(done)}/{len(selected)} {result['id']} {result['elapsed_s']}s",flush=True)
                                if "error" in result:
                                    raise RuntimeError(result["error"])
                        time.sleep(1)
                pool.close()
                pool.join()
            except BaseException:
                pool.terminate()
                pool.join()
                raise
            metrics(output,selected)
        metrics(output,selected)
    finally:
        if os.name == "nt":
            ctypes.windll.kernel32.SetThreadExecutionState(0x80000000)


if __name__ == "__main__":
    main()
