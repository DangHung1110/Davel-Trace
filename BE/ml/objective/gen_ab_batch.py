"""Generate one on-policy v1 vs v2_candidate_b preference pair per request.

python gen_ab_batch.py <repo> <teacher_data> <test_ids.json> <out_dir> <exclude_manifest>...
"""
import hashlib
import json
import multiprocessing as mp
import os
from pathlib import Path
import sys
import time

sys.path.insert(0, str(Path(__file__).resolve().parents[3]))
from BE.app.services import objective
from BE.ml.objective import gen_pairs as gen
from BE.ml.objective.pool_pairs import request_split
from reports.objective_v1.scripts import eval_objective as ev


def init(repo, folder):
    ev.init(repo, "v1:balanced", folder)


def run_one(job):
    rec, candidate_path, provenance = job
    previous = os.environ.get("DAVEL_OBJECTIVE")
    try:
        os.environ["DAVEL_OBJECTIVE"] = "v1"
        trip, a = gen.solve_plan(rec)
        os.environ["DAVEL_OBJECTIVE"] = candidate_path
        _, b = gen.solve_plan(rec)
    finally:
        if previous is None:
            os.environ.pop("DAVEL_OBJECTIVE", None)
        else:
            os.environ["DAVEL_OBJECTIVE"] = previous
    aa, bb = gen.audit_plan(a), gen.audit_plan(b)
    valid = lambda x: (x["has_plan"] and x["gate_passed"]
                       and abs(x["raw_error"]) <= gen.RAW_TOLERANCE
                       and x["final_j"] >= x["raw_j"] - 1e-6)
    sig = lambda p: [(x.get("poi_id"), x.get("start"), x.get("end"))
                     for x in p.get("activities") or []]
    changed = valid(aa) and valid(bb) and sig(a) != sig(b)
    audit = {"id": rec["id"], "split": request_split(rec["id"]),
             "status": "kept" if changed else "filtered", "A": aa, "B": bb}
    if not changed:
        return audit, None
    pair = {"schema_version": gen.SCHEMA_VERSION, "id": rec["id"],
            "pair_id": f"{rec['id']}:v1-v2_candidate_b", "split": audit["split"],
            "trip": trip, "context": {**provenance,
                "weather": "offline_prior_no_forecast", "generation_mode": "ab",
                "candidate": "v2_candidate_b"},
            "A": gen.view(a), "B": gen.view(b),
            "fA": aa["final_features"], "fB": bb["final_features"],
            "delta_j_v1": objective.objective_value(
                aa["final_features"], objective.build_spec(trip, w=objective.weights("v1"),
                                                           profile="balanced"))
                - objective.objective_value(
                    bb["final_features"], objective.build_spec(
                        trip, w=objective.weights("v1"), profile="balanced")),
            "delta_j_candidate": objective.objective_value(
                aa["final_features"], objective.build_spec(trip, w=objective.weights("v2_candidate_b"),
                                                           profile="balanced"))
                - objective.objective_value(
                    bb["final_features"], objective.build_spec(
                        trip, w=objective.weights("v2_candidate_b"), profile="balanced"))}
    return audit, pair


def main():
    args = sys.argv[1:]
    repo, data, test_ids, out = map(os.path.abspath, args[:4])
    exclude_paths = []
    i = 4
    while i < len(args):
        if args[i] != "--exclude-manifest" or i + 1 >= len(args):
            raise ValueError("Use repeated --exclude-manifest <path>")
        exclude_paths.append(Path(args[i + 1]).resolve())
        i += 2
    if len(exclude_paths) == 0:
        raise ValueError("Pass all earlier batch manifests with --exclude-manifest paths")
    folder = Path(out)
    if folder.exists():
        raise FileExistsError(f"Refusing existing batch folder: {folder}")
    test = set(json.loads(Path(test_ids).read_text(encoding="utf-8")))
    gold = json.loads((Path(repo) / "BE/eval/gold/gold_v2.json").read_text(encoding="utf-8"))
    gold_ids = {x["query_id"] for x in gold["suite_v2"]}
    previous_ids, exclude_hashes = set(), {}
    for path in exclude_paths:
        meta = json.loads(path.read_text(encoding="utf-8"))
        ids = meta.get("request_ids", [])
        if not ids:
            raise ValueError(f"Exclusion manifest has no request_ids: {path}")
        previous_ids.update(ids)
        exclude_hashes[str(path)] = gen.file_hash(path)
    pilots, pilot_paths = __import__("BE.ml.objective.pool_pairs", fromlist=["pilot_ids"]).pilot_ids(data)
    excluded = test | gold_ids | previous_ids | pilots
    eligible = [r for r in gen.records(data, test_ids, 10**9) if r["id"] not in excluded]
    todo = eligible[:80]
    if len(todo) != 80:
        raise ValueError(f"Need 80 fresh requests, found {len(todo)}")
    workers = 2
    candidate_path = str((Path(repo) / "BE/app/services/objective_weights/v2_candidate_b.json").resolve())
    meta = gen.manifest(repo, data, test_ids, todo, workers)
    meta.update(mode="ab", purpose="preference_batch_on_policy_ab", batch_name="batch3_ab",
                candidate_weights_path=candidate_path,
                candidate_weights_sha256=gen.file_hash(candidate_path),
                splits={r["id"]: request_split(r["id"]) for r in todo},
                excluded_test_ids=sorted(test), excluded_gold_ids=sorted(gold_ids),
                excluded_pilot_ids=sorted(pilots), excluded_previous_request_ids=sorted(previous_ids),
                excluded_manifests=exclude_hashes,
                pilot_manifest_hashes={str(p): gen.file_hash(p) for p in pilot_paths},
                pair_policy="one v1 (A) vs v2_candidate_b (B) pair/request; both gate pass; plans differ")
    meta["hashes"][candidate_path] = gen.file_hash(candidate_path)
    meta["dataset_sha256"] = hashlib.sha256(json.dumps(meta, sort_keys=True).encode()).hexdigest()
    folder.mkdir(parents=True)
    provenance = {k: meta[k] for k in ("feature_schema", "a2_rule", "baseline_weights_sha256", "dataset_sha256")}
    audits, pairs = [], []
    started = time.monotonic()
    with mp.get_context("spawn").Pool(workers, initializer=init, initargs=(repo, str(folder))) as pool:
        jobs = [(r, candidate_path, provenance) for r in todo]
        for i, (audit, pair) in enumerate(pool.imap(run_one, jobs), 1):
            audits.append(audit)
            if pair:
                pairs.append(pair)
            print(f"[{i}/80] {audit['id']}: {audit['status']}", flush=True)
    pair_path = folder / "pairs.jsonl"
    pair_path.write_text("".join(json.dumps(p, ensure_ascii=False) + "\n" for p in pairs), encoding="utf-8")
    audit_path = folder / "pairs.jsonl.audit.jsonl"
    audit_path.write_text("".join(json.dumps(a, ensure_ascii=False) + "\n" for a in audits), encoding="utf-8")
    from BE.ml.objective.render_pairs import render
    (folder / "keys").mkdir()
    (folder / "audit").mkdir()
    chunks = []
    for start in range(0, len(pairs), 50):
        name = f"chunk{start // 50 + 1:02}"
        sheet = folder / f"{name}.md"
        render(pairs[start:start + 50], sheet, seed=42 + start)
        Path(str(sheet) + ".key.json").replace(folder / "keys" / f"{name}.md.key.json")
        sheet.replace(folder / "audit" / f"{name}.md")
        chunks.append({"name": name, "global_pair_start": start + 1,
                       "pairs": min(50, len(pairs) - start)})
    (folder / "chunks.json").write_text(json.dumps(chunks, indent=2), encoding="utf-8")
    meta.update(complete=True, pairs=len(pairs), pairs_per_split={
        split: sum(p["split"] == split for p in pairs) for split in ("train", "validation", "test")},
        pairs_sha256=gen.file_hash(pair_path), audit_sha256=gen.file_hash(audit_path),
        elapsed_s=round(time.monotonic() - started, 3))
    (folder / "pairs.jsonl.manifest.json").write_text(json.dumps(meta, indent=2), encoding="utf-8")
    (folder / "README.md").write_text(
        "# Batch 3 on-policy A/B pairs\n\nA=v1; B=v2_candidate_b. 80 fresh requests were sampled after excluding test, gold, pilots, and prior batch IDs. Only differing plans that both pass the hard gate are kept. Sheets are rendered in independent two-pass chunks of at most 50; keys are in keys/. This batch is unjudged.\n",
        encoding="utf-8")
    print(json.dumps({"requests": len(todo), "pairs": len(pairs),
                      "pairs_per_split": meta["pairs_per_split"], "folder": str(folder)}, indent=2))


if __name__ == "__main__":
    main()
