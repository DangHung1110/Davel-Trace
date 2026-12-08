#!/usr/bin/env python3
"""Summarize E3 A/B runs, calibrate its hinge, and render E3-vs-E2 sheets."""
from __future__ import annotations

from collections import Counter
import json
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[3]))

from BE.ml.objective.render_pairs import render
from reports.objective_v1.scripts.summarize_v2_candidate import differing_pairs, rows
from reports.objective_v1.scripts.summarize_v2_candidate_e import end_slack, metrics

SUITES = ("heldout", "gold", "savings", "experience")
VARIANTS = ("v1", "e2", "e3")
REPEAT_CATEGORIES = ("cafe", "museum", "market", "viewpoint")
MEAL_WINDOWS = (("lunch", 11 * 60, 13 * 60), ("dinner", 17 * 60 + 30, 20 * 60 + 30))


def minute(value: str) -> int:
    hour, mins = str(value).split(":", 1)
    return int(hour) * 60 + int(mins)


def short_day_meals(row: dict) -> tuple[int, int]:
    trip = row.get("trip") or {}
    if not trip.get("meals"):
        return 0, 0
    start, end = minute(trip.get("start_time", "07:00")), minute(trip.get("end_time", "20:00"))
    stops = (row.get("judge_plan") or {}).get("stops") or []
    eligible = covered = 0
    for name, lo, hi in MEAL_WINDOWS:
        overlap = min(end, hi) - max(start, lo)
        if overlap < 60 or (start <= lo and end >= hi):
            continue
        eligible += 1
        for stop in stops:
            if stop.get("category") != "restaurant":
                continue
            stop_start = minute(stop.get("start", "00:00"))
            if lo <= stop_start < hi:
                covered += 1
                break
    return eligible, covered


def repeat_days(rows_by_id: dict[str, dict]) -> int:
    total = 0
    for row in rows_by_id.values():
        counts = Counter(s.get("category") for s in
                         ((row.get("judge_plan") or {}).get("stops") or []))
        total += any(counts[name] > 1 for name in REPEAT_CATEGORIES)
    return total


def normalize_status(rows_by_id: dict[str, dict]) -> int:
    missing = 0
    for row in rows_by_id.values():
        if not row.get("solver_status"):
            # Keep raw eval JSONL immutable; only classify missing metadata here.
            row["solver_status"] = "status-unavailable"
            missing += 1
    return missing


def suite_metrics(rows_by_id: dict[str, dict]) -> dict:
    unavailable = normalize_status(rows_by_id)
    out = metrics(rows_by_id)
    eligible = covered = 0
    for row in rows_by_id.values():
        n, k = short_day_meals(row)
        eligible += n
        covered += k
    out["short_day_meals"] = {
        "eligible": eligible, "covered": covered,
        "coverage": covered / eligible if eligible else None,
    }
    out["repeat_days_any"] = repeat_days(rows_by_id)
    out["status_unavailable"] = unavailable
    return out


def load_sweep(outdir: Path, ids: set[str]) -> dict:
    data = {"E2": outdir / "heldout_v2_candidate_e2.jsonl",
            "0.0025": outdir / "e3_calibration_0p0025.jsonl",
            "0.005": outdir / "e3_calibration_0p005.jsonl",
            "0.01": outdir / "e3_calibration_0p01.jsonl"}
    result = {}
    for label, path in data.items():
        selected = {rid: row for rid, row in rows(path).items() if rid in ids}
        if len(selected) != 40:
            raise ValueError(f"Calibration {label}: expected 40 rows, got {len(selected)}")
        metric = metrics(selected)
        result[label] = {
            "n": 40,
            "early_gt120": sum(end_slack(row) > 120 for row in selected.values()),
            "repeat_days_any": repeat_days(selected),
            "repeats": metric["repeats"],
            "ride_mean": metric["ride"],
            "end_slack_mean": metric["end_slack"],
            "infeasible": metric["infeasible"], "timeout": metric["timeout"],
        }
    base_ride = result["E2"]["ride_mean"]
    for value in ("0.0025", "0.005", "0.01"):
        result[value]["ride_vs_e2_pct"] = (result[value]["ride_mean"] / base_ride - 1) * 100
    return result


def write_report(report: Path, summary: dict, sweep: dict, ids: list[str], pair_count: int,
                 judge_dir: Path) -> None:
    lines = [
        "# v2_candidate_e3: short-day meals and early-end hinge", "",
        "E3 is based on frozen v2_candidate_e2. It adds a soft 100 U missing-meal penalty "
        "when a requested lunch/dinner window overlaps the trip by at least 60 minutes and "
        "there is a 60-minute meal block available. E2's full-window behavior remains; v1 "
        "has neither new key. The end term is a hinge: `w_end_hinge=0.005` U/min after "
        "120 minutes of end slack (180 minutes for pace 1); `w_end=0`. Visit durations are "
        "fixed to the POI's allowed visit duration.", "",
        "## Metric table", "",
        "Dinner/lunch denominators count only requests that have the corresponding full "
        "window. Short-day meal coverage counts requested partial meal windows with at least "
        "60 minutes of overlap, excluding fully covered windows.", "",
        "| Suite | Variant | n | Lunch | Dinner | Short-day meals | End slack min/day | >2h early | Stops/day | Ride | Idle | Start slack | Repeat days C/M/Mk/V | Duplicates/day | Gate | Solve median/p95 s | Infeasible/timeout; empty |",
        "|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|---:|---:|---:|---:|",
    ]
    for suite in SUITES:
        for variant in VARIANTS:
            m = summary[suite][variant]
            lunch = "n/a" if m["lunch"] is None else f"{m['lunch']:.1%} ({m['lunch_n']})"
            dinner = "n/a" if m["dinner"] is None else f"{m['dinner']:.1%} ({m['dinner_n']})"
            short = m["short_day_meals"]
            short_text = ("n/a" if not short["eligible"] else
                          f"{short['coverage']:.1%} ({short['covered']}/{short['eligible']})")
            repeats = "/".join(str(m["repeats"][name]) for name in REPEAT_CATEGORIES)
            median = "n/a" if m["solve_median"] is None else f"{m['solve_median']:.2f}"
            p95 = "n/a" if m["solve_p95"] is None else f"{m['solve_p95']:.2f}"
            gate = "n/a" if m["gate"] is None else f"{m['gate']:.1%}"
            timeout = "not logged" if m["timeout"] is None else str(m["timeout"])
            infeasible = "not logged" if m["infeasible"] is None else str(m["infeasible"])
            lines.append(
                f"| {suite} | {variant} | {m['n']} | {lunch} | {dinner} | {short_text} | "
                f"{m['end_slack']:.1f} | {m['early']} | {m['stops']:.2f} | {m['ride']:.1f} | "
                f"{m['idle']:.1f} | {m['start_slack']:.1f} | {repeats} | "
                f"{m['duplicates']:.2f} | {gate} | {median}/{p95} | "
                f"{infeasible}/{timeout}; {m['empty']} empty"
            )
    lines += ["", "Raw E3 q21 has a null `solver_status`; summaries classify that row as "
              "`status-unavailable` without rewriting eval outputs. E3 unavailable counts: "
              + ", ".join(f"{suite}={summary[suite]['e3']['status_unavailable']}"
                           for suite in SUITES) + ".", "",
              "## Hinge calibration", "",
              "Fixed sample: all 11 E2 held-out rows with >120 min end slack, plus 29 IDs "
              "sampled from the remaining held-out set using seed 20261129. Selection guard: "
              "repeat days no higher than E2 and mean ride increase <=10%.", "",
              "| w_end_hinge | >2h early | Repeat days | Ride min/day | Ride vs E2 | End slack min/day | Infeasible/timeout |",
              "|---:|---:|---:|---:|---:|---:|---:|"]
    for value in ("E2", "0.0025", "0.005", "0.01"):
        m = sweep[value]
        delta = "—" if value == "E2" else f"{m['ride_vs_e2_pct']:+.1f}%"
        lines.append(f"| {value} | {m['early_gt120']} | {m['repeat_days_any']} | "
                     f"{m['ride_mean']:.2f} | {delta} | {m['end_slack_mean']:.2f} | "
                     f"{m['infeasible']}/{m['timeout']} |")
    lines += ["", "Chosen `0.005`: it reduced early endings from 11 to 5 with repeat days "
              "unchanged (5) and ride +5.1%. `0.0025` reduced early endings only to 7; "
              "`0.01` reduced them to 2 but increased ride by 20.7%, outside the guard.", "",
              "Calibration IDs (early 11 first, then seeded sample):", "",
              "`" + "`, `".join(ids) + "`", "",
              "## E3 vs E2 blind sheets", "",
              f"Unjudged held-out + gold pairs that differ: `{pair_count}` in `{judge_dir}`. "
              "A/base is E2; B/perturbed is E3. Chunks contain at most 25 pairs; no labels "
              "were generated."]
    report.parent.mkdir(parents=True, exist_ok=True)
    report.write_text("\n".join(lines) + "\n", encoding="utf-8")


def main(outdir: Path, report: Path) -> None:
    files = {
        "v1": lambda s: f"{s}_v1.jsonl",
        "e2": lambda s: f"{s}_v2_candidate_e2.jsonl",
        "e3": lambda s: f"{s}_v2_candidate_e3.jsonl",
    }
    all_rows, summary = {}, {}
    for suite in SUITES:
        loaded = {variant: rows(outdir / filename(suite))
                  for variant, filename in files.items()}
        shared = set.intersection(*(set(value) for value in loaded.values()))
        expected = {"heldout": 259, "gold": 30, "savings": 30, "experience": 30}[suite]
        if len(shared) != expected:
            raise ValueError(f"{suite}: expected {expected} paired rows, got {len(shared)}")
        all_rows[suite] = {variant: {rid: value[rid] for rid in shared}
                           for variant, value in loaded.items()}
        summary[suite] = {variant: suite_metrics(value)
                          for variant, value in all_rows[suite].items()}
    ids = json.loads((outdir / "e3_calibration_ids_40.json").read_text(encoding="utf-8"))
    if len(ids) != 40 or len(set(ids)) != 40:
        raise ValueError("Calibration list must contain 40 unique request IDs")
    sweep = load_sweep(outdir, set(ids))
    if not (sweep["0.005"]["early_gt120"] < sweep["E2"]["early_gt120"]
            and sweep["0.005"]["repeat_days_any"] <= sweep["E2"]["repeat_days_any"]
            and sweep["0.005"]["ride_vs_e2_pct"] <= 10):
        raise ValueError("Chosen hinge does not satisfy the calibration guard")

    judge_dir = outdir / "judge_v2_candidate_e3_vs_e2"
    if judge_dir.exists():
        raise FileExistsError(f"Refusing to overwrite judge folder: {judge_dir}")
    pairs = []
    for suite in ("heldout", "gold"):
        pairs.extend(differing_pairs(all_rows[suite]["e2"], all_rows[suite]["e3"], suite))
    (judge_dir / "keys").mkdir(parents=True)
    chunks = []
    for start in range(0, len(pairs), 25):
        name = f"chunk{start // 25 + 1:02}"
        sheet = judge_dir / f"{name}.md"
        size = min(25, len(pairs) - start)
        render(pairs[start:start + 25], sheet, seed=342 + start)
        Path(str(sheet) + ".key.json").replace(
            judge_dir / "keys" / f"{name}.md.key.json")
        chunks.append({"name": name, "global_pair_start": start + 1, "pairs": size})
    (judge_dir / "chunks.json").write_text(json.dumps(chunks, indent=2), encoding="utf-8")
    (judge_dir / "README.md").write_text(
        "A is v2_candidate_e2 (`base`); B is v2_candidate_e3. Pass 1 and pass 2 are "
        "independent. These sheets are unjudged.\n", encoding="utf-8")
    summary_path = outdir / "ab_summary_e3.json"
    summary_path.write_text(json.dumps(summary, indent=2), encoding="utf-8")
    write_report(report, summary, sweep, ids, len(pairs), judge_dir)
    print(json.dumps({"summary": summary, "sweep": sweep, "judge_pairs": len(pairs),
                      "judge_folder": str(judge_dir), "report": str(report)}, indent=2))


if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit("usage: summarize_v2_candidate_e3.py AB_FINAL_DIR REPORT_PATH")
    main(Path(sys.argv[1]), Path(sys.argv[2]))
