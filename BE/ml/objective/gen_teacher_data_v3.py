#!/usr/bin/env python3
"""Sinh data "thầy" (teacher) cho bộ lọc ứng viên + Transformer pointer.

Mỗi dòng JSONL là một bài: một yêu cầu 1 ngày được sinh ngẫu nhiên (dựa trên
30 truy vấn gold + dữ liệu POI danang-v2), đi qua ĐÚNG pipeline thật của repo
(retrieval -> rank -> profiles.build_plan, tức CP-SAT), và lưu:
  - trip: yêu cầu đã sinh (kèm profile onboarding)
  - ranked: toàn bộ ứng viên sau retrieval, theo thứ tự rank, kèm điểm rank.py
  - pool: tập ứng viên solver thật sự thấy (cap E4=40; nhóm ưu tiên có thể giữ thêm)
  - solution: lời giải [poi_id, giờ bắt đầu, giờ kết thúc] theo thứ tự đi
  - solver_calls: mỗi lần gọi CP-SAT trong thang nới (số điểm, status, giây)
Nhãn cho bộ lọc: poi_id có nằm trong solution không. Nhãn cho pointer: thứ tự
trong solution. Không có dữ liệu Google nào bị dùng làm nhãn.

Id của bài là tất định (g<version>-<idx>), cùng idx thì cùng bài trên mọi máy,
nên có thể chia dải idx cho nhiều máy rồi gộp. Chạy lại sẽ bỏ qua bài đã có.

Ví dụ:
  python gen_teacher_data_v3.py --repo C:\\...\\Davel-Trace --out data --start 200000 --count 500 --workers 2
  python gen_teacher_data_v3.py --report --out data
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

GEN_VERSION = "v3"   # frozen objective E4, on the unpatched planner
DEFAULT_OBJECTIVE = os.path.join("BE", "app", "services", "objective_weights",
                                 "v2_candidate_e4.json")
DEFAULT_SNAPSHOT = os.path.join("BE", "data", "snapshots", "danang-v2")
GOLD_SUITE = os.path.join("BE", "eval", "gold", "t051_scoped_suite.json")

# (giờ đi, giờ về, trọng số). 3 khung đầu là đúng 3 khung của bộ gold.
WINDOWS = [("07:00", "12:00", 3), ("07:00", "18:00", 3), ("13:00", "18:00", 3),
           ("08:00", "21:00", 2), ("06:00", "11:00", 1), ("14:00", "22:00", 2),
           ("16:00", "22:00", 1), ("09:00", "17:00", 2)]
BUDGETS = [(500_000, 1), (1_000_000, 3), (2_000_000, 2), (3_000_000, 3), (5_000_000, 2)]
PARTIES = ["couple", "family", "friends"]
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
    import warnings
    warnings.filterwarnings("ignore")
    from BE.eval import baselines as B
    from BE.common import load_matrix_cells
    from BE.app.services import profiles, rank, retrieval, templates
    pois = B.load_pois(snapshot)
    by_id = {p["poi_id"]: p for p in pois}
    cells = load_matrix_cells(snapshot)
    gold = [r for r in B.load_json(GOLD_SUITE)]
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
    planner = {"rev": rev, "objective_version": objective_version,
               "objective_sha256": objective_sha256, "repo_rev": repo_rev,
               "det_time": det, "wall_time_s": wall,
               "solver_candidate_cap": solver_candidate_cap}
    _G.update(planner=planner)
    _G.update(pois=pois, by_id=by_id, cells=cells, gold=gold, must_pool=must_pool,
              active_ids=active_ids, calls=calls, det=det, wall=wall, profile=profile,
              rank=rank, retrieval=retrieval, templates=templates,
              profiles=profiles, snapshot=snapshot)


def sample_trip(rng: random.Random) -> dict:
    gold = _G["gold"]
    if rng.random() < 0.4:                       # biến thể của một truy vấn gold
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
    else:                                        # yêu cầu sinh mới hoàn toàn
        start, end = wpick(rng, WINDOWS)
        trip = {"budget": wpick(rng, BUDGETS), "travelers": wpick(rng, TRAVELERS),
                "start_time": start, "end_time": end,
                "activities": rng.sample(ACTIVITY_VOCAB, rng.randint(0, 3))}
        prof = {"party_type": rng.choice(PARTIES), "trip_purpose": "leisure",
                "spending_level": rng.randint(1, 3), "pace": rng.randint(1, 3),
                "fitness": rng.randint(1, 3), "food_prefs": list(rng.choice(FOOD_PREFS)),
                "allergy": [], "activities": [],
                "outdoor_bias": rng.choice([-0.5, 0.0, 0.0, 0.5]),
                "accessibility": [], "must_avoid": [], "transport": []}
        origin = "random"
        if rng.random() < 0.6:
            trip["avoid"] = [rng.choice(_G["active_ids"])]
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
    if len(eligible) != len(must):
        trip.pop("order_prefs", None)
    if eligible:
        trip["must_visit"] = eligible
    else:
        trip.pop("must_visit", None)
    trip["avoid"] = [a for a in trip.get("avoid", []) if a not in eligible]
    return {"trip": trip, "profile": prof, "origin": origin}


def solve_one(idx: int, base_seed: int) -> dict:
    rid = make_id(idx)
    rng = random.Random(base_seed * 1_000_003 + idx)
    t0 = time.time()
    try:
        s = sample_trip(rng)
        trip = {**s["trip"], "profile": s["profile"], "meals": True}
        calls = _G["calls"]
        calls.clear()
        found = _G["retrieval"].retrieve(trip, _G["pois"])
        cids = [c["poi_id"] for c in found["candidates"]]
        ranked = _G["rank"].rank([_G["by_id"][i] for i in cids], {"budget": trip["budget"]},
                                 {"trip": trip, "hour": trip.get("start_time", "07:00")})
        plan = _G["profiles"].build_plan(_G["profile"], trip, ranked, _G["by_id"], _G["cells"],
                                         workers=1, timeout_s=_G["wall"],
                                         deterministic_time=_G["det"], diagnose=False)
        acts = plan.get("activities") or []
        ctx = plan.get("_context") or {}
        final = next((c["status"] for c in reversed(calls)
                      if c["status"] in ("optimal", "feasible-timeout")), None)
        features = ((plan.get("_features") or {}).get("shown") or {}).get("features") or {}
        segments = {s["to_id"]: s["minutes"] for s in plan.get("segments") or []}
        from BE.app.services import gate, soft_rules
        itin = {"activities": [{"poi_id": a["poi_id"], "start": a.get("start"),
                                "end": a.get("end")} for a in acts]}
        gate_result = gate.report(itin, trip, _G["by_id"], _G["cells"]) if acts else None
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
            "snapshot": _G["snapshot"], "profile_name": _G["profile"],
            "det_time": _G["det"], "wall_time_s": _G["wall"],
            "origin": s["origin"], "planner": _G["planner"],
            "objective_version": _G["planner"]["objective_version"],
            "objective_sha256": _G["planner"]["objective_sha256"],
            "repo_rev": _G["planner"]["repo_rev"],
            "solver_candidate_cap": _G["planner"]["solver_candidate_cap"],
            "solver_candidates_used": len(ctx.get("pois") or []),
            "trip": s["trip"], "profile": s["profile"],
            "unmatched_activities": found.get("unmatched_activities") or [],
            "ranked": [[r["poi_id"], round(float(r.get("score") or 0.0), 4)] for r in ranked],
            "pool": [p["poi_id"] for p in (ctx.get("pois") or [])],
            "solution": [[a["poi_id"], a.get("start"), a.get("end")] for a in acts],
            "total_cost": plan.get("total_cost"),
            "infeasible_by": (plan.get("infeasible_by") or {}).get("rule"),
            "n_warnings": len(plan.get("warnings") or []),
            "solver_calls": list(calls),
            "final_status": final if acts else None,
            "solver_status": final,
            "features": features,
            "judge_plan": {"stops": judge_stops,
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
    ap.add_argument("--start", type=int, default=0)
    ap.add_argument("--count", type=int, default=1000)
    ap.add_argument("--workers", type=int, default=0, help="0 = số nhân - 1")
    ap.add_argument("--det", type=float, default=5.0, help="ngân sách CP-SAT mỗi lần gọi (deterministic time, như bộ eval)")
    ap.add_argument("--wall", type=float, default=60.0, help="giới hạn giây thật mỗi lần gọi")
    ap.add_argument("--profile", default="balanced")
    ap.add_argument("--objective", default=DEFAULT_OBJECTIVE,
                    help="frozen objective weights JSON (default: E4)")
    ap.add_argument("--seed", type=int, default=20261123)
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
    repo_rev = subprocess.run(["git", "describe", "--always", "--dirty"], cwd=repo,
                              capture_output=True, text=True, timeout=10).stdout.strip()
    workers = args.workers or max(1, (os.cpu_count() or 2) - 1)
    done = load_done(out_dir)
    todo = [i for i in range(args.start, args.start + args.count) if make_id(i) not in done]
    tag = args.tag or f"{socket.gethostname()}-{os.getpid()}-{int(time.time())}"
    out_path = os.path.join(out_dir, f"teacher_{tag}.jsonl")
    prog_path = os.path.join(out_dir, f"progress_{tag}.json")
    print(f"[gen] {len(todo)} bài cần làm (bỏ qua {args.count - len(todo)} đã có), "
          f"{workers} worker, phân phối gold-variant=40% / random-8-windows=60%, "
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
    finally:
        pool.terminate()
        pool.join()
    print(f"[gen] xong: {n_ok} bài, {n_err} lỗi, {round((time.time() - t_start) / 60, 1)} phút", flush=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
