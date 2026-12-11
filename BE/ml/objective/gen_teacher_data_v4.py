#!/usr/bin/env python3
"""Sinh dữ liệu teacher v4 với profile, conflict và multi-day coverage.

Mỗi dòng JSONL là một request (một hoặc nhiều ngày), sinh từ gold và dữ liệu POI
danang-v2, đi qua retrieval -> rank -> multiday.build_trip/profiles.build_plan,
và lưu:
  - trip: yêu cầu đã sinh (kèm profile onboarding)
  - ranked: toàn bộ ứng viên sau retrieval, theo thứ tự rank, kèm điểm rank.py
  - pool: tập ứng viên solver thật sự thấy (cap E4=40; nhóm ưu tiên có thể giữ thêm)
  - solution: lời giải [poi_id, giờ bắt đầu, giờ kết thúc] theo thứ tự đi
  - days: lời giải riêng theo từng ngày
  - solver_calls: mỗi lần gọi CP-SAT trong thang nới (số điểm, status, giây)
Nhãn cho bộ lọc: poi_id có nằm trong solution không. Nhãn cho pointer: thứ tự
trong solution. Không có dữ liệu Google nào bị dùng làm nhãn.

Id của bài là tất định (g<version>-<idx>), cùng idx thì cùng bài trên mọi máy,
nên có thể chia dải idx cho nhiều máy rồi gộp. Chạy lại sẽ bỏ qua bài đã có.

Ví dụ:
  python gen_teacher_data_v4.py --repo C:\\...\\Davel-Trace --out data --start 300000 --count 500 --workers 2
  python gen_teacher_data_v4.py --report --out data
"""
from __future__ import annotations

import argparse
import hashlib
import glob
import json
import multiprocessing as mp
import os
import random
import socket
import subprocess
import sys
import time
import traceback
from collections import Counter

GEN_VERSION = "v4"
DEFAULT_OBJECTIVE = os.path.join("BE", "app", "services", "objective_weights",
                                 "v2_candidate_e4.json")
DEFAULT_SNAPSHOT = os.path.join("BE", "data", "snapshots", "danang-v2")
GOLD_SUITE = os.path.join("BE", "eval", "gold", "t051_scoped_suite.json")

# (giờ đi, giờ về, trọng số). 3 khung đầu là đúng 3 khung của bộ gold.
WINDOWS = [("07:00", "12:00", 3), ("07:00", "18:00", 3), ("13:00", "18:00", 3),
           ("08:00", "21:00", 2), ("06:00", "11:00", 1), ("14:00", "22:00", 2),
           ("16:00", "22:00", 1), ("09:00", "17:00", 2)]
BUDGETS = [(500_000, 1), (1_000_000, 3), (2_000_000, 2), (3_000_000, 3), (5_000_000, 2)]
PARTIES = ["couple", "family", "friends", "solo", "elderly", "kids"]
TRAVELERS = [(1, 2), (2, 3), (3, 1), (4, 2), (5, 1), (6, 1)]
# 4 từ đầu có trong gold; các từ sau được kiểm bằng `unmatched_activities` của retrieval.
ACTIVITY_VOCAB = ["tắm biển", "hải sản", "leo núi", "bảo tàng", "chùa", "cà phê",
                  "chợ", "phố cổ", "ngắm hoàng hôn", "ẩm thực", "mua sắm", "spa",
                  "quán bar", "công viên"]
FOOD_PREFS = [[], [], [], ["hải sản"], ["mì quảng"], ["chay"]]
MUST_PRIZE_MIN = 0.6      # điểm bắt buộc lấy trong các điểm tham quan nổi bật

_G: dict = {}             # trạng thái của từng process worker


def worker_rss_mb() -> float | None:
    """Best-effort current RSS on Windows without a new dependency."""
    if os.name != "nt":
        return None
    try:
        import ctypes
        from ctypes import wintypes

        class PROCESS_MEMORY_COUNTERS(ctypes.Structure):
            _fields_ = [("cb", wintypes.DWORD), ("PageFaultCount", wintypes.DWORD),
                        ("PeakWorkingSetSize", ctypes.c_size_t),
                        ("WorkingSetSize", ctypes.c_size_t),
                        ("QuotaPeakPagedPoolUsage", ctypes.c_size_t),
                        ("QuotaPagedPoolUsage", ctypes.c_size_t),
                        ("QuotaPeakNonPagedPoolUsage", ctypes.c_size_t),
                        ("QuotaNonPagedPoolUsage", ctypes.c_size_t),
                        ("PagefileUsage", ctypes.c_size_t),
                        ("PeakPagefileUsage", ctypes.c_size_t)]
        counters = PROCESS_MEMORY_COUNTERS()
        counters.cb = ctypes.sizeof(counters)
        current_process = ctypes.windll.kernel32.GetCurrentProcess
        current_process.restype = wintypes.HANDLE
        get_memory = ctypes.windll.psapi.GetProcessMemoryInfo
        get_memory.argtypes = [wintypes.HANDLE, ctypes.POINTER(PROCESS_MEMORY_COUNTERS),
                               wintypes.DWORD]
        get_memory.restype = wintypes.BOOL
        ok = get_memory(current_process(), ctypes.byref(counters), counters.cb)
        if ok:
            return round(counters.WorkingSetSize / (1024 * 1024), 1)
    except Exception:
        pass
    return None


def wpick(rng: random.Random, items):
    total = sum(w for *_, w in items)
    r = rng.uniform(0, total)
    for item in items:
        r -= item[-1]
        if r <= 0:
            return item[:-1] if len(item) > 2 else item[0]
    return items[-1][:-1] if len(items[-1]) > 2 else items[-1][0]


def make_id(idx: int) -> str:
    return f"g{GEN_VERSION}-{idx:06d}"


def init_worker(repo: str, snapshot: str, det: float, wall: float, profile: str,
                objective_version: str, objective_sha256: str, repo_rev: str,
                solver_candidate_cap: int):
    os.chdir(repo)
    sys.path.insert(0, repo)
    os.environ["DAVEL_ORDER_MODE"] = "hybrid"
    os.environ.pop("DAVEL_POINTER", None)
    os.environ.pop("DAVEL_LEARNED_FILTER", None)
    import warnings
    warnings.filterwarnings("ignore")
    from BE.common import load_json, load_matrix_cells, load_pois
    from BE.app.services import profiles, rank, retrieval, templates
    pois = load_pois(snapshot)
    by_id = {p["poi_id"]: p for p in pois}
    cells = load_matrix_cells(snapshot)
    gold = load_json(GOLD_SUITE)
    must_pool: dict[str, list[str]] = {}
    for p in pois:
        pr = (p.get("popularity") or {}).get("prize_prior")
        if p.get("status") == "active" and p.get("role") == "attraction" and pr is not None \
                and pr >= MUST_PRIZE_MIN:
            must_pool.setdefault(p.get("zone") or "?", []).append(p["poi_id"])
    active_ids = [p["poi_id"] for p in pois if p.get("status") == "active" and p.get("role") != "base"]

    calls: list = []
    orig = profiles.optimize

    def wrapped(stubs, *a, **k):
        t = time.time()
        out = orig(stubs, *a, **k)
        calls.append({"n": len(stubs), "status": out.get("status"),
                      "s": round(time.time() - t, 2)})
        return out

    profiles.optimize = wrapped
    try:
        import subprocess
        rev = subprocess.run(["git", "describe", "--always", "--dirty"], cwd=repo,
                             capture_output=True, text=True, timeout=10).stdout.strip()
    except Exception:
        rev = None
    rev = rev or repo_rev or None
    from BE.app.services.plan_pipeline import PIPELINE_VERSION, source_fingerprint
    from BE.app.services import scorer
    transition_backend = scorer.describe()["backend"]
    planner = {"pipeline_sha256": source_fingerprint(repo), "transition_backend": transition_backend, "rev": rev, "objective_version": objective_version,
               "objective_sha256": objective_sha256, "repo_rev": repo_rev,
               "pipeline_version": PIPELINE_VERSION, "pool_wall_cap_s": 0.0, "weather_policy": "fixed_prior_30c_zero_rain",
               "order_mode": "hybrid", "det_time": det, "wall_time_s": wall,
               "solver_candidate_cap": solver_candidate_cap, "profile_policy": profile}
    _G.update(planner=planner)
    _G.update(pois=pois, by_id=by_id, cells=cells, gold=gold, must_pool=must_pool,
              active_ids=active_ids, calls=calls, det=det, wall=wall, profile=profile,
              rank=rank, retrieval=retrieval, templates=templates,
              profiles=profiles, snapshot=snapshot)


def sample_trip(rng: random.Random, idx: int | None = None) -> dict:
    bucket = (idx % 100) if idx is not None else rng.randrange(100)
    conflicts: list[str] = []
    gold = _G["gold"]
    if bucket < 35:                              # 35% biến thể gold
        base = rng.choice(gold)
        trip = json.loads(json.dumps(base["trip"]))
        prof = json.loads(json.dumps(base.get("profile") or {}))
        origin = f"gold:{base['query_id']}"
        if rng.random() < 0.5:
            trip["start_time"], trip["end_time"] = wpick(rng, WINDOWS)
        if rng.random() < 0.5:
            trip["budget"] = wpick(rng, BUDGETS)
        if rng.random() < 0.5:
            trip["travelers"] = wpick(rng, TRAVELERS)
        acts = list(trip.get("activities") or [])
        if rng.random() < 0.5:
            acts = rng.sample(ACTIVITY_VOCAB, rng.randint(0, 3))
        trip["activities"] = acts
        if rng.random() < 0.5:                   # đổi điểm bắt buộc
            trip.pop("must_visit", None)
            trip.pop("order_prefs", None)
    else:                                        # conflict, multi-day, or random
        start, end = wpick(rng, WINDOWS)
        trip = {"budget": wpick(rng, BUDGETS), "travelers": wpick(rng, TRAVELERS),
                "start_time": start, "end_time": end,
                "activities": rng.sample(ACTIVITY_VOCAB, rng.randint(0, 3))}
        prof = {"party_type": rng.choice(PARTIES), "pace": rng.randint(1, 3),
                "fitness": rng.randint(1, 3), "spending_level": rng.randint(1, 3),
                "outdoor_bias": rng.choice([-0.5, 0.0, 0.0, 0.5]),
                "food_prefs": list(rng.choice(FOOD_PREFS)),
                "allergy": [], "activities": [],
                "accessibility": [], "must_avoid": []}
        origin = "random"
        if rng.random() < 0.6:
            trip["avoid"] = [rng.choice(_G["active_ids"])]
    if bucket >= 35 and bucket < 60:
        origin = "conflict"
        # Seven reproducible conflict buckets; keep the intentional conflict
        # in the request so labels describe what the planner actually faced.
        conflict = (bucket - 35) % 7
        categories = {}
        for poi in _G["pois"]:
            categories.setdefault((poi.get("cat") or poi.get("type") or "").lower(), []).append(poi)
        active = lambda cat: [p for p in categories.get(cat, []) if p.get("status") == "active"]
        if conflict == 0:  # vegetarian preference vs seafood wish
            prof["food_prefs"] = ["chay"]
            trip["activities"] = ["hải sản"]
            conflicts = ["vegetarian_vs_seafood"]
        elif conflict == 1:  # slow pace vs long day and many wishes
            prof["pace"] = 1
            trip.update(start_time="07:00", end_time="21:00",
                        activities=ACTIVITY_VOCAB[:8])
            conflicts = ["slow_pace_long_day_many_activities"]
        elif conflict == 2:  # insufficient budget for a large party
            trip.update(budget=500_000, travelers=6)
            conflicts = ["low_budget_large_party"]
        elif conflict == 3:  # short horizon with far-apart named places
            candidates = [p for p in _G["pois"] if p.get("status") == "active"
                          and p.get("role") == "attraction"]
            candidates.sort(key=lambda p: (p.get("lat") or 0, p.get("lon") or 0))
            if len(candidates) >= 2:
                pair = [candidates[0], candidates[-1]]
                trip.update(start_time="09:00", end_time="11:00",
                            must_visit=[p["poi_id"] for p in pair])
            conflicts = ["short_window_far_must_visits"]
        elif conflict == 4:  # a must-visit is also explicitly forbidden
            beach = active("beach")
            candidate = beach[0] if beach else next(iter(_G["must_pool"].values()))
            candidate_id = candidate["poi_id"] if isinstance(candidate, dict) else candidate[0]
            trip["must_visit"] = [candidate_id]
            prof["must_avoid"] = ["beach" if beach else "trek"]
            conflicts = ["must_visit_in_must_avoid"]
        elif conflict == 5:  # exclude most POIs that can meet the requested wish
            trip["activities"] = ["leo núi"]
            wished = [p["poi_id"] for p in _G["pois"]
                      if p.get("status") == "active"
                      and _G["retrieval"].poi_fits_wish(p, "leo núi")]
            trip["avoid"] = wished[:-1] if len(wished) > 1 else wished
            conflicts = ["avoid_most_wished_activity"]
        else:  # reverse the geographic order of two locations
            candidates = [p for p in _G["pois"] if p.get("status") == "active"
                          and p.get("role") == "attraction"]
            candidates.sort(key=lambda p: (p.get("lat") or 0, p.get("lon") or 0))
            if len(candidates) >= 2:
                pair = [p["poi_id"] for p in (candidates[0], candidates[-1])]
                trip["must_visit"] = pair
                trip["order_prefs"] = [pair[::-1]]
            conflicts = ["order_reversed_vs_geography"]
    elif 60 <= bucket < 75:
        trip["days"] = 2  # API TripRequest supports at most two days
        origin = "multiday"
    elif bucket >= 75:
        origin = "random"
    # Exercise fields the planner actually reads; allergies are intentionally
    # excluded from this generator's variants.
    if not prof.get("accessibility") and rng.random() < 0.12:
        prof["accessibility"] = [rng.choice(["wheelchair", "stroller", "low_walking", "no_stairs"])]
    if not prof.get("must_avoid") and rng.random() < 0.12:
        prof["must_avoid"] = [rng.choice(["beach", "market", "trek", "nightlife"])]
    if "must_visit" not in trip:
        k = rng.choices([0, 1, 2], weights=[5, 3, 2])[0]
        if k:
            zone = rng.choice(sorted(_G["must_pool"]))
            ids = _G["must_pool"][zone]
            must = rng.sample(ids, min(k, len(ids)))
            trip["must_visit"] = must
            if len(must) == 2 and rng.random() < 0.5:
                trip["order_prefs"] = [must]
    # Gold must-visits can be excluded in the current snapshot, and random
    # attractions can violate a profile's hard template. Neither can reach the
    # solver pool, so retaining them makes a synthetic request impossible.
    template = _G["templates"].select_template(prof) if prof else None
    must = list(trip.get("must_visit") or [])
    eligible = []
    for pid in must:
        poi = _G["by_id"].get(pid) or {}
        if poi.get("status") != "active":
            continue
        if template and not _G["templates"].allows(poi, template):
            wished = any(_G["retrieval"].poi_fits_wish(poi, activity)
                         and _G["templates"].allows_wished(poi, template, prof)
                         for activity in trip.get("activities") or [])
            if not wished:
                continue
        eligible.append(pid)
    preserve_conflict_must = "must_visit_in_must_avoid" in conflicts
    if len(eligible) != len(must) and not preserve_conflict_must:
        trip.pop("order_prefs", None)
    if eligible and not preserve_conflict_must:
        trip["must_visit"] = eligible
    elif not eligible and not preserve_conflict_must:
        trip.pop("must_visit", None)
    if not preserve_conflict_must:
        trip["avoid"] = [a for a in trip.get("avoid", []) if a not in eligible]
    return {"trip": trip, "profile": prof, "origin": origin,
            "conflict_tags": conflicts, "coverage_bucket": ("gold_variant" if bucket < 35 else
                "conflict" if bucket < 60 else "multiday" if bucket < 75 else "random")}


def solve_one(idx: int, base_seed: int) -> dict:
    rid = make_id(idx)
    rng = random.Random(base_seed * 1_000_003 + idx)
    t0 = time.time()
    try:
        s = sample_trip(rng, idx)
        trip = {**s["trip"], "profile": s["profile"], "meals": True}
        calls = _G["calls"]
        calls.clear()
        from BE.app.services import gate, plan_pipeline
        prepared = plan_pipeline.prepare(trip, _G["pois"], _G["cells"], fetch_weather=False)
        found = prepared["retrieval"]
        ranked = prepared["ranked"]
        day_solves = []
        profile_name = ("savings", "balanced", "experience")[idx % 3] if _G["profile"] == "mixed" else _G["profile"]
        def capture_day(**kwargs):
            day_plan = _G["profiles"].build_plan(**kwargs)
            day_solves.append({"prepared_trip": kwargs["trip"],
                "ranked": [[r["poi_id"], round(float(r.get("score") or 0), 4)] for r in kwargs["ranked"]],
                "pool": [p["poi_id"] for p in (day_plan.get("_context") or {}).get("pois") or []],
                "solution": [[a["poi_id"], a.get("start"), a.get("end")] for a in day_plan.get("activities") or []]})
            return day_plan
        plan = plan_pipeline.solve_prepared(prepared, profile_name, builder=capture_day, workers=1,
            timeout_s=_G["wall"], deterministic_time=_G["det"], pool_wall_cap_s=0.0)
        trip = prepared["trip"]
        warnings = prepared["retired_warnings"] + list(plan.get("warnings") or [])
        acts = plan.get("activities") or []
        ctx = plan.get("_context") or {}
        final = next((c["status"] for c in reversed(calls)
                      if c["status"] in ("optimal", "feasible-timeout")), None)
        features = ((plan.get("_features") or {}).get("shown") or {}).get("features") or {}
        objective_j = None
        if acts and ctx.get("spec"):
            from BE.app.services import objective
            objective_j = objective.objective_value(objective.plan_features(plan), ctx["spec"])
        segments = {s["to_id"]: s["minutes"] for s in plan.get("segments") or []}
        from BE.app.services import soft_rules, pool as pool_svc
        itin = {"activities": [dict(a) for a in acts]}
        gate_result = gate.report(itin, plan_pipeline.requested_trip(prepared),
            prepared["allowed_by_id"], prepared["cells"]) if acts else None
        judge_stops = []
        for activity in acts:
            pid = activity["poi_id"]
            poi = _G["by_id"].get(pid) or {}
            judge_stops.append({"poi_id": pid, "start": activity.get("start"),
                                "end": activity.get("end"),
                                "name": poi.get("name_vi") or poi.get("name") or pid,
                                "category": soft_rules.poi_category(poi),
                                "zone": poi.get("zone") or poi.get("zone_id") or "",
                                "ride_min_from_prev": segments.get(pid, 0)})
        rss = worker_rss_mb()
        _G["peak_rss_mb"] = max(_G.get("peak_rss_mb", 0.0), rss or 0.0)
        return {
            "id": rid, "idx": idx, "gen": GEN_VERSION, "seed": base_seed,
            "snapshot": _G["snapshot"], "profile_name": profile_name, "day_solves": day_solves,
            "det_time": _G["det"], "wall_time_s": _G["wall"],
            "origin": s["origin"], "planner": _G["planner"],
            "objective_version": _G["planner"]["objective_version"],
            "objective_sha256": _G["planner"]["objective_sha256"],
            "repo_rev": _G["planner"]["repo_rev"],
            "solver_candidate_cap": _G["planner"]["solver_candidate_cap"],
            "solver_candidates_used": len(ctx.get("pois") or []),
            "trip": s["trip"], "profile": s["profile"],
            "prepared_trip": trip, "warnings": warnings,
            "activity_match": list(plan.get('activity_match') or []),
            "request_complete": pool_svc.request_complete(plan),
            "coverage_bucket": s["coverage_bucket"], "conflict_tags": s["conflict_tags"],
            "days": [{"day": d, "solution": [[a["poi_id"], a.get("start"), a.get("end")]
                       for a in acts if a.get("day", 1) == d]}
                      for d in range(1, int(s["trip"].get("days") or 1) + 1)],
            "unmatched_activities": found.get("unmatched_activities") or [],
            "ranked": [[r["poi_id"], round(float(r.get("score") or 0.0), 4)] for r in ranked],
            "pool": [p["poi_id"] for p in (ctx.get("pois") or [])],
            "solution": [[a["poi_id"], a.get("start"), a.get("end")] for a in acts],
            "total_cost": plan.get("total_cost"),
            "infeasible_by": (plan.get("infeasible_by") or {}).get("rule"),
            "n_warnings": len(warnings),
            "solver_calls": list(calls),
            "final_status": final if acts else None,
            "infeasible_reason": ((plan.get("infeasible_by") or {}).get("label")
                                  or (plan.get("infeasible_by") or {}).get("rule")
                                  or ("KHÔNG XÁC ĐỊNH" if not acts else None)),
            "solver_status": final,
            "objective_j": objective_j,
            "features": features,
            "judge_plan": {"stops": judge_stops, "segments": plan.get("segments") or [],
                           "totals": {key: plan.get(key) for key in
                                      ("total_cost", "total_km", "total_min", "travel_min", "preference")}},
            "gate": ({"passed": gate_result.get("passed"),
                      "failed": gate_result.get("failed"),
                      "soft_failed": gate_result.get("soft_failed")} if gate_result else None),
            "pool_size": len(ctx.get("pois") or []),
            "worker_pid": os.getpid(), "worker_rss_mb": rss,
            "worker_peak_rss_mb": _G["peak_rss_mb"] or None,
            "elapsed_s": round(time.time() - t0, 2),
            "host": socket.gethostname(),
        }
    except Exception as exc:  # một bài lỗi không làm dừng cả đợt
        rss = worker_rss_mb()
        _G["peak_rss_mb"] = max(_G.get("peak_rss_mb", 0.0), rss or 0.0)
        return {"id": rid, "idx": idx, "error": repr(exc),
                "planner": _G["planner"], "seed": base_seed,
                "gen": GEN_VERSION, "objective_version": _G["planner"]["objective_version"],
                "objective_sha256": _G["planner"]["objective_sha256"],
                "repo_rev": _G["planner"]["repo_rev"],
                "det_time": _G["det"], "wall_time_s": _G["wall"],
                "solver_candidate_cap": _G["planner"]["solver_candidate_cap"],
                "worker_pid": os.getpid(), "worker_rss_mb": rss,
                "worker_peak_rss_mb": _G["peak_rss_mb"] or None,
                "trace": traceback.format_exc()[-1500:], "elapsed_s": round(time.time() - t0, 2)}


def _solve_star(args):
    return solve_one(*args)


def load_done(out_dir: str) -> set[str]:
    done = set()
    for path in glob.glob(os.path.join(out_dir, "teacher_*.jsonl")):
        with open(path, encoding="utf-8") as fh:
            for line in fh:
                try:
                    rec = json.loads(line)
                except json.JSONDecodeError:
                    continue          # dòng cuối bị cắt khi process bị dừng giữa chừng
                if "error" not in rec:
                    done.add(rec["id"])
    return done


def report(out_dir: str) -> dict:
    recs, errors, bad = [], 0, 0
    for path in sorted(glob.glob(os.path.join(out_dir, "**", "teacher_*.jsonl"), recursive=True)):
        with open(path, encoding="utf-8") as fh:
            for line in fh:
                try:
                    r = json.loads(line)
                except json.JSONDecodeError:
                    bad += 1
                    continue
                if "error" in r:
                    errors += 1
                else:
                    recs.append(r)
    seen, uniq = set(), []
    for r in recs:
        if r["id"] not in seen:
            seen.add(r["id"])
            uniq.append(r)
    n = len(uniq)
    if not n:
        return {"instances": 0, "errors": errors, "truncated_lines": bad}
    solved = [r for r in uniq if r["solution"]]
    el = sorted(r["elapsed_s"] for r in uniq)
    calls = [len(r["solver_calls"]) for r in uniq]
    um = Counter(a for r in uniq for a in r.get("unmatched_activities") or [])
    pos = Counter(p for r in solved for p, *_ in r["solution"])
    in_pool = [sum(1 for p, *_ in r["solution"] if p in set(r["pool"])) / max(1, len(r["solution"]))
               for r in solved]
    rank_pos = []
    for r in solved:
        order = {p: i for i, (p, _) in enumerate(r["ranked"])}
        rank_pos += [order[p] for p, *_ in r["solution"] if p in order]
    rank_pos.sort()
    q = lambda xs, f: xs[min(len(xs) - 1, int(len(xs) * f))] if xs else None
    return {
        "instances": n, "errors": errors, "truncated_lines": bad,
        "coverage_bucket": dict(Counter(r.get("coverage_bucket", "unknown") for r in uniq)),
        "conflict_tags": dict(Counter(tag for r in uniq for tag in r.get("conflict_tags", []))),
        "no_plan": sum(not r.get("solution") for r in uniq),
        "no_plan_rate": round(sum(not r.get("solution") for r in uniq) / n, 3),
        "solved": len(solved), "solved_rate": round(len(solved) / n, 3),
        "final_status": dict(Counter(r["final_status"] for r in uniq)),
        "infeasible_by": dict(Counter(r["infeasible_by"] for r in uniq if r["infeasible_by"])),
        "origin": dict(Counter(r["origin"].split(":")[0] for r in uniq)),
        "stops_mean": round(sum(len(r["solution"]) for r in solved) / max(1, len(solved)), 2),
        "ranked_mean": round(sum(len(r["ranked"]) for r in uniq) / n, 1),
        "pool_mean": round(sum(len(r["pool"]) for r in uniq) / n, 1),
        "solution_in_pool": round(sum(in_pool) / max(1, len(in_pool)), 4),
        "solution_rank_pos_p50_p90_p99_max": [q(rank_pos, .5), q(rank_pos, .9), q(rank_pos, .99),
                                              rank_pos[-1] if rank_pos else None],
        "elapsed_s_p50_p90_max": [q(el, .5), q(el, .9), el[-1]],
        "solver_calls_mean": round(sum(calls) / n, 2),
        "distinct_pois_in_solutions": len(pos),
        "unmatched_activities": dict(um.most_common(20)),
        "hosts": dict(Counter(r.get("host") for r in uniq)),
        "gen_versions": dict(Counter(r.get("gen") for r in uniq)),
    }


def main(argv=None) -> int:
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8", errors="replace")
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--repo", default=".", help="thư mục gốc repo Davel-Trace")
    ap.add_argument("--snapshot", default=DEFAULT_SNAPSHOT)
    ap.add_argument("--out", required=True, help="thư mục ghi teacher_*.jsonl")
    ap.add_argument("--start", type=int, default=300000)
    ap.add_argument("--count", type=int, default=1000)
    ap.add_argument("--shard", help="deterministic 0-based shard as i/N")
    ap.add_argument("--workers", type=int, default=0, help="0 = số nhân - 1")
    ap.add_argument("--det", type=float, default=5.0, help="ngân sách CP-SAT mỗi lần gọi (deterministic time, như bộ eval)")
    ap.add_argument("--wall", type=float, default=60.0, help="giới hạn giây thật mỗi lần gọi")
    ap.add_argument("--profile", default="mixed", choices=("mixed", "balanced", "savings", "experience"))
    ap.add_argument("--objective", default=DEFAULT_OBJECTIVE,
                    help="frozen objective weights JSON (default: E4)")
    ap.add_argument("--seed", type=int, default=20261123)
    ap.add_argument("--repo-rev", default="", help="source repo revision for packaged runs without .git")
    ap.add_argument("--max-seconds", type=float, default=0, help="dừng sau N giây (0 = chạy hết)")
    ap.add_argument("--report", action="store_true", help="chỉ in thống kê của data đã có")
    ap.add_argument("--tag", default="", help="tên cố định cho file output (ghi nối tiếp); mặc định host-pid-time")
    args = ap.parse_args(argv)

    out_dir = os.path.abspath(args.out)
    os.makedirs(out_dir, exist_ok=True)
    if args.report:
        print(json.dumps(report(out_dir), ensure_ascii=False, indent=2))
        return 0

    repo = os.path.abspath(args.repo)
    sys.path.insert(0, repo)
    objective_path = os.path.abspath(os.path.join(repo, args.objective)
                                     if not os.path.isabs(args.objective) else args.objective)
    with open(objective_path, "rb") as fh:
        objective_bytes = fh.read()
    objective = json.loads(objective_bytes)
    if objective.get("version") != "v2_candidate_e4" or int(objective.get("solver_candidates", 0)) != 40:
        print("[gen] DỪNG: expected frozen v2_candidate_e4 with solver_candidates=40", flush=True)
        return 2
    objective_sha256 = hashlib.sha256(objective_bytes).hexdigest()
    os.environ["DAVEL_OBJECTIVE"] = objective_path
    os.environ["GOOGLE_POLICY"] = "cach_ly"
    os.environ.pop("DAVEL_SOLVER_CANDIDATES", None)
    repo_rev = args.repo_rev or subprocess.run(
        ["git", "describe", "--always", "--dirty"], cwd=repo,
        capture_output=True, text=True, timeout=10).stdout.strip()
    workers = args.workers or min(2, max(1, (os.cpu_count() or 2) - 1))
    if not 1 <= workers <= 2:
        ap.error("--workers must be 1 or 2")
    from BE.app.services.plan_pipeline import PIPELINE_VERSION, source_fingerprint
    source_sha = source_fingerprint(repo)
    from BE.app.services import scorer
    if not scorer._ensure_model(os.path.join(repo, "BE/ml/patm/model.txt")):
        raise RuntimeError("Teacher generation requires the bundled PATM model; refusing rule fallback")
    for existing_path in glob.glob(os.path.join(out_dir, "teacher_*.jsonl")):
        with open(existing_path, encoding="utf-8") as stream:
            for line in stream:
                if not line.strip():
                    continue
                old = json.loads(line)
                provenance = old.get("planner") or {}
                if (provenance.get("pipeline_sha256") != source_sha
                        or provenance.get("pipeline_version") != PIPELINE_VERSION
                        or provenance.get("pool_wall_cap_s") != 0.0
                        or old.get("objective_version") != objective["version"]
                        or provenance.get("weather_policy") != "fixed_prior_30c_zero_rain"
                        or provenance.get("order_mode") != "hybrid"
                        or provenance.get("profile_policy") != args.profile
                        or old.get("objective_sha256") != objective_sha256
                        or old.get("repo_rev") != repo_rev
                        or old.get("seed") != args.seed
                        or old.get("det_time") != args.det
                        or old.get("wall_time_s") != args.wall):
                    raise ValueError("Incompatible teacher provenance; choose a new output folder")
    done = load_done(out_dir)
    indices = list(range(args.start, args.start + args.count))
    if args.shard:
        try:
            shard_i, shard_n = (int(v) for v in args.shard.split("/", 1))
            if shard_n < 1 or not 0 <= shard_i < shard_n:
                raise ValueError
        except ValueError:
            ap.error("--shard must be a 0-based i/N with 0 <= i < N")
        indices = [idx for idx in indices if idx % shard_n == shard_i]
    todo = [i for i in indices if make_id(i) not in done]
    tag = args.tag or f"{socket.gethostname()}-{os.getpid()}-{int(time.time())}"
    out_path = os.path.join(out_dir, f"teacher_{tag}.jsonl")
    prog_path = os.path.join(out_dir, f"progress_{tag}.json")
    manifest = {"gen": GEN_VERSION, "pipeline_version": PIPELINE_VERSION,
                "pipeline_sha256": source_sha, "objective_version": objective["version"],
                "objective_sha256": objective_sha256, "repo_rev": repo_rev,
                "pool_wall_cap_s": 0.0, "det_time": args.det, "wall_time_s": args.wall,
                "order_mode": "hybrid", "weather_policy": "fixed_prior_30c_zero_rain",
                "profile_policy": args.profile, "seed": args.seed, "start": args.start,
                "count": args.count, "shard": args.shard, "workers": workers,
                "bucket_percent": {"gold_variant": 35, "conflict": 25, "multiday": 15, "random": 25}}
    with open(os.path.join(out_dir, f"manifest_{tag}.json"), "w", encoding="utf-8") as stream:
        json.dump(manifest, stream, ensure_ascii=False, indent=2)
    print(f"[gen] {len(todo)} bài cần làm (bỏ qua {args.count - len(todo)} đã có), "
          f"{workers} worker, phân phối gold=35% / conflict=25% / multi-day=15% / random=25%, "
          f"objective={objective['version']} sha256={objective_sha256}, ghi {out_path}", flush=True)
    if not todo:
        return 0
    t_start = time.time()
    n_ok = n_err = 0
    stat: Counter = Counter()
    ctx = mp.get_context("spawn")
    pool = ctx.Pool(workers, initializer=init_worker,
                    initargs=(repo, args.snapshot, args.det, args.wall, args.profile,
                              objective["version"], objective_sha256, repo_rev,
                              int(objective["solver_candidates"])))
    try:
        with open(out_path, "a", encoding="utf-8") as fh:
            for rec in pool.imap_unordered(_solve_star, [(i, args.seed) for i in todo], chunksize=1):
                fh.write(json.dumps(rec, ensure_ascii=False) + "\n")
                fh.flush()
                if "error" in rec:
                    n_err += 1
                else:
                    n_ok += 1
                    stat[rec["final_status"] or "no_plan"] += 1
                el = time.time() - t_start
                rate = n_ok / el * 3600 if el > 0 else 0
                with open(prog_path, "w", encoding="utf-8") as pf:
                    json.dump({"tag": tag, "workers": workers, "done": n_ok, "errors": n_err,
                               "todo": len(todo), "elapsed_min": round(el / 60, 1),
                               "per_hour": round(rate), "status": dict(stat),
                               "eta_min": round((len(todo) - n_ok - n_err) / max(rate, 1e-9) * 60, 1)},
                              pf, ensure_ascii=False)
                if args.max_seconds and el > args.max_seconds:
                    break
                if (n_ok + n_err) % 10 == 0:
                    print(f"[gen] completed={n_ok + n_err}/{len(todo)} ok={n_ok} errors={n_err}",
                          flush=True)
    finally:
        pool.terminate()
        pool.join()
    print(f"[gen] xong: {n_ok} bài, {n_err} lỗi, {round((time.time() - t_start) / 60, 1)} phút", flush=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
