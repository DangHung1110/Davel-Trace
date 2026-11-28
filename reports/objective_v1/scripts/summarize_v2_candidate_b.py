"""Summarize the v1/v2_candidate_b runs and render unjudged blind sheets."""
import json
import statistics
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[3]))
from reports.objective_v1.scripts.summarize_v2_candidate import rows, differing_pairs


SUITES = {
    "heldout": ("heldout_v1.jsonl", "heldout_v2_candidate_b.jsonl"),
    "gold": ("gold_v1.jsonl", "gold_v2_candidate_b.jsonl"),
    "savings": ("savings_v1.jsonl", "savings_v2_candidate_b.jsonl"),
    "experience": ("experience_v1.jsonl", "experience_v2_candidate_b.jsonl"),
}


def mean(values):
    return statistics.mean(values) if values else 0.0


def metrics(results):
    values = list(results.values())
    features = [r.get("features") or {} for r in values]
    dinner_days = [r for r in values if r.get("evening_day")]
    duplicates = sum(mean([float(f.get(k) or 0) for f in features])
                     for k in ("same_site", "umbrella", "market", "dish"))
    pace1 = [r for r in values if str(r.get("pace")) == "1"]
    gates = [r["gate"]["passed"] for r in values if r.get("gate")]
    elapsed = [float(r.get("elapsed") or 0) for r in values]
    return {
        "n": len(values), "idle": mean([float(f.get("wait") or 0) for f in features]),
        "gaps_over_60": mean([float(r.get("gaps_over_60") or 0) for r in values]),
        "ride": mean([float(f.get("ride") or 0) for f in features]),
        "stops": mean([float(r.get("stops") or 0) for r in values]),
        "pace1_break": mean([float(r.get("midday_break_min") or 0) for r in pace1]),
        "pace1_n": len(pace1), "museums": mean([float(r.get("museums") or 0) for r in values]),
        "cafes": mean([float(r.get("cafes") or 0) for r in values]),
        "dinner": (sum(bool(r.get("dinner_covered")) for r in dinner_days) / len(dinner_days)
                   if dinner_days else None),
        "dinner_n": len(dinner_days), "duplicates": duplicates,
        "gate": sum(gates) / len(gates) if gates else None,
        "elapsed_median": statistics.median(elapsed) if elapsed else 0,
    }


def main(outdir, report, render_sheets=True):
    from BE.ml.objective.render_pairs import render
    summary, judge_pairs = {}, []
    for suite, (a_name, b_name) in SUITES.items():
        a, b = rows(outdir / a_name), rows(outdir / b_name)
        shared = a.keys() & b.keys()
        summary[suite] = {
            "v1": metrics({k: a[k] for k in shared}),
            "v2_candidate_b": metrics({k: b[k] for k in shared}),
            "paired": len(shared), "differing": sum(a[k].get("solution") != b[k].get("solution")
                                                      for k in shared),
        }
        if suite in ("heldout", "gold"):
            judge_pairs.extend(differing_pairs(a, b, suite))
    (outdir / "ab_summary.json").write_text(json.dumps(summary, indent=2), encoding="utf-8")
    chunks = []
    judge = outdir / "judge"
    if render_sheets:
        (judge / "keys").mkdir(parents=True, exist_ok=True)
        (judge / "audit").mkdir(parents=True, exist_ok=True)
        for start in range(0, len(judge_pairs), 50):
            name = f"chunk{start // 50 + 1:02}"
            sheet = judge / f"{name}.md"
            render(judge_pairs[start:start + 50], sheet, seed=42 + start)
            Path(str(sheet) + ".key.json").replace(judge / "keys" / f"{name}.md.key.json")
            sheet.replace(judge / "audit" / f"{name}.md")
            chunks.append({"name": name, "global_pair_start": start + 1,
                           "pairs": min(50, len(judge_pairs) - start)})
        (judge / "chunks.json").write_text(json.dumps(chunks, indent=2), encoding="utf-8")
        (judge / "README.md").write_text(
            "A is v1, B is v2_candidate_b. Pass 1 and pass 2 are independent blind sheets. "
            "Keys are in keys/. These sheets are unjudged.\n", encoding="utf-8")

    lines = ["# v2_candidate_b: objective A/B evaluation", "",
             "Candidate weights use the b1b2 Sonnet Bradley–Terry ablation (b): "
             "w_wait=0.022800713704229123 and tau=0.03901595303984805; all other "
             "objective coefficients remain at v1. This isolates lower riding and idle "
             "costs after the prior blind A/B (16 v1 wins, 13 candidate wins, 10 tie/inconsistent). "
             "The post-lunch rest allowance remains unchanged; a non-booked lunch or dinner "
             "starting at its window opening waives at most 30 minutes of idle. Longer gaps "
             "still cost w_wait per minute.", "",
             "| Suite | Variant | n | Idle min/day | Gaps >60/day | Ride min/day | Stops/day | Pace-1 break min | Museums/day | Cafés/day | Dinner coverage | Duplicates/day | Gate pass | Median solve s |",
             "|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|"]
    for suite, data in summary.items():
        for variant in ("v1", "v2_candidate_b"):
            m = data[variant]
            dinner = "n/a" if m["dinner"] is None else f"{m['dinner']:.1%} ({m['dinner_n']})"
            gate = "n/a" if m["gate"] is None else f"{m['gate']:.1%}"
            lines.append(f"| {suite} | {variant} | {m['n']} | {m['idle']:.1f} | {m['gaps_over_60']:.2f} | {m['ride']:.1f} | "
                         f"{m['stops']:.2f} | {m['pace1_break']:.1f} ({m['pace1_n']}) | "
                         f"{m['museums']:.2f} | {m['cafes']:.2f} | {dinner} | "
                         f"{m['duplicates']:.2f} | {gate} | {m['elapsed_median']:.2f} |")
    lines += ["", "Pace-1 break is the mean displayed rest-block duration for pace-1 requests. "
              "Elapsed time is retrieval/ranking/planning worker wall time, not solver-only CPU time."]
    batch = outdir.parent / "batch3_ab_20261128" / "pairs.jsonl.manifest.json"
    if batch.is_file():
        meta = json.loads(batch.read_text(encoding="utf-8"))
        lines += ["", f"Batch3 kept {meta.get('pairs')} of 80 requests; pairs per frozen split: "
                  f"{meta.get('pairs_per_split')}."]
    lines += ["", f"Blind held-out + gold pairs: {len(judge_pairs)}."]
    if render_sheets:
        lines.append(f"Judge folder: `{judge}`. Judging TODO; sheets were not submitted.")
    else:
        lines.append("No judge sheets rendered by this summary run.")
    lines.append("")
    report.parent.mkdir(parents=True, exist_ok=True)
    report.write_text("\n".join(lines), encoding="utf-8")
    print(json.dumps({"summary": summary, "judge_pairs": len(judge_pairs),
                      "chunks": chunks, "report": str(report)}, indent=2))


if __name__ == "__main__":
    main(Path(sys.argv[1]), Path(sys.argv[2]), "--no-judge" not in sys.argv[3:])
