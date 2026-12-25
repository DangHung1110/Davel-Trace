"""Summarize v1/D2/E runs and render the unjudged E-vs-v1 blind sheets."""
from __future__ import annotations

import json
import math
import statistics
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[3]))
from reports.objective_v1.scripts.summarize_v2_candidate import differing_pairs, rows

SUITES = ("heldout", "gold", "savings", "experience")
VARIANTS = {"v1": "v1", "d2": "v2_candidate_d2", "e": "v2_candidate_e"}
REPEAT_CATEGORIES = ("cafe", "museum", "market", "viewpoint")


def minutes(value):
    hour, minute = str(value).split(":", 1)
    return int(hour) * 60 + int(minute)


def mean(values):
    return statistics.mean(values) if values else 0.0


def percentile(values, p):
    if not values:
        return None
    ordered = sorted(values)
    return ordered[min(len(ordered) - 1, math.ceil(p * len(ordered)) - 1)]


def meal_metrics(row):
    trip = row.get("trip") or {}
    start = minutes(trip.get("start_time", "07:00"))
    end = minutes(trip.get("end_time", "20:00"))
    requested = bool(trip.get("meals"))
    stops = (row.get("judge_plan") or {}).get("stops") or []
    lunch_needed = requested and start <= 660 and end >= 780
    dinner_needed = requested and start <= 1050 and end >= 1230
    lunch = any(s.get("category") == "restaurant" and 660 <= minutes(s["start"]) < 780
                for s in stops)
    lunch |= any(s.get("category") != "restaurant"
                 and minutes(s["start"]) <= 660 and minutes(s["end"]) >= 780
                 and minutes(s["end"]) - minutes(s["start"]) >= 300 for s in stops)
    dinner = any(s.get("category") == "restaurant" and 1050 <= minutes(s["start"]) < 1230
                 for s in stops)
    return lunch_needed, lunch, dinner_needed, dinner


def end_slack(row):
    solution = row.get("solution") or []
    if not solution:
        return 0
    trip = row.get("trip") or {}
    end = minutes(trip.get("end_time", "20:00"))
    last_end = minutes(solution[-1][2]) if solution[-1][2] else minutes(solution[-1][1])
    stops = (row.get("judge_plan") or {}).get("stops") or []
    incoming = sum(float(s.get("ride_min_from_prev") or 0) for s in stops)
    total_ride = float((row.get("features") or {}).get("ride") or incoming)
    return max(0.0, end - last_end - max(0.0, total_ride - incoming))


def metrics(result_rows):
    values = list(result_rows.values())
    lunch_rows, dinner_rows = [], []
    slack, early, stops, ride, idle, start = [], 0, [], [], [], []
    duplicate_keys = ("same_site", "umbrella", "market", "dish")
    duplicates = []
    repeated = {category: 0 for category in REPEAT_CATEGORIES}
    gates, elapsed, statuses = [], [], []
    empty = 0
    for row in values:
        lunch_needed, lunch, dinner_needed, dinner = meal_metrics(row)
        if lunch_needed:
            lunch_rows.append(lunch)
        if dinner_needed:
            dinner_rows.append(dinner)
        slack_value = end_slack(row)
        slack.append(slack_value)
        early += slack_value > 120
        solution = row.get("solution") or []
        empty += not bool(solution)
        stops.append(float(row.get("stops") or len(solution)))
        features = row.get("features") or {}
        ride.append(float(features.get("ride") or 0))
        idle.append(float(features.get("wait") or 0))
        trip = row.get("trip") or {}
        start.append(float(features.get("start_slack") if features.get("start_slack") is not None
                           else max(0, minutes(solution[0][1]) - minutes(trip.get("start_time", "07:00")))
                           if solution else 0))
        duplicates.append(sum(float(features.get(key) or 0) for key in duplicate_keys))
        counts = {category: 0 for category in REPEAT_CATEGORIES}
        for stop in (row.get("judge_plan") or {}).get("stops") or []:
            category = stop.get("category")
            if category in counts:
                counts[category] += 1
        for category, count in counts.items():
            repeated[category] += count > 1
        if row.get("gate") is not None:
            gates.append(bool(row["gate"].get("passed")))
        if row.get("elapsed") is not None:
            elapsed.append(float(row["elapsed"]))
        if row.get("solver_status"):
            statuses.append(str(row["solver_status"]).lower())
    timeout = sum("timeout" in status or "unknown" in status for status in statuses)
    infeasible = sum("infeasible" in status for status in statuses)
    return {
        "n": len(values), "lunch": mean(lunch_rows) if lunch_rows else None,
        "lunch_n": len(lunch_rows), "dinner": mean(dinner_rows) if dinner_rows else None,
        "dinner_n": len(dinner_rows), "end_slack": mean(slack), "early": early,
        "stops": mean(stops), "ride": mean(ride), "idle": mean(idle),
        "start_slack": mean(start), "repeats": repeated,
        "duplicates": mean(duplicates), "gate": mean(gates) if gates else None,
        "solve_median": statistics.median(elapsed) if elapsed else None,
        "solve_p95": percentile(elapsed, .95), "empty": empty,
        "timeout": timeout if statuses else None,
        "infeasible": infeasible if statuses else None,
    }


def blind_d2_losses(folder):
    folder = Path(folder)
    wins = []
    for chunk in json.loads((folder / "chunks.json").read_text(encoding="utf-8")):
        keys = json.loads((folder / "keys" / f"{chunk['name']}.md.key.json").read_text(encoding="utf-8"))
        labels_path = folder / "labels" / f"{chunk['name']}.labels.jsonl"
        labels = [json.loads(line) for line in labels_path.read_text(encoding="utf-8").splitlines()
                  if line.strip()]
        by_pair = {}
        for label in labels:
            local, attempt = int(label["pair"]), int(label["pass"])
            left = keys[f"P{local}-{attempt}"]["left"]
            winner = label["winner"]
            picked = ("tie" if winner == "tie" else left if winner == "left"
                      else ("perturbed" if left == "base" else "base"))
            by_pair.setdefault(local, {})[attempt] = picked
        for local, votes in by_pair.items():
            if set(votes) != {1, 2} or votes[1] != votes[2] or votes[1] == "tie":
                continue
            key = keys[f"P{local}-1"]
            if votes[1] == "base":
                suite, request_id = key["id"].split(":", 1)
                wins.append((suite, request_id))
    return wins


def render_judge(outdir, per_suite):
    from BE.ml.objective.render_pairs import render

    folder = outdir / "judge_v2_candidate_e_vs_v1"
    manifest = folder / "chunks.json"
    if manifest.is_file():
        chunks = json.loads(manifest.read_text(encoding="utf-8"))
        return folder, sum(int(chunk["pairs"]) for chunk in chunks)
    folder.mkdir(parents=True, exist_ok=True)
    (folder / "keys").mkdir(exist_ok=True)
    pairs = []
    for suite in ("heldout", "gold"):
        pairs.extend(differing_pairs(per_suite[suite]["v1"], per_suite[suite]["e"], suite))
    chunks = []
    for start in range(0, len(pairs), 50):
        name = f"chunk{start // 50 + 1:02}"
        sheet = folder / f"{name}.md"
        render(pairs[start:start + 50], sheet, seed=142 + start)
        Path(str(sheet) + ".key.json").replace(folder / "keys" / f"{name}.md.key.json")
        chunks.append({"name": name, "global_pair_start": start + 1,
                       "pairs": min(50, len(pairs) - start)})
    (folder / "chunks.json").write_text(json.dumps(chunks, indent=2), encoding="utf-8")
    (folder / "README.md").write_text(
        "A is v1 (`base`); B is v2_candidate_e. Pass 1 and pass 2 are independent. "
        "These sheets are unjudged.\n", encoding="utf-8")
    return folder, len(pairs)


def main(outdir, report_path, d2_labels):
    outdir, report_path = Path(outdir), Path(report_path)
    per_suite, summary = {}, {}
    for suite in SUITES:
        per_suite[suite] = {}
        for label, suffix in VARIANTS.items():
            per_suite[suite][label] = rows(outdir / f"{suite}_{suffix}.jsonl")
        shared = set.intersection(*(set(per_suite[suite][k]) for k in VARIANTS))
        per_suite[suite] = {k: {rid: values[rid] for rid in shared}
                            for k, values in per_suite[suite].items()}
        summary[suite] = {k: metrics(value) for k, value in per_suite[suite].items()}
        summary[suite]["paired"] = len(shared)
        summary[suite]["differing_e"] = sum(
            per_suite[suite]["v1"][rid].get("solution") != per_suite[suite]["e"][rid].get("solution")
            for rid in shared)
    (outdir / "ab_summary_e.json").write_text(json.dumps(summary, indent=2), encoding="utf-8")
    judge_folder, all_pair_count = render_judge(outdir, per_suite)
    losses = blind_d2_losses(d2_labels)
    if len(losses) != 46:
        raise ValueError(f"Expected 46 consistent v1 wins over D2, found {len(losses)}")
    lookup = {suite: {rid: row for rid, row in per_suite[suite]["e"].items()}
              for suite in ("heldout", "gold")}
    lines = [
        "# v2_candidate_e: meal rule and ending prior", "",
        "E starts from v2_candidate_d2. The new `meal_required` key applies only to a request "
        "with `meals` and a day window that fully covers the main-meal window. A missing meal "
        "costs 100 U; it is a soft penalty so a day with no feasible restaurant remains solvable. "
        "Lunch accepts a restaurant in the lunch interval, an overlapping booked meal, or an "
        "all-day stop that spans lunch. `w_end=0.5*w_start=%.8f` penalizes minutes after the "
        "last stop plus return ride until trip end. Visit duration remains the POI's fixed "
        "allowed duration. Default v1 keeps both additions off." % (
            json.loads(Path("BE/app/services/objective_weights/v2_candidate_e.json").read_text())['w_end']), "",
        "| Suite | Variant | n | Lunch | Dinner | End slack min/day | >2h early | Stops/day | Ride | Idle | Start slack | Repeat days C/M/Mk/V | Duplicates/day | Gate | Solve median/p95 s | Infeasible/timeout; empty |",
        "|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|---:|---:|---:|---:|"]
    for suite in SUITES:
        for variant in ("v1", "d2", "e"):
            m = summary[suite][variant]
            lunch = "n/a" if m["lunch"] is None else f"{m['lunch']:.1%} ({m['lunch_n']})"
            dinner = "n/a" if m["dinner"] is None else f"{m['dinner']:.1%} ({m['dinner_n']})"
            gate = "n/a" if m["gate"] is None else f"{m['gate']:.1%}"
            p95 = "n/a" if m["solve_p95"] is None else f"{m['solve_p95']:.2f}"
            median = "n/a" if m["solve_median"] is None else f"{m['solve_median']:.2f}"
            status = (f"{m['infeasible']}/{m['timeout']}; {m['empty']} empty"
                      if m["timeout"] is not None else
                      f"{m['empty']} empty; timeout not logged")
            repeats = "/".join(str(m["repeats"][name]) for name in REPEAT_CATEGORIES)
            lines.append(f"| {suite} | {variant} | {m['n']} | {lunch} | {dinner} | "
                         f"{m['end_slack']:.1f} | {m['early']} | {m['stops']:.2f} | "
                         f"{m['ride']:.1f} | {m['idle']:.1f} | {m['start_slack']:.1f} | "
                         f"{repeats} | {m['duplicates']:.2f} | {gate} | {median}/{p95} | {status} |")
    lines += ["", "Prior v1/D2 files did not persist solver statuses, so their timeout counts are "
              "not logged. Empty-plan counts are still reported. E records infeasible, timeout "
              "and empty-plan counts directly.", "",
              f"## Previous blind v1 wins against D2 ({len(losses)})", "",
              "Meal column lists any missing covered requested lunch/dinner; early means end_slack > 120 min.", "",
              "| Request | E missing meal | E >2h early | E end slack min |",
              "|---|---|---:|---:|"]
    for suite, rid in losses:
        row = lookup.get(suite, {}).get(rid)
        if row is None:
            lines.append(f"| {suite}:{rid} | E output missing | n/a | n/a |")
            continue
        ln, lc, dn, dc = meal_metrics(row)
        missing = ", ".join(name for name, needed, covered in
                             (("lunch", ln, lc), ("dinner", dn, dc)) if needed and not covered) or "no"
        slack_value = end_slack(row)
        lines.append(f"| {suite}:{rid} | {missing} | {'yes' if slack_value > 120 else 'no'} | {slack_value:.0f} |")
    lines += ["", "## Blind judging", "",
              f"Unjudged held-out + gold sheets: `{judge_folder}` ({all_pair_count} differing pairs). "
              "Submit both pass sheets for a fresh blind Sonnet review; no labels were generated."]
    report_path.parent.mkdir(parents=True, exist_ok=True)
    report_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(json.dumps({"summary": summary, "d2_v1_wins": len(losses),
                      "judge_folder": str(judge_folder), "judge_pairs": all_pair_count,
                      "report": str(report_path)}, indent=2))


if __name__ == "__main__":
    if len(sys.argv) != 4:
        raise SystemExit("usage: summarize_v2_candidate_e.py OUTDIR REPORT D2_LABEL_FOLDER")
    main(*sys.argv[1:])
