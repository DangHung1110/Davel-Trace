#!/usr/bin/env python3
"""Summarize frozen v1/E3 and new E4 evaluations without modifying inputs."""
from __future__ import annotations

from collections import Counter
import json
from pathlib import Path
import statistics
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[3]))
from BE.ml.objective.render_pairs import render
from reports.objective_v1.scripts.summarize_v2_candidate import differing_pairs, metrics, rows

SUITES = ("heldout", "gold", "savings", "experience")
CAPS = {1: 60, 2: 90, 3: 120}


def minute(value):
    h, m = str(value or "00:00").split(":", 1)
    return int(h) * 60 + int(m)


def raw_v1_wins(sheet: Path) -> list[str]:
    votes = {}
    for label_path in sorted((sheet / "labels").glob("*.labels.jsonl")):
        chunk = label_path.name.split(".", 1)[0]
        key_path = sheet / "keys" / f"{chunk}.md.key.json"
        maps = json.loads(key_path.read_text(encoding="utf-8"))
        for line in label_path.read_text(encoding="utf-8").splitlines():
            if not line.strip():
                continue
            vote = json.loads(line)
            name = f"P{vote['pair']}-{vote['pass']}"
            key = maps.get(name)
            if not key:
                continue
            winner = vote.get("winner")
            if winner in ("left", "right"):
                left = key.get("left")
                variant = left if winner == "left" else ("perturbed" if left == "base" else "base")
                votes.setdefault(key["id"], []).append(variant)
    wins = []
    for rid, values in votes.items():
        # Only two agreeing passes count as a consensus; base is v1 in this sheet.
        if len(values) == 2 and values[0] == values[1] == "base":
            wins.append(rid.split(":", 1)[-1])
    return sorted(wins)


def rule_metrics(record: dict, poi_by_id: dict) -> dict:
    trip = record.get("trip") or {}
    profile = trip.get("profile") or {}
    stops = (record.get("judge_plan") or {}).get("stops") or []
    counts = Counter(s.get("category") for s in stops)
    activities = " ".join((trip.get("activities") or []) + (profile.get("activities") or [])).casefold()
    repeats = sum(max(0, counts[c] - (2 if any(x in activities for x in
                    {"cafe": ("cafe", "coffee", "cà phê", "cafe"),
                     "museum": ("museum", "bảo tàng", "history", "lịch sử"),
                     "market": ("market", "chợ", "shopping"),
                     "viewpoint": ("view", "ngắm cảnh", "viewpoint")}[c]) else 1))
                   for c in ("cafe", "museum", "market", "viewpoint"))
    for market in stops:
        if market.get("category") != "market":
            continue
        mname = str(market.get("name") or "").casefold()
        for food in stops:
            pname = str(food.get("name") or "").casefold()
            if food.get("category") == "restaurant" and len(mname.split()) >= 2 and mname in pname:
                repeats += 1
    starts = [minute(s.get("start")) for s in stops]
    windows = 0
    for stop, start in zip(stops, starts):
        end = minute(stop.get("end"))
        category = stop.get("category")
        name = str(stop.get("name") or "").casefold()
        must = stop.get("poi_id") in (trip.get("must_visit") or [])
        if category == "beach" and not must and not any(x in activities for x in ("beach", "swim", "tắm biển", "biển")) and (start < 360 or end > 1110):
            windows += 1
        if category in ("bar", "nightlife") and not must and not any(x in activities for x in ("nightlife", "bar", "pub", "club")) and start < 960:
            windows += 1
        if not must and any(x in name for x in ("hải vân", "bà nà", "sơn trà peak", "núi sơn trà")) and end > 1080:
            windows += 1
        poi = poi_by_id.get(stop.get("poi_id"), {})
        if (not must and int(profile.get("fitness") or 2) <= 2 and int(poi.get("intensity") or 1) >= 3
                and start > 900):
            windows += 1
    ride = float((record.get("features") or {}).get("ride") or
                 (record.get("judge_plan") or {}).get("totals", {}).get("travel_min") or 0)
    pace = int(profile.get("pace") or profile.get("tempo") or 2)
    ride_over = int(ride > CAPS.get(pace, 90))
    long_legs = sum(int(s.get("ride_min_from_prev") or 0) > 40 for s in stops)
    veg_requested = any(x in " ".join(trip.get("food_prefs") or profile.get("food_prefs") or []).casefold()
                        for x in ("chay", "vegan", "vegetarian"))
    meals = [s for s in stops if s.get("category") == "restaurant"
             and (11 * 60 <= minute(s.get("start")) < 14 * 60
                  or 17 * 60 + 30 <= minute(s.get("start")) < 20 * 60 + 30)]
    veg_coverage = None
    if veg_requested:
        tagged = [poi_by_id.get(s.get("poi_id")) for s in meals]
        catalog_has_veg_tag = any("mon_chay" in json.dumps(p.get("tags", {}), ensure_ascii=False)
                                  for p in poi_by_id.values())
        if not catalog_has_veg_tag:
            veg_coverage = None
        elif any(p is not None and "mon_chay" in json.dumps(p.get("tags", {}), ensure_ascii=False)
               for p in tagged):
            veg_coverage = 1
        elif tagged and all(p is not None and p.get("tags") is not None for p in tagged):
            veg_coverage = 0
    features = record.get("features") or {}
    features = record.get("features") or {}
    if "repeat_cap" in features:
        repeats = int(features.get("repeat_cap") or 0)
    if "time_window" in features:
        windows = int(features.get("time_window") or 0)
    return {"repeat": repeats, "time_window": windows, "ride_over": ride_over,
            "legs_over40": long_legs, "vegetarian_coverage": veg_coverage,
            "meal_missing": features.get("meal_missing"),
            "vegetarian_missing": features.get("vegetarian_missing"),
            "end_slack_hinge": features.get("end_slack_hinge")}


def suite_metrics(data: dict, poi_by_id: dict) -> dict:
    base = metrics(data)
    diagnostics = [rule_metrics(r, poi_by_id) for r in data.values()]
    n = max(1, len(data))
    base.update({"repeat_violations_day": sum(x["repeat"] for x in diagnostics) / n,
                 "time_window_violations_day": sum(x["time_window"] for x in diagnostics) / n,
                 "days_over_ride_cap": sum(x["ride_over"] for x in diagnostics),
                 "legs_over40_day": sum(x["legs_over40"] for x in diagnostics) / n,
                 "vegetarian_meal_coverage": (
                     sum(x["vegetarian_coverage"] for x in diagnostics
                         if x["vegetarian_coverage"] is not None)
                     / sum(x["vegetarian_coverage"] is not None for x in diagnostics)
                     if any(x["vegetarian_coverage"] is not None for x in diagnostics) else None),
                 "solve_p50_s": statistics.median(float(r.get("elapsed") or 0) for r in data.values()) if data else None,
                 "solve_p95_s": sorted(float(r.get("elapsed") or 0) for r in data.values())[int(.95 * (len(data)-1))] if data else None})
    # Do not alter frozen eval JSONL: null/missing statuses are only classified here.
    base["status_unavailable"] = sum(not r.get("solver_status") for r in data.values())
    base["end_slack_mean_min"] = (sum(float((r.get("features") or {}).get("end_slack") or 0)
                                       for r in data.values()) / len(data) if data else 0)
    base["early_end_days"] = sum(float((r.get("features") or {}).get("end_slack_hinge") or 0) > 0
                                 for r in data.values())
    return base


def main(outdir: Path, report: Path, judge: Path, snapshot: Path, labels: Path) -> None:
    snapshot_data = json.loads(snapshot.read_text(encoding="utf-8"))
    pois = snapshot_data.get("pois", snapshot_data) if isinstance(snapshot_data, dict) else snapshot_data
    poi_by_id = {p.get("poi_id"): p for p in pois}
    summary, pairs = {}, []
    for suite in SUITES:
        old, e3, e4 = (rows(outdir / f"{suite}_{v}.jsonl") for v in
                       ("v1", "v2_candidate_e3", "v2_candidate_e4"))
        summary[suite] = {"v1": suite_metrics(old, poi_by_id),
                          "e3": suite_metrics(e3, poi_by_id),
                          "e4": suite_metrics(e4, poi_by_id),
                          "paired_ids": len(old.keys() & e3.keys() & e4.keys())}
        if suite in ("heldout", "gold"):
            pairs.extend(differing_pairs(e3, e4, suite))
    if judge.exists():
        raise FileExistsError(f"Refusing to overwrite blind sheet folder: {judge}")
    judge.mkdir(parents=True)
    for folder in ("keys", "audit", "pass1", "pass2"):
        (judge / folder).mkdir()
    chunks = []
    for offset in range(0, len(pairs), 25):
        name = f"chunk{offset // 25 + 1:02}"
        sheet = judge / f"{name}.md"
        render(pairs[offset:offset + 25], sheet, seed=4200 + offset)
        (Path(str(sheet) + ".key.json")).replace(judge / "keys" / f"{name}.md.key.json")
        sheet.replace(judge / "audit" / f"{name}.md")
        for pass_no in (1, 2):
            (judge / f"{name}.pass{pass_no}.md").replace(judge / f"pass{pass_no}" / f"{name}.md")
        chunks.append({"name": name, "pairs": min(25, len(pairs) - offset), "start": offset + 1})
    (judge / "chunks.json").write_text(json.dumps(chunks, indent=2), encoding="utf-8")
    (judge / "README.md").write_text("Unjudged E3 (base) vs E4 (perturbed) blind sheets; independent pass1/pass2, max 25 pairs/chunk.\n", encoding="utf-8")

    v1_wins = raw_v1_wins(labels)
    per_id = []
    heldout = rows(outdir / "heldout_v2_candidate_e4.jsonl")
    gold = rows(outdir / "gold_v2_candidate_e4.jsonl")
    for rid in v1_wins:
        record = heldout.get(rid) or gold.get(rid)
        diag = rule_metrics(record, poi_by_id) if record else None
        per_id.append({"id": rid, "present": record is not None, "remaining": diag})
    report.parent.mkdir(parents=True, exist_ok=True)
    lines = ["# v2 candidate E4 evaluation", "", "E4 is E3 plus opt-in soft rule penalties; missing keys leave v1/E3 unchanged.", "", "## Rest-overlap finding", "", "The overlap in gv2-000798 and gv2-050018 is in the plan report: the solver's rest bonus is soft, so an itinerary can schedule an activity over the derived lunch/rest span. `_template_report` previously exposed that derived span as an actual `rest_block` even when `rest_ok` was false. The fix preserves `rest_ok=false` and omits the misleading block; it does not claim the solver enforced a rest interval.", "", "## Rule encoding", "", "- Repeat cap: per day at most one café, history/museum, viewpoint, or market; requested group allows two; explicit must visits preserve required counts. Market plus matching named food venue counts as a duplicate.", "- Time windows: beaches 06:00–18:30; nightlife starts after 16:00; named remote destinations end by 18:00; strenuous nature/viewpoint or named hike starts by 15:00 for fitness <=2. Explicit matching activity and must-visit exemptions apply.", "- Riding: pace caps 60/90/120 minutes/day; penalty per minute over; separate per-leg excess over 40 minutes. Edges to/from must-visit are exempt from the objective penalty.", "- Meals: existing meal windows remain; if none is usable on a >=4-hour day, E4 requires one 60-minute restaurant block. Vegetarian preference uses existing `mon_chay` tags; unknown coverage stays unknown.", "- Early end: hinge starts after 120 minutes (pace 1 unchanged); pace 2/3 weight chosen by calibration.", "", "## Metrics", "", "| Suite | Variant | n | Idle min/day | Ride min/day | Stops/day | End slack min/day | Early-end days | Dinner | Duplicates S/U/M/D | Restaurants/day | Gate pass | Repeat/day | Time-window/day | Days ride cap exceeded | Legs >40/day | Vegetarian coverage | Solve p50/p95 s |", "|---|---|---:|---:|---:|---:|---:|---:|---:|---|---:|---:|---:|---:|---:|---:|---|---:|"]
    for suite, variants in summary.items():
        for variant in ("v1", "e3", "e4"):
            m = variants[variant]
            dinner = "n/a" if m["dinner_coverage"] is None else f"{m['dinner_coverage']:.1%} ({m['evening_days']})"
            veg = "KHÔNG XÁC ĐỊNH" if m["vegetarian_meal_coverage"] is None else f"{m['vegetarian_meal_coverage']:.1%}"
            d = m["duplicates"]
            gate = "n/a" if m["gate_pass"] is None else f"{m['gate_pass']:.1%}"
            lines.append(f"| {suite} | {variant} | {m['n']} | {m['idle_min_day']:.1f} | {m['ride_min_day']:.1f} | {m['stops_day']:.2f} | {m['end_slack_mean_min']:.1f} | {m['early_end_days']} | {dinner} | {d['same_site']:.2f}/{d['umbrella']:.2f}/{d['market']:.2f}/{d['dish']:.2f} | {m['restaurants_day']:.2f} | {gate} | {m['repeat_violations_day']:.2f} | {m['time_window_violations_day']:.2f} | {m['days_over_ride_cap']} | {m['legs_over40_day']:.2f} | {veg} | {m['solve_p50_s']:.2f}/{m['solve_p95_s']:.2f} |")
    lines += ["", "Missing/null historical solver statuses are classified as `status-unavailable` in this summary only; source eval JSONL remains unchanged.", ""]
    calibration_path = outdir / "e4_calibration_sweep.json"
    if calibration_path.exists():
        calibration = json.loads(calibration_path.read_text(encoding="utf-8"))
        lines += ["## Calibration sweep", "", "| Setting | Repeat/day | Window/day | Ride-cap excess min/day | Long-leg excess min/day | Meal missing/day | Ride min/day (drift) | Stops/day (drift) | Guard |", "|---:|---:|---:|---:|---:|---:|---:|---:|---|"]
        for s in calibration["sweep"]:
            guard = "pass" if s["within_10pct_guard"] and abs(s["stops_drift_pct"]) <= 10 else "fail"
            lines.append(f"| {s['setting']} | {s['repeat_cap_per_day']:.2f} | {s['time_window_per_day']:.2f} | {s['ride_cap_min_per_day']:.1f} | {s['long_leg_excess_min_per_day']:.1f} | {s['meal_missing_per_day']:.2f} | {s['ride_min_day']:.1f} ({s['ride_drift_pct']:+.1f}%) | {s['stops_day']:.2f} ({s['stops_drift_pct']:+.1f}%) | {guard} |")
        lines += ["", f"Selected setting: **{calibration['chosen']}**; 10% ride/stops guard {'met' if calibration['guard_met'] else 'not met by any setting'}.", ""]
    lines += ["", f"## v1-win regression IDs", "", f"Consensus v1 wins read from immutable labels: {len(v1_wins)}. E4 output present for {sum(x['present'] for x in per_id)}/{len(per_id)}. Per-ID residual rule diagnostics follow; zero means no listed rule remains.", ""]
    lines.extend(f"- {x['id']}: " + ("missing E4 output" if not x['present'] else ", ".join(f"{k}={v}" for k, v in x['remaining'].items())) for x in per_id)
    lines += ["", f"Calibration IDs: `{outdir / 'e4_calibration_ids_40.json'}` (32 sampled v1-win IDs + 8 seeded background IDs).", f"Blind E4-vs-E3 pairs: {len(pairs)}; sheets: `{judge}`; not judged.", "", "Solve p50/p95 is end-to-end eval worker time; older missing solver status is treated as status-unavailable in this summary only.", ""]
    report.write_text("\n".join(lines), encoding="utf-8")
    (outdir / "ab_summary_e4.json").write_text(json.dumps(summary, indent=2), encoding="utf-8")


if __name__ == "__main__":
    if len(sys.argv) != 6:
        raise SystemExit("usage: summarize_v2_candidate_e4.py <outdir> <report> <judge_dir> <snapshot_pois.json> <v1-label-sheet>")
    main(*(Path(arg) for arg in sys.argv[1:]))
