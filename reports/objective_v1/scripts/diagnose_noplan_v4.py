#!/usr/bin/env python3
"""Offline diagnosis of teacher-v4 no-plan records (resumable JSONL)."""
from __future__ import annotations

import argparse
import collections
import glob
import json
import multiprocessing as mp
import os
import sys
import time
from pathlib import Path

G: dict = {}


def load_records(data_dir: Path) -> list[dict]:
    rows = []
    for path in glob.glob(str(data_dir / "**" / "teacher_*.jsonl"), recursive=True):
        with open(path, encoding="utf-8") as stream:
            for line in stream:
                if not line.strip():
                    continue
                row = json.loads(line)
                if not row.get("solution"):
                    rows.append(row)
    return sorted(rows, key=lambda row: row.get("id", ""))


def init_worker(repo: str, snapshot: str) -> None:
    os.chdir(repo)
    sys.path.insert(0, repo)
    os.environ["DAVEL_OBJECTIVE"] = "v2_candidate_e4"
    os.environ["DAVEL_SOLVER_CANDIDATES"] = "40"
    os.environ["DAVEL_ORDER_MODE"] = "hard"
    os.environ.pop("DAVEL_LEARNED_FILTER", None)
    import warnings
    warnings.filterwarnings("ignore")
    from BE.eval import baselines as B
    from BE.common import load_matrix_cells, merged_into, to_min
    from BE.app.services import profiles, rank, retrieval, soft_rules, templates
    pois = B.load_pois(snapshot)
    G.update(pois=pois, by_id={p["poi_id"]: p for p in pois},
             cells=load_matrix_cells(snapshot), profiles=profiles,
             rank=rank, retrieval=retrieval, soft_rules=soft_rules,
             templates=templates, merged_into=merged_into, to_min=to_min)


def _opening_intervals(poi: dict) -> list[tuple[int, int]]:
    import re
    from BE.common import to_min
    intervals = []
    raw_hours = poi.get("hours") or poi.get("opening_hours") or []
    if isinstance(raw_hours, str):
        raw_hours = [raw_hours]
    for value in raw_hours:
        if isinstance(value, dict):
            value = value.get("hours") or value.get("value") or ""
        for start, end in re.findall(r"(\d{1,2}:\d{2})\s*[-–]\s*(\d{1,2}:\d{2})", str(value)):
            try:
                intervals.append((to_min(start), to_min(end)))
            except (TypeError, ValueError):
                continue
    return intervals


def static_checks(trip: dict, profile: dict, pois: dict, cells: dict) -> list[dict]:
    """Cheap necessary-condition checks; these do not claim solver infeasibility."""
    from BE.app.services import templates, soft_rules
    from BE.app.services.matrix import travel_minutes
    from BE.app.services.optimizer import poi_visit_min
    from BE.common import to_min
    start = to_min(trip.get("start_time", "07:00"))
    end = to_min(trip.get("end_time", "20:00"))
    window = max(0, end - start)
    tpl_name = templates.select_template(profile) if profile else None
    out = []
    for pid in trip.get("must_visit") or []:
        poi = pois.get(pid) or {}
        checks = []
        hours = _opening_intervals(poi)
        dwell = poi_visit_min(poi)
        open_in_window = max((min(hi, end) - max(lo, start) for lo, hi in hours), default=None)
        if hours and (open_in_window is None or open_in_window < dwell):
            checks.append("not_open_long_enough_in_trip_window")
        if dwell > window:
            checks.append("dwell_exceeds_trip_window")
        if tpl_name and not templates.allows(poi, tpl_name):
            checks.append("banned_by_template")
        for other in trip.get("must_visit") or []:
            if other == pid:
                continue
            other_poi = pois.get(other) or {}
            legs = travel_minutes(cells, [pid, other])
            travel = legs.get((pid, other))
            other_dwell = poi_visit_min(other_poi)
            if travel is not None and dwell + other_dwell + int(travel) > window:
                checks.append(f"pairwise_travel_dwell_exceeds_window:{other}")
        out.append({"poi_id": pid,
                    "name": poi.get("name_vi") or poi.get("name") or pid,
                    "checks": sorted(set(checks))})
    return out


def diagnose(row: dict) -> dict:
    started = time.perf_counter()
    trip = {**row["trip"], "profile": row.get("profile") or {}, "meals": True}
    trip["must_visit"] = [G["merged_into"](G["by_id"].get(pid)) or pid
                          for pid in trip.get("must_visit") or []]
    found = G["retrieval"].retrieve(trip, G["pois"])
    ids = [candidate["poi_id"] for candidate in found["candidates"]]
    ranked = G["rank"].rank([G["by_id"][pid] for pid in ids], {"budget": trip["budget"]},
                            {"trip": trip, "hour": trip.get("start_time", "07:00")})
    plan = G["profiles"].build_plan(
        row.get("profile_name") or "balanced", trip, ranked, G["by_id"], G["cells"],
        workers=1, timeout_s=60, deterministic_time=row.get("det_time") or 5.0,
        diagnose=True)
    culprit = plan.get("infeasible_by") or {}
    return {"id": row.get("id"), "seed": row.get("seed"),
            "det_time": row.get("det_time"), "trip": row.get("trip"),
            "profile": row.get("profile"), "coverage_bucket": row.get("coverage_bucket"),
            "conflict_tags": row.get("conflict_tags") or [],
            "infeasible_by": culprit.get("rule") or "KHÔNG XÁC ĐỊNH",
            "infeasible_label": culprit.get("label") or "KHÔNG XÁC ĐỊNH",
            "blocking_poi_id": culprit.get("poi_id"),
            "blocking_poi_name": culprit.get("poi_name"),
            "static_must_visit_checks": static_checks(
                trip, trip.get("profile") or {}, G["by_id"], G["cells"]),
            "elapsed_s": round(time.perf_counter() - started, 3)}


def summarize(rows: list[dict], report_path: Path) -> None:
    reasons = collections.Counter(row["infeasible_by"] for row in rows)
    buckets = collections.Counter((row.get("coverage_bucket") or "unknown",
                                   row["infeasible_by"]) for row in rows)
    tags = collections.Counter((tag, row["infeasible_by"])
                               for row in rows for tag in row.get("conflict_tags", []))
    blockers = collections.Counter((row.get("blocking_poi_id"), row.get("blocking_poi_name"))
                                   for row in rows if row.get("blocking_poi_id"))
    order_relaxed = sum(row["infeasible_by"] == "ORDER_PREFS" for row in rows)
    lines = ["# Chẩn đoán no-plan teacher v4 (2026-12-01)", "",
             f"Tổng số record: {len(rows)}", "", "## Theo nguyên nhân", ""]
    lines.extend(f"- {key}: {value}" for key, value in sorted(reasons.items()))
    lines += ["", "## Theo bucket", ""]
    lines.extend(f"- {bucket} / {reason}: {count}"
                 for (bucket, reason), count in sorted(buckets.items()))
    lines += ["", "## Theo tag", ""]
    lines.extend(f"- {tag} / {reason}: {count}"
                 for (tag, reason), count in sorted(tags.items()))
    lines += ["", "## POI chặn thường gặp", ""]
    lines.extend(f"- {name} ({pid}): {count} lần"
                 for (pid, name), count in blockers.most_common(30))
    lines += ["", "## Order preferences", "",
              f"- Record no-plan trở nên khả thi khi bỏ precedence: {order_relaxed}", ""]
    report_path.parent.mkdir(parents=True, exist_ok=True)
    report_path.write_text("\n".join(lines), encoding="utf-8")


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--repo", default=str(Path(__file__).resolve().parents[3]))
    parser.add_argument("--data", default="C:/Users/ADMIN/Documents/code/davel_distill_data/data/teacher_v4_20261201")
    parser.add_argument("--snapshot", default="BE/data/snapshots/danang-v2")
    parser.add_argument("--out", default="C:/Users/ADMIN/Documents/code/davel_distill_data/eval/noplan_diag_v4_20261201")
    parser.add_argument("--report", default="C:/Users/ADMIN/Documents/code/davel_distill_data/NOPLAN_DIAG_V4_20261201.md")
    parser.add_argument("--workers", type=int, default=2)
    args = parser.parse_args()
    if not 1 <= args.workers <= 2:
        parser.error("--workers must be 1 or 2")
    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)
    out_path = out_dir / "diagnoses.jsonl"
    existing = {}
    if out_path.exists():
        with out_path.open(encoding="utf-8") as stream:
            for line in stream:
                if line.strip():
                    row = json.loads(line)
                    existing[row["id"]] = row
    todo = [row for row in load_records(Path(args.data)) if row.get("id") not in existing]
    snapshot = str(Path(args.repo) / args.snapshot)
    with mp.Pool(args.workers, initializer=init_worker,
                 initargs=(args.repo, snapshot)) as pool, out_path.open("a", encoding="utf-8") as out:
        for result in pool.imap(diagnose, todo, chunksize=1):
            out.write(json.dumps(result, ensure_ascii=False) + "\n")
            out.flush()
            existing[result["id"]] = result
    summarize(list(existing.values()), Path(args.report))


if __name__ == "__main__":
    main()
