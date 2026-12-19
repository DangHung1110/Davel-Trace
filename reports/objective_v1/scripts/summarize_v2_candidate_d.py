"""Summarize final v1/B/D A/B runs and render blind sheets."""
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[3]))
from reports.objective_v1.scripts.summarize_v2_candidate import differing_pairs, rows
from reports.objective_v1.scripts.summarize_v2_candidate_b import metrics as base_metrics

SUITES = ("heldout", "gold", "savings", "experience")
VARIANTS = ("v2_candidate_b", "v2_candidate_d", "v2_candidate_d2")


def minutes(value):
    hour, minute = str(value).split(":", 1)
    return int(hour) * 60 + int(minute)


def metric(results):
    m = base_metrics(results)
    slack = []
    missing_dinner = []
    for rid, row in results.items():
        stops = row.get("solution") or []
        trip = row.get("trip") or {}
        feature = (row.get("features") or {}).get("start_slack")
        if feature is None:
            start = minutes(trip.get("start_time", "07:00"))
            feature = max(0, minutes(stops[0][1]) - start) if stops else 0
        slack.append(float(feature))
        if row.get("evening_day") and not row.get("dinner_covered"):
            missing_dinner.append(rid)
    m["start_slack"] = sum(slack) / len(slack) if slack else 0.0
    m["missing_dinner_ids"] = missing_dinner
    return m


def render_comparison(outdir, variant, per_suite):
    from BE.ml.objective.render_pairs import render

    folder = outdir / f"judge_{variant}_vs_v1"
    folder.mkdir(parents=True, exist_ok=True)
    (folder / "keys").mkdir(exist_ok=True)
    pairs = []
    for suite in ("heldout", "gold"):
        v1, candidate = per_suite[suite]
        pairs.extend(differing_pairs(v1, candidate, suite))
    chunks = []
    for start in range(0, len(pairs), 50):
        name = f"chunk{start // 50 + 1:02}"
        sheet = folder / f"{name}.md"
        render(pairs[start:start + 50], sheet, seed=42 + start)
        Path(str(sheet) + ".key.json").replace(folder / "keys" / f"{name}.md.key.json")
        chunks.append({"name": name, "global_pair_start": start + 1,
                       "pairs": min(50, len(pairs) - start)})
    (folder / "chunks.json").write_text(json.dumps(chunks, indent=2), encoding="utf-8")
    (folder / "README.md").write_text(
        "A is v1 (key value `base`); B is the named candidate. Pass sheets are independent. "
        "These sheets are unjudged.\n", encoding="utf-8")
    return folder, len(pairs)


def main(outdir, report_path, confidence_path, d_weights_path, d2_weights_path=None):
    outdir, report_path = Path(outdir), Path(report_path)
    confidence = json.loads(Path(confidence_path).read_text(encoding="utf-8"))
    d_weights = json.loads(Path(d_weights_path).read_text(encoding="utf-8"))
    d2_weights = json.loads(Path(d2_weights_path).read_text(encoding="utf-8")) if d2_weights_path else None
    variants = VARIANTS if d2_weights else VARIANTS[:-1]
    summary, per_suite = {}, {name: {} for name in variants}
    for suite in SUITES:
        v1 = rows(outdir / f"{suite}_v1.jsonl")
        summary[suite] = {"v1": metric(v1)}
        for variant in variants:
            candidate = rows(outdir / f"{suite}_{variant}.jsonl")
            shared = v1.keys() & candidate.keys()
            v1_common = {key: v1[key] for key in shared}
            candidate_common = {key: candidate[key] for key in shared}
            summary[suite][variant] = metric(candidate_common)
            summary[suite][variant]["paired"] = len(shared)
            summary[suite][variant]["differing"] = sum(
                v1[key].get("solution") != candidate[key].get("solution") for key in shared)
            per_suite[variant][suite] = (v1_common, candidate_common)
    (outdir / "ab_summary.json").write_text(json.dumps(summary, indent=2), encoding="utf-8")

    judge_info = {variant: render_comparison(outdir, variant, suites)
                  for variant, suites in per_suite.items()}
    test = confidence["test"]
    lines = [
        "# v2_candidate_d: final objective A/B", "",
        "## Bradley–Terry training", "",
        "Sonnet labels from batch1_20261127_pool, batch2_20261129_pool and "
        "batch3_ab_20261128; 351 consistent pairs; frozen train/validation/test=208/74/69. "
        "Wait and start_slack were recomputed from shown plans. Only tau, w_wait and w_start "
        "were learnable; all other coefficients were frozen at v1. Lambda=0.3.", "",
        "| Model | Accuracy | Log-loss | Accuracy difference vs v1, 95% request-bootstrap CI |",
        "|---|---:|---:|---:|",
        f"| v1 | {test['v1']['accuracy']:.1%} | {test['v1']['log_loss']:.3f} | — |",
        f"| Candidate D | {test['d']['accuracy']:.1%} | {test['d']['log_loss']:.3f} | "
        f"+{test['d']['accuracy']-test['v1']['accuracy']:.1%} "
        f"[{confidence['test']['ci_d_minus_v1']['low']:.1%}, "
        f"{confidence['test']['ci_d_minus_v1']['high']:.1%}] |", "",
        "| Learned coefficient | Estimate | Train-request bootstrap 95% CI |", "|---|---:|---:|"]
    for name in ("tau", "w_wait", "w_start"):
        c = confidence["coefficients"][name]
        lines.append(f"| {name} | {c['estimate']:.7f} | [{c['low']:.7f}, {c['high']:.7f}] |")
    lines += ["", "Candidate B comparison uses the capped `v2_candidate_b.json` weights on the same frozen test pairs:", "",
              f"- Candidate B: {test['capped_b']['accuracy']:.1%} accuracy, "
              f"{test['capped_b']['log_loss']:.3f} log-loss.",
              f"- D minus B accuracy difference 95% request-bootstrap CI: "
              f"[{confidence['test']['ci_d_minus_b']['low']:.1%}, "
              f"{confidence['test']['ci_d_minus_b']['high']:.1%}]."]
    if d2_weights:
        lines += ["", f"Candidate D2 uses capped B tau={d2_weights['tau']:.3f}, "
                  f"w_wait={d2_weights['w_wait']:.4f}, and learned w_start={d2_weights['w_start']:.7f}."]
    lines += ["", "The separate b1+b2+b3 slack diagnostic estimated start_slack at "
              "−0.0207 score units/minute (request-bootstrap 95% CI [−0.0398, −0.0071]); "
              "this is represented as the positive objective cost `w_start`. The end_slack "
              "diagnostic CI crosses zero, so no end-slack coefficient was added."]
    lines += ["", "## A/B suites", "",
              "| Suite | Variant | n | Idle min/day | Gaps >60/day | Start slack min/day | "
              "Ride min/day | Stops/day | Dinner coverage | Gate pass | Median solve s |",
              "|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|"]
    for suite, variants_data in summary.items():
        for variant in ("v1", *variants):
            m = variants_data[variant]
            dinner = "n/a" if m["dinner"] is None else f"{m['dinner']:.1%} ({m['dinner_n']})"
            gate = "n/a" if m["gate"] is None else f"{m['gate']:.1%}"
            lines.append(f"| {suite} | {variant} | {m['n']} | {m['idle']:.1f} | "
                         f"{m['gaps_over_60']:.2f} | {m['start_slack']:.1f} | {m['ride']:.1f} | "
                         f"{m['stops']:.2f} | {dinner} | {gate} | {m['elapsed_median']:.2f} |")
    lines += ["", "## Dinner drop finding", "",
              "`gv2-000075` is a 14:00–22:00 trip, so the dinner window is inside the trip. "
              "V1 includes a restaurant at 17:33; B/C instead choose sightseeing and attractions "
              "through 19:22 and have no meal feature. The restaurant reward is a soft bonus, "
              "not a hard dinner requirement; the changed trade-off values other stops more. "
              "This is not a dinner-window/end-time mismatch or a meal-cap bug, so no dinner rule "
              "was changed. Other held-out evening requests without dinner are: v1 `gv2-000497`, "
              "`gv2-000831`; B `gv2-000075`, `gv2-000831`; D `gv2-000075`, `gv2-000139`, "
              "`gv2-000497`, `gv2-000831`; D2 `gv2-000075`, `gv2-000831`. In the savings/experience "
              "suites, D additionally misses dinner on `gv2-000054` and experience `gv2-000055`; "
              "D2 additionally misses `gv2-000027` in savings. The pattern is a soft meal reward "
              "losing to sightseeing/other stops, not a schedule feasibility bug.", "",
              "## Remaining v1 wins from prior blind review", "",
              "Prior Sonnet comparisons identify late starts as a repeated issue: gv2-000003, "
              "gv2-000139 and gv2-000027 start around 09:17–11:00 and push the beach to about "
              "19:00; gv2-000041 ends after 90 minutes. Dinner is dropped for gv2-000075. "
              "These prior labels do not judge D/D2.", "", "## Blind judging", ""]
    for variant, (folder, count) in judge_info.items():
        lines.append(f"- `{folder}`: {count} differing held-out/gold pairs; TODO, unjudged.")
    report_path.parent.mkdir(parents=True, exist_ok=True)
    report_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(json.dumps({"summary": summary, "judge": {
        variant: {"folder": str(folder), "pairs": count}
        for variant, (folder, count) in judge_info.items()}, "report": str(report_path)}, indent=2))


if __name__ == "__main__":
    if len(sys.argv) not in (5, 6):
        raise SystemExit("usage: summarize_v2_candidate_d.py OUTDIR REPORT CONFIDENCE D_WEIGHTS [D2_WEIGHTS]")
    main(*sys.argv[1:])
