#!/usr/bin/env python3
"""Rerun E4-vs-v1 through the pinned eval_objective baseline harness.

Uses two solver worker processes, one OR-Tools worker each, deterministic_time=5,
and writes new raw files only. The judge is never run here.
"""
from __future__ import annotations

import json
import os
from pathlib import Path
import random
import statistics
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
DATA = Path(r"C:/Users/ADMIN/Documents/code/davel_distill_data")
RUN = DATA / "eval/e4_default_checks_20261201"
HELDOUT = DATA / "objective_learning/ab_final_20261129/heldout_v2_candidate_e4_fixed.jsonl"
GOLD = ROOT / "BE/eval/gold/t051_scoped_suite.json"
E4 = ROOT / "BE/app/services/objective_weights/v2_candidate_e4.json"
EVAL = ROOT / "reports/objective_v1/scripts/eval_objective.py"
JUDGE = DATA / "objective_learning/judge_e4_vs_v1_20261201"
SCRIPT_INPUT = RUN / "heldout_gold_script_input.jsonl"
V1_OUT = RUN / "heldout_script_v1.jsonl"
E4_OUT = RUN / "heldout_script_e4.jsonl"
REPORT = ROOT / "reports/objective_v1/notes/E4_DEFAULT_CHECKS_20261201.md"


def write_jsonl(path: Path, rows: list[dict]) -> None:
    path.write_text("".join(json.dumps(row, ensure_ascii=False) + "\n" for row in rows), encoding="utf-8")


def prepare_input() -> list[dict]:
    held = [json.loads(line) for line in HELDOUT.read_text(encoding="utf-8").splitlines() if line.strip()]
    gold_raw = json.loads(GOLD.read_text(encoding="utf-8"))
    gold = []
    for item in gold_raw:
        trip = dict(item["trip"])
        profile = item.get("profile") or trip.get("profile") or {}
        trip.setdefault("profile", profile)
        gold.append({"id": item["query_id"], "trip": trip, "profile": profile,
                     "solution": [], "elapsed_s": 0.0})
    rows = []
    for item in held + gold:
        row = dict(item)
        row.setdefault("profile", (row.get("trip") or {}).get("profile") or {})
        row.setdefault("solution", [])
        row.setdefault("elapsed_s", 0.0)
        rows.append(row)
    if len(rows) != 289 or len({row["id"] for row in rows}) != 289:
        raise ValueError(f"Expected 259 held-out + 30 gold unique IDs; got {len(rows)} rows")
    if SCRIPT_INPUT.exists():
        raise FileExistsError(f"Refusing to overwrite {SCRIPT_INPUT}")
    write_jsonl(SCRIPT_INPUT, rows)
    return rows


def run_eval(config: str, out: Path, ids_input: Path) -> None:
    if out.exists():
        raise FileExistsError(f"Refusing to overwrite {out}")
    cmd = [sys.executable, str(EVAL), str(ROOT), str(ids_input), str(ids_input),
           str(out), config, "2"]
    print("Running:", " ".join(cmd), flush=True)
    subprocess.run(cmd, cwd=ROOT, check=True)


def load_rows(path: Path) -> list[dict]:
    return [json.loads(line) for line in path.read_text(encoding="utf-8").splitlines() if line.strip()]


def plan_differ(a: dict, b: dict) -> bool:
    return (a.get("solution") or []) != (b.get("solution") or [])


def make_pair(r1: dict, r4: dict) -> dict:
    return {"id": r1["id"], "trip": r1["trip"], "A": r1["judge_plan"], "B": r4["judge_plan"]}


def render_pairs(pairs: list[dict], folder: Path, chunk_size: int = 8) -> list[dict]:
    if folder.exists():
        raise FileExistsError(f"Refusing to overwrite judge folder: {folder}")
    folder.mkdir(parents=True)
    keys = folder / "keys"
    keys.mkdir()
    chunks = []
    rng = random.Random(20261201)
    for start in range(0, len(pairs), chunk_size):
        rows = pairs[start:start + chunk_size]
        name = f"chunk{len(chunks) + 1:02d}"
        mapping, sheets = {}, {1: [], 2: []}
        for number, pair in enumerate(rows, 1):
            first = rng.choice(("A", "B"))
            for attempt, left in ((1, first), (2, "B" if first == "A" else "A")):
                right = "B" if left == "A" else "A"
                mapping[f"P{number}-{attempt}"] = {
                    "id": pair["id"],
                    "left": "base" if left == "A" else "perturbed",
                }
                blocks = [
                    f"## {number}", "", f"Pass: {attempt}",
                    "Judge independently against the trip. Do not infer another pass's vote.",
                    "Return JSON with integer `pair` (e.g. 1), integer `pass`, winner left/right/tie, and a short reason.",
                    "Trip: " + json.dumps(pair["trip"], ensure_ascii=False), "",
                ]
                for side, label in ((left, "Left"), (right, "Right")):
                    plan = pair[side]
                    blocks.append(f"### {label}")
                    for stop in plan.get("stops") or []:
                        blocks.append(
                            f"{stop.get('start')}–{stop.get('end')} {stop.get('name')} "
                            f"[{stop.get('poi_id')}] ({stop.get('category')}, {stop.get('zone')}, "
                            f"{stop.get('ride_min_from_prev', 0)} min, fee {stop.get('fee', 0)})")
                    blocks.append("Rest: " + json.dumps(plan.get("rest"), ensure_ascii=False))
                    blocks.append("Totals: " + json.dumps(plan.get("totals") or {}, ensure_ascii=False))
                    blocks.append("")
                sheets[attempt].append("\n".join(blocks))
        for attempt in (1, 2):
            rng.shuffle(sheets[attempt])
            (folder / f"{name}.pass{attempt}.md").write_text(
                "Judge independently. Prefer explicit request satisfaction, feasibility, meal/rest/pacing, variety, and less unnecessary riding. Tie when unclear.\n\n"
                + "\n".join(sheets[attempt]), encoding="utf-8")
        (keys / f"{name}.md.key.json").write_text(json.dumps(mapping, ensure_ascii=False, indent=2), encoding="utf-8")
        chunks.append({"name": name, "pairs": len(rows), "global_start": start + 1,
                       "global_end": start + len(rows)})
    (folder / "chunks.json").write_text(json.dumps({"total_pairs": len(pairs), "chunks": chunks}, indent=2), encoding="utf-8")
    return chunks


def vegetarian_metric(rows: list[dict], by_id: dict) -> str:
    from BE.app.services.soft_rules import poi_category
    from BE.common import to_min

    def tagged(poi: dict) -> bool:
        dishes = poi.get("dishes") or []
        tags = poi.get("tags") or {}
        raw = tags.get("dishes") or [] if isinstance(tags, dict) else []
        return (any("mon_chay" in str(item).casefold() or "món chay" in str(item).casefold()
                    for item in dishes)
                or any(isinstance(item, dict) and item.get("dish") == "mon_chay" for item in raw))

    count = covered = 0
    tagged_catalog = any(tagged(poi) for poi in by_id.values())
    if not tagged_catalog:
        return "KHÔNG XÁC ĐỊNH"
    for row in rows:
        trip = row["trip"]
        profile = trip.get("profile") or row.get("profile") or {}
        food = " ".join(trip.get("food_prefs") or profile.get("food_prefs") or []).casefold()
        if not any(word in food for word in ("chay", "vegan", "vegetarian")):
            continue
        count += 1
        meals = [stop for stop in row.get("judge_plan", {}).get("stops", [])
                 if stop.get("category") == "restaurant"
                 and (11 * 60 <= to_min(stop.get("start")) < 14 * 60
                      or 17 * 60 + 30 <= to_min(stop.get("start")) < 20 * 60 + 30)]
        covered += any(tagged(by_id.get(s.get("poi_id"), {})) for s in meals)
    return f"{covered}/{count}" if count else "KHÔNG XÁC ĐỊNH"


def metrics(rows: list[dict], by_id: dict) -> dict:
    from BE.app.services.soft_rules import covers_dinner

    repeats = sum(float((row.get("features") or {}).get("repeat_cap") or 0) for row in rows)
    cap_days = sum(float((row.get("features") or {}).get("ride_cap") or 0) > 0 for row in rows)
    dinner_rows = [row for row in rows if row.get("evening_day")]
    dinner = f"{sum(bool(row.get('dinner_covered')) for row in dinner_rows)}/{len(dinner_rows)}" if dinner_rows else "KHÔNG XÁC ĐỊNH"
    passed = sum((row.get("gate") or {}).get("passed") is True for row in rows)
    return {"n": len(rows), "repeat_per_day": round(repeats / max(1, len(rows)), 4),
            "ride_cap_days": cap_days, "vegetarian": vegetarian_metric(rows, by_id),
            "dinner": dinner, "gate_pass": passed / max(1, len(rows))}


def parity_diagnostics() -> dict:
    data = json.loads((RUN / "api_smoke_summary.json").read_text(encoding="utf-8"))
    rows = data.get("parity") or []
    fields = {"poi_id": 0, "start": 0, "end": 0, "plan_length": 0}
    examples = []
    for row in rows:
        if row.get("equal"):
            continue
        api, script = row.get("api") or [], row.get("script") or []
        if len(api) != len(script):
            fields["plan_length"] += 1
        diffs = set()
        for i in range(min(len(api), len(script))):
            for j, field in enumerate(("poi_id", "start", "end")):
                if api[i][j] != script[i][j]:
                    fields[field] += 1
                    diffs.add(field)
        if len(examples) < 8:
            examples.append({"id": row["id"], "fields": sorted(diffs),
                             "api_activities": len(api), "script_activities": len(script)})
    return {"total": len(rows), "equal": sum(bool(r.get("equal")) for r in rows),
            "different": sum(not bool(r.get("equal")) for r in rows), "fields": fields,
            "examples": examples}


def latency_from_calls(rows: list[dict]) -> dict | None:
    values = [float(row["elapsed_s"]) for row in rows if row.get("elapsed_s") is not None]
    if not values:
        return None
    values.sort()
    percentile = lambda q: values[min(len(values) - 1, int((len(values) - 1) * q))]
    return {"p50": round(statistics.median(values), 3), "p90": round(percentile(.90), 3),
            "p95": round(percentile(.95), 3), "max": round(max(values), 3)}


def report(v1: list[dict], e4: list[dict], chunks: list[dict], pair_count: int, by_id: dict) -> None:
    smoke = json.loads((RUN / "api_smoke_summary.json").read_text(encoding="utf-8"))
    latency = json.loads((RUN / "api_smoke_latency.json").read_text(encoding="utf-8"))
    api_calls = load_rows(RUN / "api_smoke_calls.jsonl")
    conc_calls = load_rows(RUN / "api_smoke_concurrent_calls.jsonl")
    parity = parity_diagnostics()
    lines = ["# Kiểm tra trước khi bật mặc định E4", "",
             "## Phần 1 — API, contract và parity", "",
             "Backend dùng FastAPI TestClient cùng app trong tiến trình vì Docker/PostgreSQL không khả dụng ở lượt kiểm tra này. Uvicorn + PostgreSQL và Flutter UI: **KHÔNG XÁC ĐỊNH**.", "",
             "| Kiểm tra | Kết quả |", "|---|---|",
             f"| API HTTP 200 tuần tự | {'PASS' if len(api_calls) == 160 and all(r['http_status'] == 200 for r in api_calls) else 'FAIL'} ({sum(r['http_status'] == 200 for r in api_calls)}/160) |",
             f"| API HTTP 200 concurrency=2 | {'PASS' if len(conc_calls) == 120 and all(r['http_status'] == 200 for r in conc_calls) else 'FAIL'} ({sum(r['http_status'] == 200 for r in conc_calls)}/120; E4/diverse được bỏ đo theo cập nhật ưu tiên) |",
             f"| Schema v1/E4 tuần tự | {'PASS' if smoke.get('summary', {}).get('schema_identical') else 'FAIL'} |",
             f"| Gate pass trên các response đã đo | {'PASS' if smoke.get('summary', {}).get('all_gate_pass') else 'FAIL'} ({sum(r.get('gate_passed') is True for r in api_calls)}/{len(api_calls)} response tuần tự; {'KHÔNG ĐẠT' if not smoke.get('summary', {}).get('all_gate_pass') else 'đạt'}) |",
             f"| E4 API = eval script | {'PASS' if parity['different'] == 0 else 'FAIL'} ({parity['equal']}/{parity['total']} giống; {parity['different']} khác) |",
             f"| HTTP 5xx | {'NONE' if not any(r['http_status'] >= 500 for r in api_calls + conc_calls) else 'PRESENT'} |", "",
             "Khác biệt schema data-dependent đã loại khỏi phép so contract: `activity_match.poi_id/start_between` optional theo spec; `plan.access_fees` được thêm khi lịch có phí theo `BE/app/services/response.py`; `template.lunch_restaurant/rest_block` nullable; mảng rỗng không xác định schema phần tử. Không còn khác biệt schema contract ở 40 gold/pilot requests.", "",
             "### API-vs-script parity — finding", "",
             f"Trong {parity['total']} request so E4 API với `BE.eval.baselines.hybrid_itinerary`, chỉ {parity['equal']} lịch trùng hoàn toàn; {parity['different']} lịch khác. Các thành phần thay đổi là POI (`poi_id`), giờ bắt đầu/kết thúc (`start`, `end`) và đôi lúc số hoạt động (`plan_length`). Ví dụ: "
             + "; ".join(f"{x['id']} ({', '.join(x['fields']) or 'số hoạt động'})" for x in parity['examples']) + ".", "",
             "Đây là khác biệt giữa hai đường chạy hiện có: API dùng lọc hồ sơ/template và mặc định ba profile kèm kiểm tra khác biệt chéo; eval baseline chạy trực tiếp balanced retrieval/rank/solver. Kết quả parity là FAIL; chưa đổi API hay contract.", "",
             "## Phần 2 — HTTP latency", "",
             f"Logical CPU: {os.cpu_count() or 'KHÔNG XÁC ĐỊNH'}. Máy có tải nền; chỉ một tiến trình solver test, concurrency requests tối đa 2.", "",
             "| Biến thể | Mode | In-flight | p50 s | p90 s | p95 s | Max s |", "|---|---|---:|---:|---:|---:|---:|"]
    for variant in ("v1", "e4"):
        for mode in ("standard", "diverse"):
            for flight, suffix in ((1, "sequential"), (2, "2-concurrent")):
                value = latency.get(f"{variant}/{mode}/{suffix}")
                source = api_calls if flight == 1 else conc_calls
                if not isinstance(value, dict):
                    fallback = [r for r in source if r.get("variant") == variant and r.get("mode") == mode]
                    value = latency_from_calls(fallback)
                if isinstance(value, dict):
                    vals = " | ".join(str(value.get(k)) for k in ("p50", "p90", "p95", "max"))
                else:
                    vals = "KHÔNG ĐO | KHÔNG ĐO | KHÔNG ĐO | KHÔNG ĐO"
                lines.append(f"| {variant} | {mode} | {flight} | {vals} |")
    lines += ["", "E4/diverse concurrency=2: **KHÔNG ĐO** theo cập nhật ưu tiên của người dùng (không dùng phần chạy dở làm số liệu).", "",
              "## Phần 3 — script-path rerun trên code hiện tại", "",
              "Đã dùng lại `reports/objective_v1/scripts/eval_objective.py`: deterministic_time=5, một worker bên trong mỗi solver, hai worker process; chạy v1 xong mới chạy E4. Script-path API outputs riêng trong `C:/Users/ADMIN/Documents/code/davel_distill_data/eval/e4_default_checks_20261201/heldout_script_*.jsonl`.", "",
              "Mốc 30/11 E4-fixed heldout (259): repeat 0.00/ngày; ngày vượt ride cap 14; chay 19/27; dinner 48/51 (94.1%).", "",
              "| Suite | Biến thể | n | Repeat/ngày | Ngày vượt ride cap | Chay/tagged | Dinner | Gate pass |", "|---|---|---:|---:|---:|---:|---:|---:|"]
    by_id_v1, by_id_e4 = {r["id"]: r for r in v1}, {r["id"]: r for r in e4}
    for suite, ids in (("heldout", {r["id"] for r in v1 if r["id"].startswith("gv2-")}),
                       ("gold", {r["id"] for r in v1 if not r["id"].startswith("gv2-")})):
        for variant, mapping in (("v1", by_id_v1), ("e4", by_id_e4)):
            selected = [mapping[rid] for rid in sorted(ids)]
            m = metrics(selected, by_id)
            lines.append(f"| {suite} | {variant} | {m['n']} | {m['repeat_per_day']} | {m['ride_cap_days']} | {m['vegetarian']} | {m['dinner']} | {m['gate_pass']:.1%} |")
    lines += ["", f"Plans differ: {pair_count}; blind sheets: `{JUDGE}`. 2 swapped passes, integer pair headings, chunks of about 8; Claude has not judged them.", "",
              "Raw API checks and parity: `C:/Users/ADMIN/Documents/code/davel_distill_data/eval/e4_default_checks_20261201/`. API Part 3 reference (stopped at 199/289 v1) was retained at `heldout_v1.jsonl`; it is not used in the script-path metric table.", "",
              "| Chunk | Pairs | Global IDs |", "|---|---:|---|"]
    lines += [f"| {c['name']} | {c['pairs']} | {c['global_start']}–{c['global_end']} |" for c in chunks]
    REPORT.write_text("\n".join(lines) + "\n", encoding="utf-8")


def main() -> None:
    from BE.common import load_pois

    os.chdir(ROOT)
    records = prepare_input()
    print(f"Prepared {len(records)} records", flush=True)
    # eval_objective's initializer sets the active objective, one CP-SAT worker,
    # and each pool is deliberately capped at two solver processes.
    run_eval("v1", V1_OUT, SCRIPT_INPUT)
    run_eval(str(E4), E4_OUT, SCRIPT_INPUT)
    v1, e4 = load_rows(V1_OUT), load_rows(E4_OUT)
    if len(v1) != 289 or len(e4) != 289:
        raise ValueError(f"Incomplete output rows: v1={len(v1)}, e4={len(e4)}")
    v1_by_id, e4_by_id = {r["id"]: r for r in v1}, {r["id"]: r for r in e4}
    if v1_by_id.keys() != e4_by_id.keys():
        raise ValueError("v1/E4 output IDs do not match")
    pairs = [make_pair(v1_by_id[rid], e4_by_id[rid]) for rid in sorted(v1_by_id)
             if plan_differ(v1_by_id[rid], e4_by_id[rid])]
    chunks = render_pairs(pairs, JUDGE)
    pois = load_pois(str(ROOT / "BE/data/snapshots/danang-v2"))
    by_id = {p["poi_id"]: p for p in pois}
    report(v1, e4, chunks, len(pairs), by_id)
    print(json.dumps({"v1": len(v1), "e4": len(e4), "differing_pairs": len(pairs),
                      "chunks": len(chunks), "judge_folder": str(JUDGE)}, ensure_ascii=True), flush=True)


if __name__ == "__main__":
    main()
