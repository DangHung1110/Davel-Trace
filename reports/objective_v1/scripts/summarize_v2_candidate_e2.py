#!/usr/bin/env python3
"""Summarize E2 against v1/D2/E and render fresh E2-v1 blind sheets."""
from __future__ import annotations

import json
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[3]))

from BE.ml.objective.render_pairs import render
from reports.objective_v1.scripts.summarize_v2_candidate import differing_pairs, rows
from reports.objective_v1.scripts.summarize_v2_candidate_e import metrics


SUITES = ("heldout", "gold", "savings", "experience")


def main(outdir: Path) -> None:
    files = {
        "v1": lambda suite: f"{suite}_v1.jsonl",
        "d2": lambda suite: f"{suite}_v2_candidate_d2.jsonl",
        "e": lambda suite: (f"{suite}_v2_candidate_e_fixed.jsonl"
                            if suite in {"savings", "experience"}
                            else f"{suite}_v2_candidate_e.jsonl"),
        "e2": lambda suite: f"{suite}_v2_candidate_e2.jsonl",
    }
    suite_rows: dict[str, dict[str, dict]] = {}
    summary = {}
    for suite in SUITES:
        loaded = {variant: rows(outdir / filename(suite))
                  for variant, filename in files.items()}
        e2_unavailable = sum(not row.get("solver_status")
                             for row in loaded["e2"].values())
        for row in loaded["e2"].values():
            if not row.get("solver_status"):
                # Preserve the raw eval JSONL; classify missing planner metadata here.
                row["solver_status"] = "status-unavailable"
        shared = set.intersection(*(set(result) for result in loaded.values()))
        expected = {"heldout": 259, "gold": 30, "savings": 30, "experience": 30}[suite]
        if len(shared) != expected:
            raise ValueError(f"{suite}: expected {expected} paired rows, got {len(shared)}")
        suite_rows[suite] = {
            variant: {rid: result[rid] for rid in shared}
            for variant, result in loaded.items()
        }
        for variant, result in suite_rows[suite].items():
            missing_status = [rid for rid, row in result.items() if not row.get("solver_status")]
            if variant == "e2" and missing_status:
                raise ValueError(f"{suite} E2 rows missing solver_status: {missing_status[:5]}")
        summary[suite] = {
            variant: metrics(result) for variant, result in suite_rows[suite].items()
        }
        summary[suite]["e2"]["status_unavailable"] = e2_unavailable

    judge_dir = outdir / "judge_v2_candidate_e2_vs_v1"
    if judge_dir.exists():
        raise FileExistsError(f"Refusing to overwrite existing judge folder: {judge_dir}")
    (judge_dir / "keys").mkdir(parents=True)
    pairs = []
    for suite in ("heldout", "gold"):
        pairs.extend(differing_pairs(suite_rows[suite]["v1"],
                                     suite_rows[suite]["e2"], suite))
    chunks = []
    for start in range(0, len(pairs), 50):
        name = f"chunk{start // 50 + 1:02}"
        sheet = judge_dir / f"{name}.md"
        count = min(50, len(pairs) - start)
        render(pairs[start:start + 50], sheet, seed=242 + start)
        Path(str(sheet) + ".key.json").replace(
            judge_dir / "keys" / f"{name}.md.key.json")
        chunks.append({"name": name, "global_pair_start": start + 1,
                       "pairs": count})
    (judge_dir / "chunks.json").write_text(json.dumps(chunks, indent=2), encoding="utf-8")
    (judge_dir / "README.md").write_text(
        "A is v1 (`base`); B is v2_candidate_e2. Pass 1 and pass 2 are independent. "
        "These sheets are unjudged.\n", encoding="utf-8")
    (outdir / "ab_summary_e2.json").write_text(
        json.dumps(summary, indent=2), encoding="utf-8")
    print(json.dumps({"summary": summary, "judge_folder": str(judge_dir),
                      "differing_pairs": len(pairs)}, indent=2))


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("usage: summarize_v2_candidate_e2.py AB_FINAL_DIR")
    main(Path(sys.argv[1]))
