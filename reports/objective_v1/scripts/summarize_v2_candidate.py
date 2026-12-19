#!/usr/bin/env python3
"""Summarize paired v1/v2-candidate runs and render blind held-out/gold sheets."""
from __future__ import annotations

import json
import math
import statistics
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[3]))


def rows(path: Path) -> dict[str, dict]:
    return {r["id"]: r for r in (json.loads(line) for line in path.read_text(
        encoding="utf-8").splitlines() if line.strip())}


def percentile(values: list[float], p: float) -> float | None:
    if not values:
        return None
    values = sorted(values)
    return values[min(len(values) - 1, math.ceil(p * len(values)) - 1)]


def metrics(results: dict[str, dict]) -> dict:
    values = list(results.values())
    f = [r.get("features") or {} for r in values]
    gates = [r["gate"]["passed"] for r in values if r.get("gate")]
    evenings = [r for r in values if r.get("evening_day")]
    elapsed = [float(r.get("elapsed") or 0) for r in values]
    keys = ("same_site", "umbrella", "market", "dish")
    return {
        "n": len(values),
        "idle_min_day": statistics.mean(float(x.get("wait") or 0) for x in f) if f else 0,
        "ride_min_day": statistics.mean(float(x.get("ride") or 0) for x in f) if f else 0,
        "stops_day": statistics.mean(float(r.get("stops") or 0) for r in values) if values else 0,
        "dinner_coverage": (sum(bool(r.get("dinner_covered")) for r in evenings) / len(evenings)
                            if evenings else None),
        "duplicates": {k: statistics.mean(float(x.get(k) or 0) for x in f) if f else 0
                       for k in keys},
        "restaurants_day": statistics.mean(float(r.get("restaurants") or 0) for r in values)
        if values else 0,
        "gate_pass": sum(gates) / len(gates) if gates else None,
        "elapsed_median_s": statistics.median(elapsed) if elapsed else None,
        "elapsed_p95_s": percentile(elapsed, .95),
        "evening_days": len(evenings),
    }


def diff_score(a: dict, b: dict) -> tuple[int, int]:
    aa, bb = a.get("solution") or [], b.get("solution") or []
    amap = {row[0]: row[1:] for row in aa}
    bmap = {row[0]: row[1:] for row in bb}
    changed_ids = len(set(amap) ^ set(bmap))
    def minutes(value: str) -> int:
        h, m = value.split(":", 1)
        return int(h) * 60 + int(m)
    time_delta = sum(abs(minutes(str(amap[k][0])) - minutes(str(bmap[k][0])))
                     for k in set(amap) & set(bmap) if amap[k][0] and bmap[k][0])
    return changed_ids, time_delta


def differing_pairs(base: dict[str, dict], cand: dict[str, dict], suite: str) -> list[dict]:
    pairs = []
    for rid in sorted(base.keys() & cand.keys()):
        a, b = base[rid], cand[rid]
        if (a.get("solution") or []) == (b.get("solution") or []):
            continue
        plans = []
        for result in (a, b):
            plan = dict(result.get("judge_plan") or {})
            if not plan.get("totals"):
                plan["totals"] = {"stops": result.get("stops"),
                                  "restaurants": result.get("restaurants"),
                                  "ride_min": (result.get("features") or {}).get("ride"),
                                  "idle_min": (result.get("features") or {}).get("wait"),
                                  "gate_passed": (result.get("gate") or {}).get("passed")}
            plans.append(plan)
        pairs.append({"id": f"{suite}:{rid}", "trip": a.get("trip") or {},
                      "A": plans[0], "B": plans[1]})
    return pairs


def main(outdir: Path, report_path: Path) -> None:
    from BE.ml.objective.render_pairs import render

    suites = {"heldout": ("heldout_v1.jsonl", "heldout_v2_candidate.jsonl"),
              "gold": ("gold_v1.jsonl", "gold_v2_candidate.jsonl"),
              "savings": ("savings_v1.jsonl", "savings_v2_candidate.jsonl"),
              "experience": ("experience_v1.jsonl", "experience_v2_candidate.jsonl")}
    summary, judge_pairs, paired = {}, [], {}
    for suite, (aname, bname) in suites.items():
        a, b = rows(outdir / aname), rows(outdir / bname)
        paired[suite] = (a, b)
        summary[suite] = {"v1": metrics(a), "v2_candidate": metrics(b),
                          "paired_ids": len(a.keys() & b.keys()),
                          "differing_plans": sum(a[k].get("solution") != b[k].get("solution")
                                                 for k in a.keys() & b.keys())}
        if suite in ("heldout", "gold"):
            judge_pairs.extend(differing_pairs(a, b, suite))
        changes = sorted(((diff_score(a[k], b[k]), k) for k in a.keys() & b.keys()
                           if a[k].get("solution") != b[k].get("solution")),
                         reverse=True)
        summary[suite]["largest_differences"] = [
            {"id": rid, "changed_stop_count": score[0], "time_delta_minutes": score[1]}
            for score, rid in changes[:3]]

    (outdir / "ab_summary.json").write_text(json.dumps(summary, indent=2), encoding="utf-8")
    judge = outdir / "judge"
    for folder in (judge / "keys", judge / "audit", judge / "pass1", judge / "pass2"):
        folder.mkdir(parents=True, exist_ok=True)
    chunks = []
    for start in range(0, len(judge_pairs), 50):
        name = f"chunk{start // 50 + 1:02}"
        path = judge / f"{name}.md"
        render(judge_pairs[start:start + 50], path, seed=42 + start)
        Path(str(path) + ".key.json").replace(judge / "keys" / f"{name}.md.key.json")
        path.replace(judge / "audit" / f"{name}.md")
        for attempt in (1, 2):
            (judge / f"{name}.pass{attempt}.md").replace(
                judge / f"pass{attempt}" / f"{name}.md")
        chunks.append({"name": name, "global_pair_start": start + 1,
                       "pairs": min(50, len(judge_pairs) - start)})
    (judge / "chunks.json").write_text(json.dumps(chunks, indent=2), encoding="utf-8")
    (judge / "README.md").write_text(
        "A is v1 and B is v2_candidate. Each chunk has independent pass1/pass2 sheets. "
        "Keys are separate under keys/; audit/ contains combined review copies. "
        "These sheets are unjudged.\n", encoding="utf-8")

    lines = ["# v2-candidate A/B evaluation", "",
             "## Bradley–Terry evidence", "",
             "Batch 1 + batch 2 yielded 313 consistent Sonnet pairs; frozen split 188/65/60 "
             "(train/validation/test; 27 test request IDs). Variant (b), with additive wait, "
             "used lambda=1.0 and scored 71.7% test accuracy vs v1 51.7% (+20.0 points, "
             "request-bootstrap 95% CI [+3.5, +36.4]); log loss 0.571 vs 0.684.", "",
             "Learned coefficients: w_wait=0.0228007, tau=0.039016, w_state=0.236149, "
             "repeat_scale=0.350050, pace_scale=0.728364, zeta=0.106393, gamma=0.156520. "
             "Only these seven keys differ from v1; default remains v1.", "",
             "Idle encoding: for each selected inter-stop arc, idle=max(0, next_start - "
             "previous_end - ride - 12 minutes); after lunch, the allowed gap is raised to "
             "rest_minutes when larger. The model minimizes this exact slack only when "
             "w_wait > 0. No first-stop or last-stop idle is charged.", "",
             "Judging result: TODO (blind sheets rendered, not judged).", "",
             "| Suite | n | Variant | Idle min/day | Ride min/day | Stops/day | Dinner | "
             "Duplicates S/U/M/D | Restaurants/day | Gate pass | Elapsed median/p95 s |",
             "|---|---:|---|---:|---:|---:|---:|---|---:|---:|---:|"]
    for suite, data in summary.items():
        for variant in ("v1", "v2_candidate"):
            m = data[variant]
            d = m["duplicates"]
            dinner = "n/a" if m["dinner_coverage"] is None else f"{m['dinner_coverage']:.1%} ({m['evening_days']})"
            gate = "n/a" if m["gate_pass"] is None else f"{m['gate_pass']:.1%}"
            lines.append(f"| {suite} | {m['n']} | {variant} | {m['idle_min_day']:.1f} | "
                         f"{m['ride_min_day']:.1f} | {m['stops_day']:.2f} | {dinner} | "
                         f"{d['same_site']:.2f}/{d['umbrella']:.2f}/{d['market']:.2f}/{d['dish']:.2f} | "
                         f"{m['restaurants_day']:.2f} | {gate} | "
                         f"{m['elapsed_median_s']:.2f}/{m['elapsed_p95_s']:.2f} |")
    lines += ["", "## Three largest plan differences per suite", ""]
    for suite, data in summary.items():
        examples = ", ".join(
            f"{x['id']} (stops {x['changed_stop_count']}, timing delta {x['time_delta_minutes']} min)"
            for x in data["largest_differences"])
        lines.append(f"- **{suite}:** {examples or 'none'}")
    lines += ["", f"Blind judge pairs: {len(judge_pairs)} (heldout + gold requests with differing plans).",
              f"Judge folder: `{judge}`.",
              "Elapsed time is eval worker wall time for retrieval/ranking/planning, not solver-only CPU time.", ""]
    report_path.write_text("\n".join(lines), encoding="utf-8")
    print(json.dumps({"summary": summary, "judge_pairs": len(judge_pairs),
                      "judge_chunks": chunks, "report": str(report_path)}, indent=2))


if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit("usage: summarize_v2_candidate.py <outdir> <report_path>")
    main(Path(sys.argv[1]), Path(sys.argv[2]))
