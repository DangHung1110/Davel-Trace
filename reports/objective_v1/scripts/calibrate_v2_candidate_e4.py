#!/usr/bin/env python3
"""Choose one of three E4 penalty settings on the frozen 40-id calibration set."""
from __future__ import annotations
import json
from pathlib import Path
import shutil
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[3]))
from reports.objective_v1.scripts.summarize_v2_candidate import rows


def main(outdir: Path, target: Path) -> dict:
    ids = json.loads((outdir / "e4_calibration_ids_40.json").read_text(encoding="utf-8"))["ids"]
    baseline = rows(outdir / "heldout_v2_candidate_e3.jsonl")
    baseline = {k: v for k, v in baseline.items() if k in ids}
    if len(baseline) != 40:
        raise ValueError(f"E3 calibration baseline expected 40 rows, got {len(baseline)}")
    b_r = sum(float((r.get("features") or {}).get("ride") or 0) for r in baseline.values()) / 40
    b_s = sum(float(r.get("stops") or 0) for r in baseline.values()) / 40
    sweep = []
    for setting in (50, 75, 100):
        cand = rows(outdir / f"e4_calibration_{setting}_run1.jsonl")
        if set(cand) != set(ids):
            raise ValueError(f"setting {setting}: expected the fixed 40 IDs, got {len(cand)}")
        avg = lambda key: sum(float((r.get("features") or {}).get(key) or 0) for r in cand.values()) / 40
        ride = avg("ride")
        stops = sum(float(r.get("stops") or 0) for r in cand.values()) / 40
        violation = (sum(avg(k) for k in ("repeat_cap", "time_window", "meal_missing",
                                          "vegetarian_missing"))
                     + (avg("ride_cap") + avg("long_leg_cap")) / 10.0)
        row = {"setting": setting, "n": 40, "repeat_cap_per_day": avg("repeat_cap"),
               "time_window_per_day": avg("time_window"), "ride_cap_min_per_day": avg("ride_cap"),
               "long_leg_excess_min_per_day": avg("long_leg_cap"),
               "meal_missing_per_day": avg("meal_missing"),
               "vegetarian_missing_per_day": avg("vegetarian_missing"),
               "ride_min_day": ride, "stops_day": stops,
               "ride_drift_pct": (ride / b_r - 1) * 100 if b_r else 0,
               "stops_drift_pct": (stops / b_s - 1) * 100 if b_s else 0,
               "within_10pct_guard": abs(ride / b_r - 1) <= .1 if b_r else True,
               "violation_score": violation, "status": dict(__import__('collections').Counter(
                   str(r.get("solver_status") or "status-unavailable") for r in cand.values()))}
        sweep.append(row)
    allowed = [r for r in sweep if r["within_10pct_guard"] and abs(r["stops_drift_pct"]) <= 10]
    chosen = min(allowed or sweep, key=lambda r: (r["violation_score"], r["setting"]))
    config = outdir / f"e4_calibration_{chosen['setting']}.json"
    shutil.copyfile(config, target)
    result = {"baseline": {"n": 40, "ride_min_day": b_r, "stops_day": b_s},
              "sweep": sweep, "chosen": chosen["setting"],
              "guard_met": chosen in allowed,
              "config": str(target), "ids_file": str(outdir / "e4_calibration_ids_40.json")}
    (outdir / "e4_calibration_sweep.json").write_text(json.dumps(result, indent=2), encoding="utf-8")
    print(json.dumps(result, indent=2))
    return result


if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit("usage: calibrate_v2_candidate_e4.py <outdir> <target_weights.json>")
    main(Path(sys.argv[1]), Path(sys.argv[2]))
