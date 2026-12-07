"""Render unjudged A/B filter sheets from the existing E2E evaluation outputs."""
from __future__ import annotations

import argparse
import json
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from BE.app.services import matrix, soft_rules
from BE.common import load_matrix_cells, load_pois, visit_fee
from BE.ml.objective.render_pairs import render


def rows(path: Path) -> dict[str, dict]:
    out = {}
    for line in path.read_text(encoding="utf-8").splitlines():
        if line.strip():
            row = json.loads(line)
            out[row["id"]] = row
    return out


def pair_view(record: dict, by_id: dict, travel: dict) -> dict:
    solution = record.get("solution") or []
    stops = []
    previous = None
    fees = ride = 0
    for poi_id, start, end in solution:
        poi = by_id.get(poi_id) or {}
        fee = visit_fee(poi) or 0
        leg = travel.get((previous, poi_id), 0) if previous else 0
        stops.append({"poi_id": poi_id, "start": start, "end": end,
                      "name": poi.get("name_vi") or poi.get("name") or poi_id,
                      "category": soft_rules.poi_category(poi),
                      "zone": poi.get("zone") or poi.get("zone_id") or "?",
                      "ride_min_from_prev": leg, "fee": fee})
        fees += fee
        ride += leg
        previous = poi_id
    return {"stops": stops, "rest": None,
            "totals": {"stops": len(stops), "fee_per_person_estimate": fees,
                       "ride_min_shown_legs": ride}}


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--a", type=Path, required=True)
    parser.add_argument("--b", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--snapshot", type=Path,
                        default=ROOT / "BE/data/snapshots/danang-v2")
    parser.add_argument("--chunk-size", type=int, default=8)
    args = parser.parse_args()
    a, b = rows(args.a), rows(args.b)
    if set(a) != set(b):
        raise SystemExit("A/B request IDs differ")
    cells = load_matrix_cells(str(args.snapshot))
    pois = load_pois(str(args.snapshot))
    by_id = {p["poi_id"]: p for p in pois}
    changed = []
    for request_id in sorted(a):
        ar, br = a[request_id], b[request_id]
        if ar.get("solution") == br.get("solution"):
            continue
        if ar.get("request") != br.get("request"):
            raise SystemExit(f"A/B request payload differs for {request_id}")
        ids = list(dict.fromkeys([s[0] for s in ar.get("solution") or []]
                                 + [s[0] for s in br.get("solution") or []]))
        travel = matrix.travel_minutes(cells, ids)
        changed.append({"id": request_id,
            "trip": {**ar["request"].get("trip", {}),
                     "profile": ar["request"].get("profile", {})},
            "A": pair_view(ar, by_id, travel), "B": pair_view(br, by_id, travel)})
    if not changed:
        raise SystemExit("No differing pairs")
    if args.out.exists() and any(args.out.iterdir()):
        raise SystemExit(f"Refusing to overwrite non-empty output: {args.out}")
    args.out.mkdir(parents=True, exist_ok=True)
    keys_dir = args.out / "keys"
    keys_dir.mkdir(exist_ok=True)
    chunks = []
    for offset in range(0, len(changed), args.chunk_size):
        batch = changed[offset:offset + args.chunk_size]
        number = offset // args.chunk_size + 1
        name = f"chunk{number:02d}"
        sheet = args.out / f"{name}.md"
        render(batch, str(sheet), seed=42 + offset)
        Path(str(sheet) + ".key.json").replace(keys_dir / f"{name}.md.key.json")
        chunks.append({"name": name, "global_pair_start": offset + 1,
                       "pairs": len(batch), "ids": [item["id"] for item in batch]})
    (args.out / "chunks.json").write_text(json.dumps(chunks, ensure_ascii=False, indent=2) + "\n",
                                          encoding="utf-8")
    (args.out / "README.md").write_text(
        "Unjudged filter v3 E4-pilot vs hand-cap sheets. `base` = A (hand-cap); `perturbed` = B (filter_v3_e4pilot). Each chunk has `chunkNN.pass1.md` and `chunkNN.pass2.md`; keys are in `keys/chunkNN.md.key.json`.\n\n"
        "Judge invocation: `bash .claude_tasks/judge_all.sh <judge_dir>`. Tally helper: `python -c \"from reports.objective_v1.scripts.summarize_v2_candidate_e import blind_d2_losses; print(blind_d2_losses(r'<judge_dir>'))\"`. `base` = A (hand-cap), `perturbed` = B (filter v3). The helper maps `[\"P<pair>-<pass>\"][\"left\"]` through `keys/chunkNN.md.key.json`; only two agreeing non-tie passes count. Do not use keys while judging.\n",
        encoding="utf-8")
    print(json.dumps({"pairs": len(changed), "identical": len(a) - len(changed),
                      "chunks": chunks, "out": str(args.out)}, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
