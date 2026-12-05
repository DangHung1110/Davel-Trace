#!/usr/bin/env python3
"""Paired E4 end-to-end evaluation of hand-cap, filter v4 and filter v3.

Reads the original E4 pilot requests selected by test_ids.json and replans
them in three sequential arms, using the same two-worker solver budget.
"""
from __future__ import annotations

import argparse
import glob
import json
import multiprocessing as mp
import os
import statistics
import sys
import time
from pathlib import Path

ARMS = (
    ("A_hand_cap", None),
    ("B_filter_v4", "filter_v4"),
    ("C_filter_v3", "filter_v3_e4pilot"),
)
_G: dict = {}
REPORT_WORKERS = 2


def init(repo: str, objective: str, filter_dir: str | None, k: int):
    os.chdir(repo)
    sys.path.insert(0, repo)
    os.environ["DAVEL_OBJECTIVE"] = objective
    os.environ["DAVEL_SOLVER_CANDIDATES"] = str(k)
    if filter_dir:
        os.environ["DAVEL_LEARNED_FILTER"] = filter_dir
    else:
        os.environ.pop("DAVEL_LEARNED_FILTER", None)
    import warnings
    warnings.filterwarnings("ignore")
    from BE.eval import baselines as B
    from BE.common import load_matrix_cells, merged_into, to_min
    from BE.app.services import gate, objective as obj, profiles, rank, retrieval, soft_rules

    snapshot = os.path.join("BE", "data", "snapshots", "danang-v2")
    pois = B.load_pois(snapshot)
    by_id = {p["poi_id"]: p for p in pois}
    cells = load_matrix_cells(snapshot)
    _G.update(pois=pois, by_id=by_id, cells=cells, gate=gate, objective=obj,
              profiles=profiles, rank=rank, retrieval=retrieval,
              soft_rules=soft_rules, merged_into=merged_into, to_min=to_min,
              solver_statuses=[])

    # build_plan consumes optimizer results internally. Wrap its imported solver
    # call so even no-plan outcomes retain the final CP-SAT status in raw rows.
    original = profiles.optimize

    def tracked_optimize(*args, **kwargs):
        result = original(*args, **kwargs)
        _G["solver_statuses"].append(result.get("status"))
        return result

    profiles.optimize = tracked_optimize


def _meal_coverage(acts: list[dict], trip: dict, by_id: dict, soft_rules) -> dict:
    from BE.common import to_min

    start = to_min(trip.get("start_time", "07:00"))
    end = to_min(trip.get("end_time", "20:00"))
    lunch_needed = bool(trip.get("meals")) and start <= soft_rules.LUNCH_REQUIRED[0] \
        and end >= soft_rules.LUNCH_REQUIRED[1]
    lunch = (not lunch_needed or any(
        soft_rules.poi_category(by_id.get(a["poi_id"])) == "restaurant"
        and soft_rules.LUNCH_REQUIRED[0] <= to_min(a["start"]) < soft_rules.LUNCH_REQUIRED[1]
        for a in acts) or any(
        soft_rules.poi_category(by_id.get(a["poi_id"])) != "restaurant"
        and to_min(a["start"]) <= soft_rules.LUNCH_REQUIRED[0]
        and to_min(a["end"]) >= soft_rules.LUNCH_REQUIRED[1]
        and to_min(a["end"]) - to_min(a["start"]) >= 300 for a in acts))
    dinner_needed = soft_rules.covers_dinner(trip)
    dinner = (not dinner_needed or any(
        soft_rules.poi_category(by_id.get(a["poi_id"])) == "restaurant"
        and soft_rules.DINNER_REQUIRED[0] <= to_min(a["start"]) < soft_rules.DINNER_REQUIRED[1]
        for a in acts))
    return {"lunch_needed": lunch_needed, "lunch_covered": lunch,
            "dinner_needed": dinner_needed, "dinner_covered": dinner}


def solve(rec: dict) -> dict:
    started = time.perf_counter()
    _G["solver_statuses"].clear()
    trip = {**rec["trip"], "profile": rec.get("profile") or {}, "meals": True}
    from BE.app.services import plan_pipeline
    prepared = plan_pipeline.prepare(trip, _G["pois"], _G["cells"], fetch_weather=False)
    trip = prepared["trip"]
    plan = plan_pipeline.solve_prepared(prepared, rec.get("profile_name") or "balanced",
        workers=1, timeout_s=60, deterministic_time=rec.get("det_time") or 5.0, diagnose=False)
    acts = [dict(a) for a in plan.get("activities") or []]
    gate = _G["gate"].report({"activities": acts}, trip, _G["by_id"], _G["cells"]) if acts else None
    context = plan.get("_context") or {}
    shown = ((plan.get("_features") or {}).get("shown") or {})
    if not shown and plan.get("_features_by_day"):
        days = [(d or {}).get("shown") or {} for d in plan["_features_by_day"]]
        values = [d.get("j") for d in days]
        keys = {k for d in days for k in d.get("features", {})}
        shown = {"j": sum(values) if all(v is not None for v in values) else None,
                 "features": {k: sum(float(d.get("features", {}).get(k) or 0) for d in days) for k in keys}}
    features = shown.get("features") or {}
    veg_requested = _G["objective"]._vegetarian_requested(trip)
    veg_meal = None
    if veg_requested:
        veg_meal = any(
            _G["soft_rules"].poi_category(_G["by_id"].get(a["poi_id"])) == "restaurant"
            and (11 * 60 <= _G["to_min"](a["start"]) < 14 * 60
                 or 17 * 60 <= _G["to_min"](a["start"]) < 21 * 60)
            and _G["objective"].stub_keys(_G["by_id"].get(a["poi_id"]) or {}).get("vegetarian")
            for a in acts)
    return {
        "id": rec["id"], "solution": [[a["poi_id"], a["start"], a["end"]] for a in acts],
        "request": {"trip": rec["trip"], "profile": rec.get("profile"),
                    "seed": rec.get("seed"), "det_time": rec.get("det_time")},
        "has_plan": bool(acts), "gate_pass": bool(gate and gate.get("passed")),
        "gate": gate, "solver_status": (_G["solver_statuses"][-1]
                                           if _G["solver_statuses"] else None),
        "solver_statuses": list(_G["solver_statuses"]),
        "objective_j": shown.get("j"), "stops": len(acts),
        "meal_coverage": _meal_coverage(acts, trip, _G["by_id"], _G["soft_rules"]),
        "vegetarian_requested": veg_requested, "vegetarian_meal": veg_meal,
        "repeat_cap_violations": features.get("repeat_cap"),
        "ride_cap_excess_min": features.get("ride_cap"),
        "teacher_solution": rec.get("solution"),
        "elapsed_s": round(time.perf_counter() - started, 3),
    }


def _load_requests(data_dir: str, test_ids_path: str) -> list[dict]:
    wanted = set(json.loads(Path(test_ids_path).read_text(encoding="utf-8")))
    records = {}
    for path in glob.glob(os.path.join(data_dir, "**", "teacher_*.jsonl"), recursive=True):
        with open(path, encoding="utf-8") as stream:
            for line in stream:
                try:
                    row = json.loads(line)
                except json.JSONDecodeError:
                    continue
                if row.get("id") in wanted and row.get("trip") and row.get("solution") \
                        and "error" not in row:
                    records[row["id"]] = row
    missing = wanted - records.keys()
    if missing:
        raise SystemExit(f"test requests missing from pilot records: {sorted(missing)[:8]}")
    return [records[rid] for rid in sorted(wanted)]


def _summary(rows: list[dict]) -> dict:
    planned = [r for r in rows if r["has_plan"]]
    statuses = {
        "optimal": sum(r.get("solver_status") == "optimal" for r in rows),
        "feasible-timeout": sum(r.get("solver_status") in {"feasible", "feasible-timeout"}
                                 for r in rows),
        "infeasible": sum(r.get("solver_status") == "infeasible" for r in rows),
    }
    extras = {}
    for row in rows:
        status = row.get("solver_status") or "status-unavailable"
        if status not in {"optimal", "feasible", "feasible-timeout", "infeasible"}:
            extras[status] = extras.get(status, 0) + 1
    times = [r["elapsed_s"] for r in rows]
    def pct(values, p):
        if not values:
            return None
        values = sorted(values)
        return values[max(0, min(len(values) - 1, int((len(values) - 1) * p + 0.5)))]
    def coverage(key, need_key):
        eligible = [r for r in planned if r["meal_coverage"][need_key]]
        return {"covered": sum(r["meal_coverage"][key] for r in eligible),
                "n": len(eligible)}
    veg = [r for r in planned if r["vegetarian_requested"]]
    return {
        "n": len(rows), "planned": len(planned),
        "gate_pass": sum(r["gate_pass"] for r in rows),
        "status_mix": statuses, "other_statuses": extras,
        "wall_median_s": statistics.median(times) if times else None,
        "wall_mean_s": statistics.mean(times) if times else None,
        "wall_p90_s": pct(times, .9),
        "stops_mean": statistics.mean([r["stops"] for r in planned]) if planned else None,
        "lunch": coverage("lunch_covered", "lunch_needed"),
        "dinner": coverage("dinner_covered", "dinner_needed"),
        "vegetarian": {"covered": sum(r["vegetarian_meal"] for r in veg), "n": len(veg)},
        "repeat_cap_days": sum(float(r.get("repeat_cap_violations") or 0) > 0 for r in planned),
        "ride_cap_days": sum(float(r.get("ride_cap_excess_min") or 0) > 0 for r in planned),
    }


def _paired(rows: list[dict], baseline: dict[str, dict]) -> dict:
    comparable = [(r, baseline[r["id"]]) for r in rows
                  if r["id"] in baseline and r.get("objective_j") is not None
                  and baseline[r["id"]].get("objective_j") is not None]
    wins = ties = losses = 0
    ratios = []
    for row, base in comparable:
        value, ref = float(row["objective_j"]), float(base["objective_j"])
        wins += value > ref + 1e-8
        losses += value < ref - 1e-8
        ties += abs(value - ref) <= 1e-8
        if abs(ref) > 1e-12:
            ratios.append(value / ref)
    common = [(r, baseline[r["id"]]) for r in rows if r.get("has_plan")
              and baseline.get(r["id"], {}).get("has_plan")]
    identical = sum(r["solution"] == b["solution"] for r, b in common)
    return {"comparable": len(comparable), "wins": wins, "ties": ties,
            "losses": losses, "mean_ratio": statistics.mean(ratios) if ratios else None,
            "ratio_n": len(ratios), "identical": identical, "identical_n": len(common)}


def _fmt_ratio(value):
    return "KHÔNG XÁC ĐỊNH" if value is None else f"{value:.3f}×"


def write_report(path: str, results: dict[str, list[dict]]) -> None:
    summaries = {arm: _summary(rows) for arm, rows in results.items()}
    base = {r["id"]: r for r in results[ARMS[0][0]]}
    paired = {arm: _paired(rows, base) for arm, rows in results.items()
              if arm != ARMS[0][0]}
    labels = {ARMS[0][0]: "A · cap tay E4", ARMS[1][0]: "B · filter v4",
              ARMS[2][0]: "C · filter v3 E4"}
    lines = ["# E4 filter v4 end-to-end eval", "",
             f"{len(results[ARMS[0][0]])} request held-out từ test IDs teacher v4; dựng lại trực tiếp từ record JSONL gốc (request, profile, seed/det_time), không gọi generator. Ba arm chạy tuần tự, mỗi arm dùng {REPORT_WORKERS} workers, K=40, timeout 60 s/call, deterministic_time theo record, objective `v2_candidate_e4`. Wall time là end-to-end trên một request, không phải tổng tiến trình. Các chỉ số meal/vegetarian tính trên lịch có lời giải; các mẫu số được ghi kèm.", "",
             "| Arm | Có lịch / gate pass | Solver: optimal / feasible-timeout / infeasible | Wall p50 / mean / p90 (s) | Stops TB | J so A (mean ratio; W/T/L) | Giống A | Lunch | Dinner | Bữa chay (request chay) | Repeat-cap ngày | Ride-cap ngày |",
             "|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|"]
    for arm, _ in ARMS:
        s = summaries[arm]
        p = paired.get(arm)
        objective = "A" if p is None else f"{_fmt_ratio(p['mean_ratio'])}; {p['wins']}/{p['ties']}/{p['losses']} (n={p['comparable']})"
        identical = "—" if p is None else f"{p['identical']}/{p['identical_n']}"
        meal = lambda key: f"{s[key]['covered']}/{s[key]['n']}" if s[key]["n"] else "KHÔNG XÁC ĐỊNH"
        veg = f"{s['vegetarian']['covered']}/{s['vegetarian']['n']}" if s['vegetarian']["n"] else "KHÔNG XÁC ĐỊNH"
        def num(value): return "KHÔNG XÁC ĐỊNH" if value is None else f"{value:.2f}"
        status = (f"{s['status_mix']['optimal']} / {s['status_mix']['feasible-timeout']} / "
                  f"{s['status_mix']['infeasible']}")
        if s["other_statuses"]:
            status += f"; other={s['other_statuses']}"
        lines.append(
            f"| {labels[arm]} | {s['planned']}/{s['n']} · {s['gate_pass']}/{s['n']} | "
            f"{status} | {num(s['wall_median_s'])} / {num(s['wall_mean_s'])} / {num(s['wall_p90_s'])} | "
            f"{num(s['stops_mean'])} | {objective} | {identical} | {meal('lunch')} | {meal('dinner')} | {veg} | "
            f"{s['repeat_cap_days']}/{s['planned']} | {s['ride_cap_days']}/{s['planned']} |"
        )
    b = summaries[ARMS[1][0]]
    c = summaries[ARMS[2][0]]
    pb, pc = paired[ARMS[1][0]], paired[ARMS[2][0]]
    lines += ["", "## Đọc kết quả", "",
              f"- Filter v4 so với cap tay: J thắng/hòa/thua {pb['wins']}/{pb['ties']}/{pb['losses']} trên {pb['comparable']} cặp có cả hai lịch; mean ratio { _fmt_ratio(pb['mean_ratio']) }. Lịch giống hoàn toàn: {pb['identical']}/{pb['identical_n']} cặp cùng có lịch.",
              f"- Filter v3 so với cap tay: J thắng/hòa/thua {pc['wins']}/{pc['ties']}/{pc['losses']} trên {pc['comparable']} cặp có cả hai lịch; mean ratio { _fmt_ratio(pc['mean_ratio']) }. Lịch giống hoàn toàn: {pc['identical']}/{pc['identical_n']}.",
              f"- Số lịch có lời giải B/C lần lượt {b['planned']}/{b['n']} và {c['planned']}/{c['n']}; gate pass đo trên đủ {b['n']}/{c['n']} request, no-plan tính là không pass.",
              f"- Rule E4 còn vi phạm: B repeat-cap {b['repeat_cap_days']} ngày, ride-cap {b['ride_cap_days']} ngày; C repeat-cap {c['repeat_cap_days']}, ride-cap {c['ride_cap_days']}.",
              "- Đây là 80 request synthetic held-out cùng một pilot, candidate filter và objective đều chạy trên snapshot cố định; chỉ số không đại diện cho chất lượng với khách thật. E4 objective J dùng so sánh trong từng request, không phải thang điểm tuyệt đối giữa trip khác nhau.",
              "", "## Giới hạn", "",
              "- Không có lịch người dùng viết làm gold; test này đo ảnh hưởng end-to-end của candidate pool lên solver/gate và E4 objective, không đo mức giống lịch thực tế.",
              "- Bữa chay chỉ xác định theo tag `mon_chay` hiện có trong snapshot. Thiếu tag không chứng minh nhà hàng không có món chay.",
              "- Ratio J không tính khi baseline J bằng 0; nếu không có cặp hợp lệ, báo KHÔNG XÁC ĐỊNH. `feasible-timeout` là CP-SAT status `feasible`; trạng thái khác được liệt kê riêng.", ""]
    Path(path).write_text("\n".join(lines), encoding="utf-8")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--repo", required=True)
    parser.add_argument("--data", required=True)
    parser.add_argument("--test-ids", required=True)
    parser.add_argument("--models", required=True)
    parser.add_argument("--out-dir", required=True)
    parser.add_argument("--report", required=True)
    parser.add_argument("--workers", type=int, default=2)
    args = parser.parse_args()
    if not 1 <= args.workers <= 4:
        raise SystemExit("workers must be 1 through 4")
    global REPORT_WORKERS
    REPORT_WORKERS = args.workers
    out_dir = Path(args.out_dir)
    report_path = Path(args.report)
    expected = [out_dir / f"{name}.jsonl" for name, _ in ARMS]
    if report_path.exists():
        raise SystemExit("refusing to overwrite existing report")
    requests = _load_requests(args.data, args.test_ids)
    all_results = {}
    if out_dir.exists():
        if not all(path.is_file() for path in expected):
            raise SystemExit("existing output directory is incomplete; refusing to overwrite or resume")
        for (name, _), path in zip(ARMS, expected):
            rows = [json.loads(line) for line in path.read_text(encoding="utf-8").splitlines()
                    if line.strip()]
            if len(rows) != len(requests) or {r["id"] for r in rows} != {r["id"] for r in requests}:
                raise SystemExit(f"existing raw output is incomplete or has wrong IDs: {path}")
            all_results[name] = rows
    else:
        if any(path.exists() for path in expected):
            raise SystemExit("raw output exists outside output directory; refusing overwrite")
        out_dir.mkdir(parents=True)
        models = Path(args.models)
        for name, model_name in ARMS:
            filter_dir = str(models / model_name) if model_name else None
            output = out_dir / f"{name}.jsonl"
            print(f"[eval] {name}: {len(requests)} requests, workers={args.workers}", flush=True)
            context = mp.get_context("spawn")
            rows = []
            with context.Pool(args.workers, initializer=init,
                              initargs=(args.repo, "BE/app/services/objective_weights/v2_candidate_e4.json",
                                        filter_dir, 40)) as pool, output.open("x", encoding="utf-8") as stream:
                for index, row in enumerate(pool.imap_unordered(solve, requests, chunksize=1), 1):
                    rows.append(row)
                    stream.write(json.dumps(row, ensure_ascii=False) + "\n")
                    stream.flush()
                    if index % 20 == 0 or index == len(requests):
                        print(f"[eval] {name} {index}/{len(requests)}", flush=True)
            if len(rows) != len(requests) or len({row["id"] for row in rows}) != len(requests):
                raise RuntimeError(f"incomplete or duplicate results for {name}: {len(rows)}/{len(requests)}")
            all_results[name] = rows
    write_report(str(report_path), all_results)
    print(f"[eval] report: {report_path}", flush=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
