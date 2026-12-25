"""Fixed-sample HARD/HYBRID/SOFT order-preference experiment.

Writes raw evaluation files outside the repository; no labels are generated.
"""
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
from collections import Counter, defaultdict
from pathlib import Path

MODES = ("hard", "hybrid", "soft:30", "soft:100")
BUCKETS = ("gold_variant", "conflict", "multiday", "random")
ROOT = Path(__file__).resolve().parents[3]
G: dict = {}


def load_records(data: Path) -> list[dict]:
    rows = []
    for name in glob.glob(str(data / "**" / "teacher_*.jsonl"), recursive=True):
        with open(name, encoding="utf-8") as stream:
            for line in stream:
                row = json.loads(line)
                if row.get("trip", {}).get("order_prefs"):
                    rows.append(row)
    return rows


def _allocate(groups: dict[tuple, list[dict]], total: int) -> dict[tuple, int]:
    size = sum(map(len, groups.values()))
    exact = {key: total * len(rows) / size for key, rows in groups.items()}
    counts = {key: min(len(groups[key]), int(value)) for key, value in exact.items()}
    left = total - sum(counts.values())
    for key in sorted(groups, key=lambda k: (-(exact[k] - int(exact[k])), str(k))):
        if left and counts[key] < len(groups[key]):
            counts[key] += 1
            left -= 1
    if left:
        raise ValueError(f"sample stratum capacity short by {left}")
    return counts


def sample(rows: list[dict], seed: int = 20261201) -> list[dict]:
    rng = random.Random(seed)
    selected = []
    for has_plan, target in ((True, 120), (False, 80)):
        strata: dict[tuple, list[dict]] = defaultdict(list)
        for row in rows:
            if bool(row.get("solution")) != has_plan:
                continue
            bucket = row.get("coverage_bucket", "unknown")
            reversed_geo = "order_reversed_vs_geography" in (row.get("conflict_tags") or [])
            strata[(bucket, reversed_geo)].append(row)
        for key, n in _allocate(strata, target).items():
            selected.extend(rng.sample(strata[key], n))
    return sorted(selected, key=lambda row: row["id"])


def init_worker(repo: str, mode: str):
    os.chdir(repo)
    sys.path.insert(0, repo)
    os.environ["DAVEL_OBJECTIVE"] = "v2_candidate_e4"
    os.environ["DAVEL_SOLVER_CANDIDATES"] = "40"
    os.environ.pop("DAVEL_LEARNED_FILTER", None)
    os.environ["DAVEL_ORDER_MODE"] = mode
    import warnings
    warnings.filterwarnings("ignore")
    from BE.eval import baselines as B
    from BE.common import load_matrix_cells
    from BE.app.services import gate, objective, profiles, rank, retrieval, soft_rules

    snapshot = os.path.join(repo, "BE", "data", "snapshots", "danang-v2")
    pois = B.load_pois(snapshot)
    G.update(pois=pois, by_id={p["poi_id"]: p for p in pois},
             cells=load_matrix_cells(snapshot), gate=gate, objective=objective,
             profiles=profiles, rank=rank, retrieval=retrieval,
             soft_rules=soft_rules, mode=mode, solver_statuses=[])
    original = profiles.optimize

    def tracked(*args, **kwargs):
        result = original(*args, **kwargs)
        G["solver_statuses"].append(result.get("status"))
        G["order_violations"] = result.get("soft_precedence_violations", 0)
        return result

    profiles.optimize = tracked


def solve(row: dict) -> dict:
    started = time.perf_counter()
    G["solver_statuses"].clear()
    G["order_violations"] = 0
    trip = {**row["trip"], "profile": row.get("profile") or {}, "meals": True}
    from BE.common import merged_into, to_min
    by_id = G["by_id"]
    trip["must_visit"] = [merged_into(by_id.get(pid)) or pid
                          for pid in trip.get("must_visit") or []]
    found = G["retrieval"].retrieve(trip, G["pois"])
    ids = [p["poi_id"] for p in found["candidates"]]
    ranked = G["rank"].rank([by_id[pid] for pid in ids], {"budget": trip["budget"]},
                            {"trip": trip, "hour": trip.get("start_time", "07:00")})
    plan = G["profiles"].build_plan(
        row.get("profile_name") or "balanced", trip, ranked, by_id, G["cells"],
        workers=1, timeout_s=60, deterministic_time=row.get("det_time") or 5.0,
        diagnose=False)
    acts = plan.get("activities") or []
    ids_in_plan = [a["poi_id"] for a in acts]
    positions = {pid: i for i, pid in enumerate(ids_in_plan)}
    prefs = [tuple(pair) for pair in trip.get("order_prefs") or [] if len(pair) == 2]
    pair_results = []
    for first, then in prefs:
        both = first in positions and then in positions
        respected = (not both or
                     to_min(acts[positions[then]]["start"]) >=
                     to_min(acts[positions[first]]["end"]))
        pair_results.append({"first": first, "then": then, "both_present": both,
                             "respected": respected})
    shown = ((plan.get("_features") or {}).get("shown") or {})
    status = (G["solver_statuses"][-1] if G["solver_statuses"] else
              (plan.get("_features") or {}).get("status"))
    from BE.app.services import soft_rules
    start, end = to_min(trip.get("start_time", "07:00")), to_min(trip.get("end_time", "20:00"))
    lunch_needed = bool(trip.get("meals")) and start <= 660 and end >= 780
    dinner_needed = soft_rules.covers_dinner(trip)
    def meal_at(lo, hi):
        return any(soft_rules.poi_category(by_id.get(a["poi_id"])) == "restaurant"
                   and lo <= to_min(a["start"]) < hi for a in acts)
    veg_needed = G["objective"]._vegetarian_requested(trip)
    veg_meal = any(soft_rules.poi_category(by_id.get(a["poi_id"])) == "restaurant"
                   and G["objective"].stub_keys(by_id.get(a["poi_id"]) or {}).get("vegetarian")
                   and (660 <= to_min(a["start"]) < 840 or 1020 <= to_min(a["start"]) < 1260)
                   for a in acts) if veg_needed else None
    return {
        "id": row["id"], "mode": G["mode"], "originally_had_plan": bool(row.get("solution")),
        "trip": row["trip"], "profile": row.get("profile"), "seed": row.get("seed"),
        "det_time": row.get("det_time"),
        "solution": [[a["poi_id"], a.get("start"), a.get("end")] for a in acts],
        "warnings": plan.get("warnings") or [], "has_plan": bool(acts),
        "order_pairs": pair_results, "soft_order_violations": G["order_violations"],
        "e4_j": shown.get("j"), "stops": len(acts),
        "ride_min": plan.get("travel_min"), "lunch_needed": lunch_needed,
        "lunch_covered": (not lunch_needed or meal_at(660, 840)),
        "dinner_needed": dinner_needed,
        "dinner_covered": (not dinner_needed or meal_at(1020, 1260)),
        "vegetarian_requested": veg_needed, "vegetarian_meal": veg_meal,
        "solver_status": status, "elapsed_s": round(time.perf_counter() - started, 3),
    }


def load_outputs(path: Path) -> dict[str, dict]:
    rows = {}
    for line in path.read_text(encoding="utf-8").splitlines():
        if not line.strip():
            continue
        row = json.loads(line)
        rid = row["id"]
        if rid in rows:
            raise ValueError(f"Duplicate request id {rid} in resumable output {path}")
        rows[rid] = row
    return rows


def pct(rows: list[dict], key: str, p: float) -> float | None:
    values = sorted(float(r[key]) for r in rows if r.get(key) is not None)
    if not values:
        return None
    return round(values[round((len(values) - 1) * p)], 3)


def summary(rows: list[dict], hard: dict[str, dict]) -> dict:
    plans = [r for r in rows if r["has_plan"]]
    pairs = [pair for r in plans for pair in r["order_pairs"] if pair["both_present"]]
    hard_feasible = [hard[r["id"]] for r in rows if hard[r["id"]]["has_plan"]]
    hard_feasible_ids = {r["id"] for r in hard_feasible}
    arm_hard_plans = [r for r in plans if r["id"] in hard_feasible_ids]
    same_hard = sum(r["solution"] == hard[r["id"]]["solution"] for r in rows)
    statuses = Counter(r.get("solver_status") or "status-unavailable" for r in rows)
    def coverage(need, have):
        eligible = [r for r in plans if r.get(need)]
        return {"covered": sum(bool(r.get(have)) for r in eligible), "n": len(eligible)}
    veg = [r for r in plans if r.get("vegetarian_requested")]
    return {
        "n": len(rows), "plan_rate": len(plans) / len(rows) if rows else None,
        "plan_rate_original_no_plan": (sum(r["has_plan"] for r in rows if not r["originally_had_plan"])
                                       / max(1, sum(not r["originally_had_plan"] for r in rows))),
        "order_respected_pair_rate": sum(p["respected"] for p in pairs) / max(1, len(pairs)),
        "order_respected_plan_rate": sum(all(p["respected"] for p in r["order_pairs"] if p["both_present"])
                                          for r in plans) / max(1, len(plans)),
        "order_respected_plan_rate_on_hard_feasible": (
            sum(all(p["respected"] for p in r["order_pairs"] if p["both_present"])
                for r in arm_hard_plans) / max(1, len(arm_hard_plans))),
        "order_pair_presence_rate": len(pairs) / max(1, sum(len(r["order_pairs"]) for r in plans)),
        "hard_feasible_n": len(hard_feasible),
        "silent_override_rate_on_hard_feasible": (
            sum(any(p["both_present"] and not p["respected"] for p in r["order_pairs"])
                for r in rows if hard[r["id"]]["has_plan"])
            / max(1, len(hard_feasible))),
        "e4_j_mean": (round(statistics.mean(r["e4_j"] for r in plans if r.get("e4_j") is not None), 3)
                      if any(r.get("e4_j") is not None for r in plans) else None),
        "stops_mean": round(statistics.mean(r["stops"] for r in plans), 3) if plans else None,
        "ride_min_mean": round(statistics.mean(r["ride_min"] for r in plans
                                                if r.get("ride_min") is not None), 3)
                         if any(r.get("ride_min") is not None for r in plans) else None,
        "lunch": coverage("lunch_needed", "lunch_covered"),
        "dinner": coverage("dinner_needed", "dinner_covered"),
        "vegetarian": {"covered": sum(bool(r.get("vegetarian_meal")) for r in veg), "n": len(veg)},
        "wall_p50_s": pct(rows, "elapsed_s", .5), "wall_p90_s": pct(rows, "elapsed_s", .9),
        "status_mix": dict(statuses), "identical_to_hard": same_hard,
    }


def _order_text(row: dict, by_id: dict) -> str:
    def name(pid):
        poi = by_id.get(pid) or {}
        return poi.get("name_vi") or poi.get("name") or pid
    return "; ".join(f"muốn đi {name(a)} trước {name(b)}" for a, b in
                      row.get("trip", {}).get("order_prefs") or [])


def render_blind(out: Path, by_id: dict, rows_by_mode: dict[str, dict[str, dict]]) -> dict:
    counts = {}
    rng = random.Random(20261201)
    for label, mode in (("hybrid_vs_soft30", "soft:30"),
                        ("hybrid_vs_soft100", "soft:100")):
        ids = sorted(rows_by_mode["hybrid"].keys())
        pairs, excluded = [], 0
        for rid in ids:
            h, s, hard = (rows_by_mode[k][rid] for k in ("hybrid", mode, "hard"))
            if not hard["has_plan"] and (h["has_plan"] or s["has_plan"]):
                excluded += 1
                continue
            if h["solution"] != s["solution"] and hard["has_plan"]:
                pairs.append((rid, h, s))
        rng.shuffle(pairs)
        folder = out / "judge" / label
        keys = folder / "keys"
        keys.mkdir(parents=True, exist_ok=True)
        for offset in range(0, len(pairs), 8):
            chunk_no = offset // 8 + 1
            items = pairs[offset:offset + 8]
            key = []
            pass1_lines = []
            for n, (rid, h, s) in enumerate(items, 1):
                flip = bool((chunk_no + n) % 2)
                a, b = (s, h) if flip else (h, s)
                def plan_text(row):
                    return "\n".join(
                        f"{i}. {by_id.get(x[0], {}).get('name_vi') or by_id.get(x[0], {}).get('name') or x[0]} "
                        f"({x[0]}) {x[1]}–{x[2]}" for i, x in enumerate(row["solution"], 1))
                pass1_lines.extend([f"## P{n}-1", "", f"Request `{rid}`: {_order_text(h, by_id)}", "",
                                    f"### Plan {'A' if not flip else 'B'}", plan_text(a), "",
                                    f"### Plan {'B' if not flip else 'A'}", plan_text(b), ""])
                key.append({"pair": n, "id": rid,
                            "pass1": {"A": mode if flip else "hybrid",
                                      "B": "hybrid" if flip else mode},
                            "pass2": {"A": "hybrid" if flip else mode,
                                      "B": mode if flip else "hybrid"}})
            (folder / f"chunk{chunk_no:02d}.pass1.md").write_text(
                "\n".join(pass1_lines), encoding="utf-8")
            pass2 = folder / f"chunk{chunk_no:02d}.pass2.md"
            with pass2.open("w", encoding="utf-8") as stream:
                for n, (rid, h, s) in enumerate(items, 1):
                    flip = bool((chunk_no + n) % 2)
                    a, b = (h, s) if flip else (s, h)
                    def plan_text(row):
                        return "\n".join(
                            f"{i}. {by_id.get(x[0], {}).get('name_vi') or by_id.get(x[0], {}).get('name') or x[0]} "
                            f"({x[0]}) {x[1]}–{x[2]}" for i, x in enumerate(row["solution"], 1))
                    stream.write(f"## P{n}-2\n\nRequest `{rid}`: {_order_text(h, by_id)}\n\n"
                                 f"### Plan A\n{plan_text(a)}\n\n### Plan B\n{plan_text(b)}\n\n")
            (keys / f"chunk{chunk_no:02d}.json").write_text(
                json.dumps(key, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        counts[label] = {"judgeable": len(pairs), "hard_empty_excluded": excluded,
                         "chunks": (len(pairs) + 7) // 8}
    return counts


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--data", type=Path, default=Path(
        r"C:/Users/ADMIN/Documents/code/davel_distill_data/data/teacher_v4_20261201"))
    ap.add_argument("--out", type=Path, default=Path(
        r"C:/Users/ADMIN/Documents/code/davel_distill_data/eval/order_prefs_exp_20261201"))
    ap.add_argument("--workers", type=int, default=2)
    ap.add_argument("--sample-only", action="store_true")
    args = ap.parse_args()
    if args.workers < 1 or args.workers > 2:
        ap.error("workers must be 1 or 2")
    rows = sample(load_records(args.data))
    args.out.mkdir(parents=True, exist_ok=True)
    (args.out / "sample_ids.json").write_text(
        json.dumps([r["id"] for r in rows], indent=2) + "\n", encoding="utf-8")
    if args.sample_only:
        print(f"Selected {len(rows)} rows: {sum(bool(r.get('solution')) for r in rows)} plan, "
              f"{sum(not r.get('solution') for r in rows)} no-plan")
        return
    all_rows = {}
    ctx = mp.get_context("spawn")
    for mode in MODES:
        path = args.out / f"{mode.replace(':', '_')}.jsonl"
        done = {}
        if path.exists():
            done = load_outputs(path)
        todo = [r for r in rows if r["id"] not in done]
        with ctx.Pool(args.workers, initializer=init_worker,
                      initargs=(str(ROOT), mode)) as pool, path.open("a", encoding="utf-8") as stream:
            for n, result in enumerate(pool.imap_unordered(solve, todo, chunksize=1), 1):
                stream.write(json.dumps(result, ensure_ascii=False) + "\n")
                stream.flush()
                if n % 20 == 0:
                    print(f"[{mode}] {n}/{len(todo)}", flush=True)
        done.update(load_outputs(path))
        all_rows[mode] = done
    from BE.common import load_pois
    by_id = {p["poi_id"]: p for p in load_pois(str(ROOT / "BE/data/snapshots/danang-v2"))}
    hard = all_rows["hard"]
    summaries = {mode: summary(list(all_rows[mode].values()), hard) for mode in MODES}
    for mode in MODES:
        summaries[mode]["by_original_bucket"] = {
            bucket: summary([all_rows[mode][r["id"]] for r in rows
                             if r.get("coverage_bucket") == bucket], hard)
            for bucket in BUCKETS}
    blind = render_blind(args.out, by_id, all_rows)
    report = {"sample_n": len(rows), "sample_plan_n": sum(bool(r.get("solution")) for r in rows),
              "sample_no_plan_n": sum(not r.get("solution") for r in rows),
              "strata": dict(Counter(f"{r.get('coverage_bucket')}|"
                                     f"{'order_reversed_vs_geography' in (r.get('conflict_tags') or [])}"
                                     for r in rows)), "modes": summaries, "blind_sheets": blind}
    (args.out / "summary.json").write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n",
                                            encoding="utf-8")
    names = {"hard": "HARD", "hybrid": "HYBRID", "soft:30": "SOFT@30", "soft:100": "SOFT@100"}
    lines = ["# Order preferences: HARD / HYBRID / SOFT", "",
             f"Mẫu cố định gồm {len(rows)} request: 120 có lịch, 80 ban đầu không có lịch; lấy phân tầng theo bucket và `order_reversed_vs_geography`. Các arm chạy tuần tự, tối đa {args.workers} worker solver song song, mỗi solver một worker; dùng trip/profile/seed/det_time trong record và objective E4. `J` dùng scorer E4, không trừ penalty thứ tự.", "",
             "## Kết quả toàn mẫu", "",
             "| Arm | Có lịch | Có lịch trên 80 no-plan | Tôn trọng thứ tự / lịch | Pair coverage | Vi phạm SOFT trên mẫu HARD khả thi | J E4 | Điểm/lịch | Ride phút | Trưa | Tối | Chay | p50/p90 giây | Status | Giống HARD |",
             "|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|---:|"]
    def ratio(obj):
        return f"{obj['covered']}/{obj['n']}" if obj.get("n") else "KHÔNG XÁC ĐỊNH"
    for mode in MODES:
        m = summaries[mode]
        lines.append(f"| {names[mode]} | {m['plan_rate']:.1%} ({round(m['plan_rate']*m['n'])}/{m['n']}) | "
                     f"{m['plan_rate_original_no_plan']:.1%} | {m['order_respected_plan_rate']:.1%} / "
                     f"{m['order_respected_plan_rate_on_hard_feasible']:.1%} | {m['order_pair_presence_rate']:.1%} | "
                     f"{m['silent_override_rate_on_hard_feasible']:.1%} | {m['e4_j_mean'] if m['e4_j_mean'] is not None else 'KHÔNG XÁC ĐỊNH'} | "
                     f"{m['stops_mean'] if m['stops_mean'] is not None else 'KHÔNG XÁC ĐỊNH'} | "
                     f"{m['ride_min_mean'] if m['ride_min_mean'] is not None else 'KHÔNG XÁC ĐỊNH'} | "
                     f"{ratio(m['lunch'])} | {ratio(m['dinner'])} | {ratio(m['vegetarian'])} | "
                     f"{m['wall_p50_s']}/{m['wall_p90_s']} | `{json.dumps(m['status_mix'], ensure_ascii=False)}` | "
                     f"{m['identical_to_hard']}/{m['n']} |")
    lines.extend(["", "## Theo bucket", "", "| Arm | Bucket | Có lịch | Tôn trọng thứ tự / lịch | Pair coverage | p50/p90 giây |", "|---|---|---:|---:|---:|---:|"])
    for mode in MODES:
        for bucket in BUCKETS:
            m = summaries[mode]["by_original_bucket"][bucket]
            lines.append(f"| {names[mode]} | {bucket} | {m['plan_rate']:.1%} | "
                         f"{m['order_respected_plan_rate']:.1%} / {m['order_respected_plan_rate_on_hard_feasible']:.1%} | "
                         f"{m['order_pair_presence_rate']:.1%} | {m['wall_p50_s']}/{m['wall_p90_s']} |")
    lines.extend(["", "## Blind judge và quyết định", "",
                  f"Sheets chưa được chấm: HYBRID–SOFT@30 {blind['hybrid_vs_soft30']['judgeable']} cặp; HYBRID–SOFT@100 {blind['hybrid_vs_soft100']['judgeable']} cặp. Các trường hợp HARD không có lịch nhưng arm khác có lịch được đếm riêng, không đưa vào judge. Sheets: `{args.out / 'judge'}`.",
                  "Quy tắc định trước: chỉ chọn SOFT@w nếu Sonnet thích hơn HYBRID với sign-test p<0.1 và silent-override rate trên request HARD khả thi <5%; nếu không thì chọn HYBRID. Kết quả judge/sign-test: KHÔNG XÁC ĐỊNH (chưa chấm). Vì vậy quyết định tạm theo quy tắc là HYBRID.", "",
                  f"Raw JSONL và `summary.json`: `{args.out}`.", ""])
    report_path = args.out.parent / "ORDER_PREFS_EXP_20261201.md"
    report_path.write_text("\n".join(lines), encoding="utf-8")
    print(json.dumps({"sample_n": len(rows), "blind_sheets": blind}, ensure_ascii=False))


if __name__ == "__main__":
    main()
