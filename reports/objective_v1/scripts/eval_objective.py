#!/usr/bin/env python3
"""Objective v1 vs legacy on the held-out requests (same cap of 40 for both).

python eval_objective.py <repo> <data_dir> <test_ids.json> <out.jsonl> <legacy|v1> [workers] [limit]
"""
from __future__ import annotations

import glob
import json
import multiprocessing as mp
import os
import sys
import time

_G: dict = {}


def split_config(config: str) -> tuple[str, str]:
    """Return objective mode/path and profile, including Windows file paths."""
    if os.path.isfile(config):
        return config, ""
    mode, sep, profile = config.partition(":")
    if sep:
        # A Windows drive colon is part of the path; a trailing colon after an
        # existing file is the profile selector (``C:/.../weights.json:savings``).
        path, suffix = config.rsplit(":", 1)
        if os.path.isfile(path):
            return path, suffix
    return mode, profile if sep else ""


def init(repo: str, config: str, model_dir: str):
    os.environ["DAVEL_SOLVER_CANDIDATES"] = "40"
    os.environ.pop("DAVEL_LEARNED_FILTER", None)
    os.chdir(repo)
    mode, prof = split_config(config)
    os.environ["DAVEL_OBJECTIVE"] = mode
    _G["profile_name"] = prof or "balanced"
    sys.path.insert(0, repo)
    import warnings
    warnings.filterwarnings("ignore")
    from BE.eval import baselines as B
    from BE.common import load_matrix_cells
    from BE.app.services import gate, profiles, rank, retrieval, soft_rules
    snap = os.path.join("BE", "data", "snapshots", "danang-v2")
    pois = B.load_pois(snap)
    _G.update(profile_name=_G.get("profile_name"), pois=pois, by_id={p["poi_id"]: p for p in pois}, cells=load_matrix_cells(snap),
              gate=gate, profiles=profiles, rank=rank, retrieval=retrieval,
              soft_rules=soft_rules, config=config)


def solve(rec: dict) -> dict:
    t0 = time.time()
    trip = {**rec["trip"], "profile": rec["profile"], "meals": True}
    # an old request may name a record merged into another one ("gộp vào"): the
    # kept one, as the API does (routers/itinerary)
    from BE.common import merged_into
    by_id = _G["by_id"]
    trip["must_visit"] = [merged_into(by_id.get(m)) or m for m in trip.get("must_visit") or []]
    found = _G["retrieval"].retrieve(trip, _G["pois"])
    cids = [c["poi_id"] for c in found["candidates"]]
    ranked = _G["rank"].rank([_G["by_id"][i] for i in cids], {"budget": trip["budget"]},
                             {"trip": trip, "hour": trip.get("start_time", "07:00")})
    plan = _G["profiles"].build_plan(_G.get("profile_name") or "balanced", trip, ranked,
                                     _G["by_id"], _G["cells"], workers=1, timeout_s=60,
                                     deterministic_time=rec.get("det_time") or 5.0, diagnose=False)
    acts = [[a["poi_id"], a.get("start"), a.get("end")] for a in plan.get("activities") or []]
    rep = None
    if acts:
        itin = {"activities": [{"poi_id": p, "start": s, "end": e} for p, s, e in acts]}
        g = _G["gate"].report(itin, trip, _G["by_id"], _G["cells"])
        rep = {"passed": g["passed"], "failed": g["failed"], "soft_failed": g.get("soft_failed")}
    features = ((plan.get("_features") or {}).get("shown") or {}).get("features") or {}
    from BE.app.services import objective
    from BE.app.services.soft_rules import LUNCH_REQUIRED
    from BE.common import to_min
    start_min = to_min(trip.get("start_time", "07:00"))
    end_min = to_min(trip.get("end_time", "20:00"))
    lunch_needed = (bool(trip.get("meals")) and start_min <= LUNCH_REQUIRED[0]
                    and end_min >= LUNCH_REQUIRED[1])
    lunch_covered = (not lunch_needed or any(
        _G["soft_rules"].poi_category(by_id.get(row[0])) == "restaurant"
        and LUNCH_REQUIRED[0] <= to_min(row[1]) < LUNCH_REQUIRED[1]
        for row in acts) or any(
            _G["soft_rules"].poi_category(by_id.get(row[0])) != "restaurant"
            and to_min(row[1]) <= LUNCH_REQUIRED[0]
            and to_min(row[2]) >= LUNCH_REQUIRED[1]
            and to_min(row[2]) - to_min(row[1]) >= 300 for row in acts))
    ctx = plan.get("_context") or {}
    gaps_over_60 = 0
    if ctx.get("trip") and ctx.get("pois") is not None and ctx.get("travel") is not None:
        shown = objective.shown_acts(plan.get("activities") or [])
        from BE.app.services.optimizer import poi_to_stub
        trip_ctx = ctx["trip"]
        stubs = {p["poi_id"]: poi_to_stub(p, trip_ctx) for p in ctx["pois"]}
        spec = objective.build_spec(trip_ctx)
        start_min = to_min(trip_ctx.get("start_time", "07:00"))
        end_min = to_min(trip_ctx.get("end_time", "20:00"))
        windows = objective.meal_windows(spec, start_min, end_min)
        gaps_over_60 = sum(
            objective.idle_minutes([a, b], stubs, ctx["travel"],
                                   ((plan.get("template") or {}).get("rest_block") or {}).get("minutes"), windows) > 60
            for a, b in zip(shown, shown[1:]))
    dinner_needed = _G["soft_rules"].covers_dinner(trip)
    dinner_covered = dinner_needed and any(
        _G["soft_rules"].poi_category(by_id.get(row[0])) == "restaurant"
        and _G["soft_rules"].DINNER_REQUIRED[0] <= _G["profiles"].to_min(row[1])
        < _G["soft_rules"].DINNER_REQUIRED[1]
        for row in acts)
    segments = {s["to_id"]: s["minutes"] for s in plan.get("segments") or []}
    judge_stops = []
    for activity in plan.get("activities") or []:
        pid = activity["poi_id"]
        poi = by_id.get(pid) or {}
        judge_stops.append({
            "poi_id": pid, "start": activity.get("start"), "end": activity.get("end"),
            "name": poi.get("name_vi") or poi.get("name") or poi.get("name_en") or pid,
            "category": _G["soft_rules"].poi_category(poi),
            "zone": poi.get("zone") or poi.get("zone_id") or "",
            "ride_min_from_prev": segments.get(pid, 0),
            "fee": poi.get("fee_per_person") or poi.get("fee") or 0,
        })
    judge_plan = {"stops": judge_stops, "rest": (plan.get("template") or {}).get("rest_block"),
                  "totals": {key: plan.get(key) for key in
                             ("total_cost", "total_km", "total_min", "travel_min", "preference")}}
    return {"id": rec["id"], "config": _G["config"], "trip": trip, "teacher": rec["solution"],
            "teacher_elapsed": rec["elapsed_s"], "solution": acts, "gate": rep,
            "features": features, "stops": len(acts),
            "restaurants": sum(1 for row in acts
                               if _G["soft_rules"].poi_category(by_id.get(row[0])) == "restaurant"),
            "museums": sum(1 for row in acts
                           if _G["soft_rules"].poi_category(by_id.get(row[0])) == "museum"),
            "cafes": sum(1 for row in acts
                         if _G["soft_rules"].poi_category(by_id.get(row[0])) == "cafe"),
            "pace": ((trip.get("profile") or {}).get("pace") or
                     (trip.get("profile") or {}).get("tempo")),
            "midday_break_min": int(((plan.get("template") or {}).get("rest_block") or {}).get("minutes") or 0),
            "gaps_over_60": gaps_over_60,
            "lunch_needed": lunch_needed, "lunch_covered": bool(lunch_covered),
            "evening_day": dinner_needed, "dinner_covered": bool(dinner_covered),
            "solver_status": ((plan.get("_features") or {}).get("status")),
            "infeasible_by": plan.get("infeasible_by"),
            "judge_plan": judge_plan,
            "pool": len((plan.get("_context") or {}).get("pois") or []),
            "elapsed": round(time.time() - t0, 2)}


def main():
    repo, data_dir, test_ids, out, config = sys.argv[1:6]
    workers = int(sys.argv[6]) if len(sys.argv) > 6 else 2
    limit = int(sys.argv[7]) if len(sys.argv) > 7 else 10 ** 9
    model_dir = os.path.dirname(os.path.abspath(test_ids))
    if str(test_ids).lower().endswith('.jsonl'):
        wanted = {json.loads(line)['id'] for line in open(test_ids, encoding='utf-8')
                  if line.strip()}
    else:
        wanted = set(json.load(open(test_ids, encoding='utf-8')))
    recs = {}
    record_file = os.path.isfile(data_dir)
    sources = ([data_dir] if record_file else
               glob.glob(os.path.join(data_dir, "**", "teacher_*.jsonl"), recursive=True))
    for f in sources:
        for line in open(f, encoding="utf-8"):
            try:
                r = json.loads(line)
            except json.JSONDecodeError:
                continue
            if (r.get("id") in wanted and "error" not in r
                    and (r.get("solution") or record_file) and r.get("trip")):
                r.setdefault('profile', (r.get('trip') or {}).get('profile') or {})
                r.setdefault('elapsed_s', 0.0)
                recs[r["id"]] = r
    todo = sorted(recs.values(), key=lambda r: r["id"])[:limit]
    print(f"[eval] {config}: {len(todo)} held-out requests", flush=True)
    ctx = mp.get_context("spawn")
    with ctx.Pool(workers, initializer=init, initargs=(repo, config, model_dir)) as p, \
            open(out, "w", encoding="utf-8") as fh:
        for i, res in enumerate(p.imap_unordered(solve, todo, chunksize=1), 1):
            fh.write(json.dumps(res, ensure_ascii=False) + "\n")
            fh.flush()
            if i % 25 == 0:
                print(f"[eval] {config} {i}/{len(todo)}", flush=True)


if __name__ == "__main__":
    main()
