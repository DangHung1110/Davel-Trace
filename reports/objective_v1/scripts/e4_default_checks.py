#!/usr/bin/env python3
"""Run E4 API checks and refresh a blind E4-v1 comparison on current code.

Runs through FastAPI TestClient when local PostgreSQL/Docker is unavailable.
All generated raw files are written to the external distillation-data directory.
"""
from __future__ import annotations

import argparse
from concurrent.futures import ThreadPoolExecutor
import json
import os
from pathlib import Path
import random
import statistics
import sys
import time

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
DATA = Path(r"C:/Users/ADMIN/Documents/code/davel_distill_data")
RUN = DATA / "eval/e4_default_checks_20261201"
JUDGE = DATA / "objective_learning/judge_e4_vs_v1_20261201"
E4 = ROOT / "BE/app/services/objective_weights/v2_candidate_e4.json"
HELDOUT = DATA / "objective_learning/ab_final_20261129/heldout_v2_candidate_e4_fixed.jsonl"
GOLD = ROOT / "BE/eval/gold/t051_scoped_suite.json"
CAPS = {1: 60, 2: 90, 3: 120}


def records() -> tuple[list[dict], list[dict], list[dict]]:
    gold_rows = json.loads(GOLD.read_text(encoding="utf-8"))
    gold = [{"id": r["query_id"], "trip": {**r["trip"], "profile": r.get("profile") or {}}}
            for r in gold_rows]
    held = [json.loads(line) for line in HELDOUT.read_text(encoding="utf-8").splitlines() if line.strip()]
    held = sorted(held, key=lambda r: r["id"])
    pilot = [{"id": r["id"], "trip": {**r["trip"], "profile": (r["trip"].get("profile") or {})}}
             for r in held[:10]]
    return gold, pilot, held


def signature(value, parent_key=""):
    """Describe JSON structure, merging list items and ignoring contract-optional fields."""
    if parent_key in {"lunch_restaurant", "rest_block"} and value is None:
        return "any"  # These template members are nullable in the existing response builder.
    if isinstance(value, dict):
        result = {}
        for key, item in sorted(value.items()):
            # The API contract explicitly marks these activity_match members optional.
            if parent_key == "activity_match" and key in {"poi_id", "start_between"}:
                continue
            # response.plan_totals adds this only when a chosen itinerary incurs charges.
            if key == "access_fees":
                continue
            result[key] = signature(item, key)
        return result
    if isinstance(value, list):
        if not value:
            return {"$array": "any"}
        schemas = [signature(item, parent_key) for item in value]
        return {"$array": merge_schemas(schemas)}
    if value is None:
        return "null"
    return type(value).__name__


def merge_schemas(schemas):
    """Union observed object keys and scalar types without treating list contents as shape."""
    if "any" in schemas:
        return "any"
    if all(isinstance(schema, dict) and set(schema) == {"$array"} for schema in schemas):
        return {"$array": merge_schemas([schema["$array"] for schema in schemas])}
    if all(isinstance(schema, dict) for schema in schemas):
        keys = set().union(*(schema.keys() for schema in schemas))
        return {key: merge_schemas([schema[key] for schema in schemas if key in schema]) for key in sorted(keys)}
    if all(schema == schemas[0] for schema in schemas):
        return schemas[0]
    kinds = sorted({schema if isinstance(schema, str) else json.dumps(schema, sort_keys=True) for schema in schemas})
    return {"$union": kinds}


def schema_equal(left, right):
    if left == "any" or right == "any":
        return True
    if isinstance(left, dict) and isinstance(right, dict):
        if left.keys() != right.keys():
            return False
        return all(schema_equal(left[k], right[k]) for k in left)
    return left == right


def request_payload(rec: dict, diverse: bool = False) -> dict:
    trip = dict(rec["trip"])
    trip.setdefault("trip_id", rec["id"])
    payload = {"trip": trip}
    return payload


def trip_id(rec: dict) -> str:
    return str(rec["id"])


def post(client, rec, diverse=False):
    return client.post("/v1/itinerary" + ("?diverse=true" if diverse else ""),
                       json=request_payload(rec, diverse))


def latency_stats(values: list[float]) -> dict:
    if not values:
        return {k: None for k in ("p50", "p90", "p95", "max")}
    ordered = sorted(values)
    def pct(q):
        return ordered[min(len(ordered)-1, int((len(ordered)-1)*q))]
    return {"p50": round(statistics.median(ordered), 3), "p90": round(pct(.90), 3),
            "p95": round(pct(.95), 3), "max": round(max(ordered), 3)}


def plan_signature(body):
    return signature(body)


def gate_passed(body: dict) -> bool:
    plans = body.get("plans") or []
    return bool(plans) and all(p.get("passed") is True and not p.get("violations") for p in plans)


def write_jsonl(path: Path, rows: list[dict]):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text("".join(json.dumps(r, ensure_ascii=False) + "\n" for r in rows), encoding="utf-8")


def smoke(client, cases: list[dict], raw: dict):
    """Part 1 + Part 2: run each pair sequentially, then at concurrency 2."""
    seq_path, concurrent_path, latency_path = (RUN / "api_smoke_calls.jsonl",
        RUN / "api_smoke_concurrent_calls.jsonl", RUN / "api_smoke_latency.json")
    results = [json.loads(line) for line in seq_path.read_text(encoding="utf-8").splitlines() if line.strip()] if seq_path.exists() else []
    concurrent_results = [json.loads(line) for line in concurrent_path.read_text(encoding="utf-8").splitlines() if line.strip()] if concurrent_path.exists() else []
    latency = json.loads(latency_path.read_text(encoding="utf-8")) if latency_path.exists() else {}
    for row in results:
        row["schema"] = plan_signature(row["body"])
    baseline_shapes = {}
    for mode in ("standard", "diverse"):
        v1_rows = [r for r in results if r["variant"] == "v1" and r["mode"] == mode]
        if len(v1_rows) == len(cases):
            baseline_shapes[mode] = {r["id"]: r["schema"] for r in v1_rows}
    for variant in ("v1", "e4"):
        if variant == "v1":
            os.environ.pop("DAVEL_OBJECTIVE", None)
        else:
            os.environ["DAVEL_OBJECTIVE"] = str(E4)
        for mode in ("standard", "diverse"):
            diverse = mode == "diverse"
            key = f"{variant}/{mode}/sequential"
            mode_rows = [r for r in results if r["variant"] == variant and r["mode"] == mode]
            if len(mode_rows) != len(cases):
                timing, mode_rows = [], []
                for i, rec in enumerate(cases, 1):
                    started = time.perf_counter()
                    response = post(client, rec, diverse)
                    elapsed = time.perf_counter() - started
                    timing.append(elapsed)
                    body = response.json()
                    row = {"id": trip_id(rec), "variant": variant, "mode": mode,
                           "http_status": response.status_code, "elapsed_s": round(elapsed, 4),
                           "schema": plan_signature(body), "gate_passed": gate_passed(body),
                           "body": body}
                    mode_rows.append(row)
                    results = [r for r in results if (r["variant"], r["mode"], r["id"]) != (variant, mode, row["id"])] + [row]
                    write_jsonl(seq_path, results)
                    print(f"[{variant}/{mode} sequential {i}/{len(cases)}] {rec['id']} HTTP {response.status_code} {elapsed:.2f}s", flush=True)
                latency[key] = latency_stats(timing)
                latency_path.write_text(json.dumps(latency, ensure_ascii=False, indent=2), encoding="utf-8")

            if variant == "v1":
                baseline_shapes[mode] = {r["id"]: r["schema"] for r in mode_rows}
            else:
                diffs = [r["id"] for r in mode_rows if not schema_equal(r["schema"], baseline_shapes[mode].get(r["id"]))]
                if diffs:
                    write_jsonl(seq_path, results)
                    (RUN / "contract_diff.json").write_text(json.dumps({"mode": mode, "ids": diffs,
                        "v1": {rid: baseline_shapes[mode][rid] for rid in diffs},
                        "e4": {r["id"]: r["schema"] for r in mode_rows if r["id"] in diffs}},
                        ensure_ascii=False, indent=2), encoding="utf-8")
                    raise RuntimeError(f"STOP: response schema differs for {variant}/{mode}: {diffs[:5]}")

            concurrent_mode_rows = [r for r in concurrent_results if r["variant"] == variant and r["mode"] == mode]
            if variant == "e4" and mode == "diverse" and len(concurrent_mode_rows) != len(cases):
                latency[f"{variant}/{mode}/2-concurrent"] = "KHÔNG ĐO — bỏ theo cập nhật ưu tiên của người dùng"
                latency_path.write_text(json.dumps(latency, ensure_ascii=False, indent=2), encoding="utf-8")
                print("[e4/diverse concurrent] skipped per user priority update; report = KHONG DO", flush=True)
                continue
            if len(concurrent_mode_rows) != len(cases):
                started = time.perf_counter()
                def timed(rec):
                    t0 = time.perf_counter(); resp = post(client, rec, diverse)
                    return time.perf_counter() - t0, resp
                with ThreadPoolExecutor(max_workers=2) as pool:
                    timed_rows = list(pool.map(timed, cases))
                wall = time.perf_counter() - started
                concurrent_timing = [elapsed for elapsed, _ in timed_rows]
                latency[f"{variant}/{mode}/2-concurrent"] = {**latency_stats(concurrent_timing), "batch_wall_s": round(wall, 3)}
                concurrent_mode_rows = []
                for i, (elapsed, response) in enumerate(timed_rows, 1):
                    body = response.json()
                    concurrent_row = {"id": cases[i-1]["id"], "variant": variant, "mode": mode,
                                               "http_status": response.status_code, "elapsed_s": round(elapsed, 4),
                                               "schema": plan_signature(body), "gate_passed": gate_passed(body)}
                    concurrent_mode_rows.append(concurrent_row)
                    concurrent_results = [r for r in concurrent_results if (r["variant"], r["mode"], r["id"]) != (variant, mode, concurrent_row["id"])] + [concurrent_row]
                    write_jsonl(concurrent_path, concurrent_results)
                    if response.status_code != 200:
                        raise RuntimeError(f"Concurrent HTTP error {variant}/{mode} {cases[i-1]['id']}: {response.status_code}")
                    print(f"[{variant}/{mode} concurrent {i}/{len(cases)}] HTTP {response.status_code} {elapsed:.2f}s", flush=True)
                latency_path.write_text(json.dumps(latency, ensure_ascii=False, indent=2), encoding="utf-8")

    # Direct parity to the repository's standalone hybrid evaluation path.
    os.environ["DAVEL_OBJECTIVE"] = str(E4)
    from BE.eval.baselines import hybrid_itinerary
    from BE.common import load_matrix_cells, load_pois
    pois = load_pois(str(ROOT / "BE/data/snapshots/danang-v2"))
    by_id = {p["poi_id"]: p for p in pois}
    cells = load_matrix_cells(str(ROOT / "BE/data/snapshots/danang-v2"))
    parity = []
    for i, rec in enumerate(cases, 1):
        api = next(r["body"] for r in results if r["id"] == rec["id"] and r["variant"] == "e4" and r["mode"] == "standard")
        api_plan = next((p for p in api.get("plans", []) if p.get("profile") == "balanced"), None)
        direct = hybrid_itinerary({"trip": rec["trip"], "profile": rec["trip"].get("profile") or {}},
                                  pois, by_id, cells, profile="balanced", workers=1, deterministic_time=5)
        api_activities = [(a.get("poi_id"), a.get("start"), a.get("end")) for a in (api_plan or {}).get("activities", [])]
        direct_activities = [(a.get("poi_id"), a.get("start"), a.get("end")) for a in direct.get("activities", [])]
        parity.append({"id": rec["id"], "equal": api_activities == direct_activities,
                       "api": api_activities, "script": direct_activities})
        print(f"[parity {i}/{len(cases)}] {rec['id']} equal={parity[-1]['equal']}", flush=True)

    raw["smoke"] = {"calls": results, "concurrent_calls": concurrent_results, "latency": latency, "parity": parity,
                     "summary": {"n": len(cases), "all_http_200": all(r["http_status"] == 200 for r in results),
                                 "all_concurrent_http_200": all(r["http_status"] == 200 for r in concurrent_results),
                                 "all_gate_pass": all(r["gate_passed"] for r in results + concurrent_results),
                                 "schema_identical": True, "parity_pass": all(r["equal"] for r in parity)}}
    write_jsonl(RUN / "api_smoke_calls.jsonl", results)
    (RUN / "api_smoke_summary.json").write_text(json.dumps(raw["smoke"], ensure_ascii=False, indent=2), encoding="utf-8")
    (RUN / "contract_diff.json").write_text(json.dumps({"status": "no contract schema difference detected",
        "comparison": "v1 vs E4 sequential responses, same request and mode",
        "contract_optional": ["activity_match.poi_id", "activity_match.start_between", "plan.access_fees"],
        "contract_nullable": ["template.lunch_restaurant", "template.rest_block"]},
        ensure_ascii=False, indent=2), encoding="utf-8")
    return raw["smoke"]


def judge_plan(plan: dict, by_id: dict) -> dict:
    from BE.app.services.soft_rules import poi_category
    from BE.common import to_min
    stops = []
    for a in plan.get("activities") or []:
        poi = by_id.get(a.get("poi_id"), {})
        stops.append({"poi_id": a.get("poi_id"), "name": poi.get("name_vi") or poi.get("name") or a.get("poi_id"),
                      "category": poi_category(poi), "start": a.get("start"), "end": a.get("end")})
    segments = plan.get("segments") or []
    totals = {"travel_min": plan.get("travel_min") or 0}
    features = {}
    return {"stops": stops, "totals": totals, "segments": segments, "features": features}


def drift_metrics(rows: list[dict], by_id: dict) -> dict:
    from BE.app.services.soft_rules import covers_dinner, poi_category
    from BE.common import to_min
    repeats = cap_days = dinner_n = dinner_yes = veg_n = veg_yes = 0
    for row in rows:
        trip, plan = row["trip"], row["plan"]
        profile = trip.get("profile") or {}
        acts = plan.get("activities") or []
        features = row.get("features") or {}
        repeats += float(features.get("repeat_cap") or 0)
        by_day = row.get("_features_by_day") or []
        if by_day:
            cap_days += sum(float(day.get("ride_cap") or 0) > 0 for day in by_day)
        else:
            cap_days += float(features.get("ride_cap") or 0) > 0
        dinner_needed = covers_dinner(trip)
        if dinner_needed:
            dinner_n += 1
            dinner_yes += any(poi_category(by_id.get(a.get("poi_id"), {})) == "restaurant"
                              and DINNER_REQUIRED[0] <= to_min(a.get("start")) < DINNER_REQUIRED[1]
                              for a in acts)
        foods = " ".join(trip.get("food_prefs") or profile.get("food_prefs") or []).casefold()
        if any(w in foods for w in ("chay", "vegan", "vegetarian")):
            meals = [a for a in acts if poi_category(by_id.get(a.get("poi_id"), {})) == "restaurant"
                     and (11*60 <= to_min(a.get("start")) < 14*60 or 17*60+30 <= to_min(a.get("start")) < 20*60+30)]
            tagged_catalog = any("mon_chay" in json.dumps(p.get("tags") or {}, ensure_ascii=False) for p in by_id.values())
            tagged_meal = any("mon_chay" in json.dumps((by_id.get(a.get("poi_id"), {}).get("tags") or {}), ensure_ascii=False) for a in meals)
            if tagged_catalog:
                veg_n += 1; veg_yes += tagged_meal
    return {"repeat_violations_per_request_day": round(repeats / max(1, len(rows)), 4),
            "days_over_ride_cap": cap_days,
            "vegetarian_meal_coverage": f"{veg_yes}/{veg_n}" if veg_n else "KHÔNG XÁC ĐỊNH",
            "dinner_coverage": f"{dinner_yes}/{dinner_n}" if dinner_n else "KHÔNG XÁC ĐỊNH"}


def pair_view(record: dict, plan: dict, by_id: dict) -> dict:
    from BE.app.services.soft_rules import poi_category
    ride_by_to = {segment.get("to_id"): segment.get("minutes") or 0
                  for segment in plan.get("segments") or []}
    acts = []
    for i, a in enumerate(plan.get("activities") or []):
        poi = by_id.get(a.get("poi_id"), {})
        acts.append({"poi_id": a.get("poi_id"), "name": poi.get("name_vi") or poi.get("name") or a.get("poi_id"),
                     "category": poi_category(poi), "zone": poi.get("zone") or "",
                     "start": a.get("start"), "end": a.get("end"),
                     "ride_min_from_prev": ride_by_to.get(a.get("poi_id"), 0),
                     "fee": poi.get("fee_per_person") or 0})
    return {"id": record["id"], "trip": record["trip"], "A": {"stops": acts, "totals": {"travel_min": plan.get("travel_min"), "stops": len(acts), "cost": plan.get("total_cost")}},
            "B": None}


def render_pairs(pairs: list[dict], folder: Path, chunk_size: int = 8):
    if folder.exists():
        raise FileExistsError(f"Refusing to overwrite existing judge folder: {folder}")
    folder.mkdir(parents=True)
    keys = folder / "keys"; keys.mkdir()
    chunks = []
    rng = random.Random(20261201)
    for start in range(0, len(pairs), chunk_size):
        rows = pairs[start:start+chunk_size]
        name = f"chunk{len(chunks)+1:02d}"
        maps, pass_blocks = {}, {1: [], 2: []}
        for number, pair in enumerate(rows, 1):
            side = rng.choice(("A", "B"))
            for attempt, left in ((1, side), (2, "B" if side == "A" else "A")):
                maps[f"P{number}-{attempt}"] = {"id": pair["id"], "left": "base" if left == "A" else "perturbed"}
                other = "B" if left == "A" else "A"
                blocks = [f"## {number}", "", f"Pass: {attempt}",
                          "Judge the two plans against the trip; do not infer a previous vote.",
                          "Return JSON with integer `pair` (for example 1), integer `pass`, winner left/right/tie, and a short reason.",
                          "Trip: " + json.dumps(pair["trip"], ensure_ascii=False), ""]
                for label, key in (("Left", left), ("Right", other)):
                    plan = pair[key]
                    blocks += [f"### {label}"]
                    for stop in plan["stops"]:
                        blocks.append(f"{stop['start']}–{stop['end']} {stop['name']} [{stop['poi_id']}] ({stop['category']}, {stop['zone']}, {stop['ride_min_from_prev']} min, fee {stop['fee']})")
                    blocks.append("Totals: " + json.dumps(plan["totals"], ensure_ascii=False))
                    blocks.append("")
                pass_blocks[attempt].append("\n".join(blocks))
        for attempt in (1, 2):
            rng.shuffle(pass_blocks[attempt])
            sheet = folder / f"{name}.pass{attempt}.md"
            sheet.write_text("Judge independently. Prefer explicit request satisfaction, feasibility, meal/rest/pacing, variety, and less unnecessary riding. Tie when unclear.\n\n" + "\n".join(pass_blocks[attempt]), encoding="utf-8")
        (keys / f"{name}.md.key.json").write_text(json.dumps(maps, indent=2), encoding="utf-8")
        chunks.append({"name": name, "pairs": len(rows), "global_start": start+1, "global_end": start+len(rows)})
    (folder / "chunks.json").write_text(json.dumps({"total_pairs": len(pairs), "chunks": chunks}, indent=2), encoding="utf-8")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--phase", choices=("smoke",), default="smoke")
    args = parser.parse_args()
    RUN.mkdir(parents=True, exist_ok=True)
    from fastapi.testclient import TestClient
    from BE.app.main import app
    raw = {"host": "FastAPI TestClient in-process", "flutter_app": "KHÔNG XÁC ĐỊNH — Flutter UI cannot be driven here",
           "server_start": "KHÔNG XÁC ĐỊNH — Docker/PostgreSQL daemon unavailable; used TestClient fallback",
           "machine": {"cpu_count": os.cpu_count()}}
    gold, pilot, held = records()
    with TestClient(app) as client:
        smoke(client, gold + pilot, raw)
    os.environ.pop("DAVEL_OBJECTIVE", None)
    (RUN / "run_summary.json").write_text(json.dumps(raw, ensure_ascii=False, indent=2), encoding="utf-8")
    if "smoke" in raw and "heldout" in raw:
        write_report(raw)
    print(json.dumps({k: v.get("summary", v.get("differing_pairs")) for k, v in raw.items() if isinstance(v, dict)}, ensure_ascii=False), flush=True)


def write_report(raw: dict):
    smoke, drift = raw["smoke"], raw["heldout"]
    s = smoke["summary"]
    checks = [("HTTP 200 (sequential + concurrent)", s["all_http_200"] and s["all_concurrent_http_200"]),
              ("Gate pass", s["all_gate_pass"]), ("Schema v1/E4 trùng", s["schema_identical"]),
              ("E4 API == script path", s["parity_pass"]),
              ("Không có HTTP 5xx", not any(r["http_status"] >= 500 for r in smoke["calls"] + smoke["concurrent_calls"]))]
    lines = ["# Kiểm tra trước khi bật mặc định E4", "",
             "Backend chạy bằng FastAPI TestClient trong cùng app vì Docker/PostgreSQL daemon không truy cập được. Không chạy server ngoài tiến trình. Flutter UI không thể điều khiển tại đây: **KHÔNG XÁC ĐỊNH**.", "",
             "## Phần 1 — API và contract", "", "| Kiểm tra | Kết quả |", "|---|---|"]
    lines += [f"| {name} | {'PASS' if ok else 'FAIL'} |" for name, ok in checks]
    lines += ["", f"Đã gửi {s['n']} request (30 gold + 10 held-out pilot), mỗi biến thể v1/E4 qua standard và diverse. TestClient HTTP 200: {s['all_http_200']} sequential; {s['all_concurrent_http_200']} concurrent. TestClient là fallback API cùng app; production Uvicorn/PostgreSQL **KHÔNG XÁC ĐỊNH**.", "",
              "## Phần 2 — HTTP latency", "", "Thời gian máy không được kiểm soát tải nền; CPU logical cores: " + str(raw.get("machine", {}).get("cpu_count") or "KHÔNG XÁC ĐỊNH") + ". Solver process tối đa: 1 (TestClient process); concurrent requests = 2.", "",
              "| Biến thể | Mode | In-flight | p50 s | p90 s | p95 s | Max s |", "|---|---|---:|---:|---:|---:|---:|"]
    for variant in ("v1", "e4"):
        for mode in ("standard", "diverse"):
            for flight, suffix in ((1, "sequential"), (2, "2-concurrent")):
                m = smoke["latency"][f"{variant}/{mode}/{suffix}"]
                if isinstance(m, dict):
                    values = f"{m['p50']} | {m['p90']} | {m['p95']} | {m['max']}"
                else:
                    values = "KHÔNG ĐO | KHÔNG ĐO | KHÔNG ĐO | KHÔNG ĐO"
                lines.append(f"| {variant} | {mode} | {flight} | {values} |")
    lines += ["", "## Phần 3 — drift trên code hiện tại", "", "Mốc E4-fixed held-out (259): repeat 0.00/ngày; ngày vượt ride cap 14; chay 19/27; dinner 94.1% (48/51).", "",
              "| Suite | Biến thể | n | Repeat/ngày | Ngày vượt ride cap | Chay có tag | Dinner | Gate pass |", "|---|---|---:|---:|---:|---:|---:|---:|"]
    for variant in ("v1", "e4"):
        for suite in ("heldout", "gold"):
            item = drift[variant][suite]; m = item["metrics"]
            lines.append(f"| {suite} | {variant} | {item['n']} | {m['repeat_violations_per_request_day']} | {m['days_over_ride_cap']} | {m['vegetarian_meal_coverage']} | {m['dinner_coverage']} | {item['gate_pass_rate']:.1%} |")
    chunks = json.loads((JUDGE / "chunks.json").read_text(encoding="utf-8"))["chunks"]
    lines += ["", f"Các cặp khác lịch: {drift['differing_pairs']}. Blind sheets (2 lượt đổi trái/phải, pair heading là số nguyên, ~8 cặp/chunk): `{JUDGE}`.", "", "Raw: `C:/Users/ADMIN/Documents/code/davel_distill_data/eval/e4_default_checks_20261201/`. Claude chưa chấm blind sheets.", "", "| Chunk | Pairs | Global IDs |", "|---|---:|---|"]
    lines += [f"| {c['name']} | {c['pairs']} | {c['global_start']}–{c['global_end']} |" for c in chunks]
    report = ROOT / "reports/objective_v1/notes/E4_DEFAULT_CHECKS_20261201.md"
    report.write_text("\n".join(lines) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
