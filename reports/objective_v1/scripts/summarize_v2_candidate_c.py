"""Summarize candidate C A/B runs and render unjudged blind sheets."""
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[3]))
from reports.objective_v1.scripts.summarize_v2_candidate import differing_pairs, rows
from reports.objective_v1.scripts.summarize_v2_candidate_b import metrics


SUITES = ("heldout", "gold", "savings", "experience")


def main(outdir, report_path, confidence_path, ablation_path, comparison_path):
    from BE.ml.objective.render_pairs import render

    outdir, report_path = Path(outdir), Path(report_path)
    confidence = json.loads(Path(confidence_path).read_text(encoding="utf-8"))
    ablation = json.loads(Path(ablation_path).read_text(encoding="utf-8"))
    comparison = json.loads(Path(comparison_path).read_text(encoding="utf-8"))
    summary, judge_pairs = {}, []
    for suite in SUITES:
        v1 = rows(outdir / f"{suite}_v1.jsonl")
        candidate = rows(outdir / f"{suite}_v2_candidate_c.jsonl")
        shared = v1.keys() & candidate.keys()
        summary[suite] = {
            "v1": metrics({key: v1[key] for key in shared}),
            "v2_candidate_c": metrics({key: candidate[key] for key in shared}),
            "paired": len(shared),
            "differing": sum(v1[key].get("solution") != candidate[key].get("solution")
                             for key in shared),
        }
        if suite in ("heldout", "gold"):
            judge_pairs.extend(differing_pairs(v1, candidate, suite))

    judge = outdir / "judge"
    chunks = []
    if judge_pairs:
        for folder in (judge / "keys", judge / "audit", judge / "pass1", judge / "pass2"):
            folder.mkdir(parents=True, exist_ok=True)
        for start in range(0, len(judge_pairs), 50):
            name = f"chunk{start // 50 + 1:02}"
            sheet = judge / f"{name}.md"
            render(judge_pairs[start:start + 50], sheet, seed=42 + start)
            Path(str(sheet) + ".key.json").replace(judge / "keys" / f"{name}.md.key.json")
            sheet.replace(judge / "audit" / f"{name}.md")
            for attempt in (1, 2):
                (judge / f"{name}.pass{attempt}.md").replace(
                    judge / f"pass{attempt}" / f"{name}.md")
            chunks.append({"name": name, "global_pair_start": start + 1,
                           "pairs": min(50, len(judge_pairs) - start)})
        (judge / "chunks.json").write_text(json.dumps(chunks, indent=2), encoding="utf-8")
        (judge / "README.md").write_text(
            "A is v1 and B is v2_candidate_c. Pass 1 and pass 2 are independent blind sheets. "
            "Keys are in keys/; these sheets are unjudged.\n", encoding="utf-8")

    (outdir / "ab_summary.json").write_text(json.dumps(summary, indent=2), encoding="utf-8")
    lines = [
        "# v2_candidate_c: Bradley–Terry and A/B evaluation", "",
        "## Training evidence", "",
        "Sonnet labels from batch1_20261127_pool, batch2_20261129_pool and "
        "batch3_ab_20261128; 351 consistent pairs and frozen train/validation/test split "
        "208/74/69. Wait was recomputed in memory with the current objective before fitting. "
        "Selected lambda=0.3. Request bootstrap: 500 train-request draws, seed 42, for "
        "coefficient intervals; 2,000 test-request draws, seed 42, for accuracy intervals.", "",
        "| Metric | v1 | Candidate C | Difference / 95% request-bootstrap CI |", "|---|---:|---:|---:|",
        f"| Frozen test accuracy | {comparison['v1']['accuracy']:.1%} | "
        f"{comparison['candidate_c']['accuracy']:.1%} | "
        f"+{comparison['candidate_c']['accuracy']-comparison['v1']['accuracy']:.1%} "
        f"[{comparison['candidate_c_minus_v1_ci']['low']:.1%}, "
        f"{comparison['candidate_c_minus_v1_ci']['high']:.1%}] |",
        f"| Frozen test log-loss | {comparison['v1']['log_loss']:.3f} | "
        f"{comparison['candidate_c']['log_loss']:.3f} | lower is better |", "",
        "| Coefficient | v1 | BT estimate | 95% train-request CI | Decision |",
        "|---|---:|---:|---:|---|",
    ]
    for name, result in confidence["coefficient_ci"].items():
        state = "learned" if result["trusted"] else "kept at v1"
        lines.append(f"| {name} | {result['v1']:.6g} | {result['estimate']:.6g} | "
                     f"[{result['low']:.6g}, {result['high']:.6g}] | {state} |")
    lines += ["", "Only `w_state`, `tau` and `w_wait` have intervals excluding their v1 values; "
              "all other coefficients in `v2_candidate_c.json` remain at v1. Default objective "
              "remains v1.", "",
              "| Comparator | Accuracy | Log-loss | Candidate C minus comparator, 95% CI |",
              "|---|---:|---:|---:|"]
    for label, key, ci_key in (
        ("Ablation (b), b1+b2 test weights on this test split", "ablation_b1b2_on_same_test",
         "candidate_c_minus_ablation_b1b2_ci"),
        ("Ablation (b), b1+b2+b3 weights", "ablation_b1b2b3",
         "candidate_c_minus_ablation_b1b2b3_ci"),
    ):
        ci = comparison[ci_key]
        lines.append(f"| {label} | {comparison[key]['accuracy']:.1%} | "
                     f"{comparison[key]['log_loss']:.3f} | "
                     f"[{ci['low']:.1%}, {ci['high']:.1%}] |")
    diag = ablation["variants"]["c_plus_w_wait_and_diagnostics"]["diagnostic_coefficients"]
    lines += ["", "## Start/end slack diagnostic", "",
              "BT ablation with additive schedule diagnostics, trained on the same three batches "
              "and frozen splits. Diagnostic terms were excluded from candidate weights.", "",
              "| Feature | Estimate | 95% train-request CI |", "|---|---:|---:|"]
    for name in ("start_slack", "end_slack"):
        value = diag[name]
        lines.append(f"| {name} (minutes) | {value['estimate_from_full_train']:.5f} | "
                     f"[{value['low']:.5f}, {value['high']:.5f}] |")
    lines += ["", "The negative start-slack interval indicates a preference for earlier starts; "
              "the end-slack interval crosses zero and is inconclusive.", "",
              "## Candidate C A/B", "",
              "| Suite | Variant | n | Idle min/day | Gaps >60/day | Ride min/day | "
              "Stops/day | Dinner coverage | Gate pass | Median solve s |",
              "|---|---|---:|---:|---:|---:|---:|---:|---:|---:|"]
    for suite, values in summary.items():
        for variant in ("v1", "v2_candidate_c"):
            m = values[variant]
            dinner = "n/a" if m["dinner"] is None else f"{m['dinner']:.1%} ({m['dinner_n']})"
            gate = "n/a" if m["gate"] is None else f"{m['gate']:.1%}"
            lines.append(f"| {suite} | {variant} | {m['n']} | {m['idle']:.1f} | "
                         f"{m['gaps_over_60']:.2f} | {m['ride']:.1f} | {m['stops']:.2f} | "
                         f"{dinner} | {gate} | {m['elapsed_median']:.2f} |")
    lines += ["", "## Blind judge context", "",
              "The capped candidate B judge (38 pairs) returned candidate B 12 wins, v1 8, "
              "8 ties and 10 inconsistent pairs. Remaining v1 wins were mostly candidate "
              "late starts (gv2-000003, gv2-000139, gv2-000027; starts around 10–11 and "
              "push the beach to about 19:00) and dropped dinner (gv2-000075). This is prior "
              "candidate B evidence, not a judgment of candidate C.", "",
              f"Candidate C differing held-out + gold pairs: {len(judge_pairs)}. "
              f"Judge folder: `{judge}`. Sheets are unjudged.", ""]
    report_path.parent.mkdir(parents=True, exist_ok=True)
    report_path.write_text("\n".join(lines), encoding="utf-8")
    print(json.dumps({"summary": summary, "judge_pairs": len(judge_pairs),
                      "chunks": chunks, "report": str(report_path)}, indent=2))


if __name__ == "__main__":
    if len(sys.argv) != 6:
        raise SystemExit("usage: summarize_v2_candidate_c.py OUTDIR REPORT CONFIDENCE ABLATION COMPARISON")
    main(*sys.argv[1:])
