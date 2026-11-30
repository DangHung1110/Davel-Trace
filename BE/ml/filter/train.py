"""Train/evaluate the learned filter on v2 or E4 teacher JSONL."""
from __future__ import annotations

import argparse
import glob
import hashlib
import json
import os
from pathlib import Path

import numpy as np

from BE.common import load_matrix_cells, load_pois
from BE.ml.filter import features

SNAPSHOT = os.path.join("BE", "data", "snapshots", "danang-v2")
KS = (30, 40, 60, 80)
SPLIT_SEED = 20261201


def is_test(request_id: str, seed: int = SPLIT_SEED) -> bool:
    digest = hashlib.sha256(f"{seed}:{request_id}".encode()).digest()
    return int.from_bytes(digest[:8], "big") % 5 == 0


def load(data_dir: str, gen: str | None) -> list[dict]:
    records = {}
    for path in glob.glob(os.path.join(data_dir, "**", "teacher_*.jsonl"), recursive=True):
        with open(path, encoding="utf-8") as stream:
            for line in stream:
                try:
                    row = json.loads(line)
                except json.JSONDecodeError:
                    continue
                if (row.get("id") and row.get("solution") and "error" not in row
                        and (gen is None or row.get("gen") == gen)):
                    records[row["id"]] = row
    return sorted(records.values(), key=lambda row: row["id"])


def matrix(records: list[dict], pois_by_id: dict, cells: dict, vocab: dict):
    all_x, all_y, groups = [], [], []
    for record in records:
        trip = {**record["trip"], "profile": record.get("profile")}
        ids, rows = features.rows(trip, record.get("profile"), record["ranked"],
                                  pois_by_id, cells, vocab)
        solution = {stop[0] for stop in record["solution"]}
        all_x.extend(rows)
        all_y.extend(int(pid in solution) for pid in ids)
        groups.append((record, ids, len(rows)))
    return np.asarray(all_x, dtype=np.float32), np.asarray(all_y, dtype=np.int8), groups


def recall(groups, probabilities, k: int) -> float:
    offset = hits = total = 0
    for record, ids, count in groups:
        scores = probabilities[offset:offset + count]
        offset += count
        chosen = {ids[index] for index in np.argsort(-scores)[:k]}
        chosen.update(record["trip"].get("must_visit") or [])
        solution = {stop[0] for stop in record["solution"]}
        hits += len(solution & chosen)
        total += len(solution)
    return hits / total if total else 0.0


def baseline_recall(groups, model_dir: str, pois_by_id: dict, cells: dict,
                    all_pois: list[dict]) -> dict[int, float] | None:
    model_path = Path(model_dir) / "model.txt"
    meta_path = Path(model_dir) / "meta.json"
    if not model_path.exists() or not meta_path.exists():
        return None
    import lightgbm as lgb
    model = lgb.Booster(model_file=str(model_path))
    meta = json.loads(meta_path.read_text(encoding="utf-8"))
    out = {k: [0, 0] for k in KS}
    for record, _ids, _count in groups:
        trip = {**record["trip"], "profile": record.get("profile")}
        ids, rows = features.rows(trip, record.get("profile"), record["ranked"],
                                  pois_by_id, cells, meta["vocab"])
        scores = model.predict(np.asarray(rows, dtype=np.float32)) if rows else []
        chosen_order = sorted(range(len(ids)), key=lambda i: (-scores[i], ids[i]))
        solution = {stop[0] for stop in record["solution"]}
        must = set(record["trip"].get("must_visit") or [])
        for k in KS:
            selected = {ids[i] for i in chosen_order[:k]} | must
            out[k][0] += len(solution & selected)
            out[k][1] += len(solution)
    return {k: (hit / total if total else 0.0) for k, (hit, total) in out.items()}


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--data", required=True)
    parser.add_argument("--out", required=True)
    parser.add_argument("--gen", default="v3")
    parser.add_argument("--snapshot", default=SNAPSHOT)
    parser.add_argument("--seed", type=int, default=SPLIT_SEED)
    parser.add_argument("--baseline-model", help="optional previous model folder")
    args = parser.parse_args()
    import lightgbm as lgb

    records = load(args.data, args.gen)
    if not records:
        raise SystemExit("no planned teacher records found")
    train = [row for row in records if not is_test(row["id"], args.seed)]
    test = [row for row in records if is_test(row["id"], args.seed)]
    pois = load_pois(args.snapshot)
    by_id = {poi["poi_id"]: poi for poi in pois}
    cells = load_matrix_cells(args.snapshot)
    vocab = features.build_vocab(pois)
    x_train, y_train, _ = matrix(train, by_id, cells, vocab)
    if not len(x_train) or len(set(y_train)) < 2:
        raise SystemExit("training split does not contain both label classes")
    positives = max(1, int(y_train.sum()))
    model = lgb.LGBMClassifier(
        n_estimators=500, learning_rate=0.05, num_leaves=63,
        min_child_samples=20, subsample=0.8, subsample_freq=1,
        colsample_bytree=0.8,
        scale_pos_weight=((len(y_train) - positives) / positives) ** 0.5,
        random_state=args.seed, deterministic=True, force_col_wise=True, verbosity=-1,
    )
    cat_indices = [features.FEATURES.index(name) for name in features.CATEGORICAL]
    model.fit(x_train, y_train, feature_name=features.FEATURES,
              categorical_feature=cat_indices)
    x_test, _y_test, groups = matrix(test, by_id, cells, vocab)
    probabilities = model.predict_proba(x_test)[:, 1] if len(x_test) else np.array([])
    learned = {k: recall(groups, probabilities, k) for k in KS}
    hand = {k: None for k in KS}
    # The E4 pilot stores the exact hand-cap pool at K=40; other K values need
    # rerunning the planner with that cap and are intentionally not guessed here.
    hand_hits = hand_total = 0
    for record, _ids, _count in groups:
        solution = {stop[0] for stop in record["solution"]}
        picked = set(record.get("pool") or [])
        hand_hits += len(solution & picked)
        hand_total += len(solution)
    if hand_total:
        hand[40] = hand_hits / hand_total
    old = (baseline_recall(groups, args.baseline_model, by_id, cells, pois)
           if args.baseline_model else None)
    report = {
        "dataset": args.gen, "planned_requests": len(records),
        "train_requests": len(train), "test_requests": len(test),
        "train_rows": int(len(y_train)), "train_positive_rows": positives,
        "seed": args.seed,
        "split": "sha256(seed:request_id) modulo 5 == 0 is test",
        "recall_at_k": {str(k): round(v, 4) for k, v in learned.items()},
        "hand_cap_recall_at_k": {str(k): (round(v, 4) if v is not None else None)
                                  for k, v in hand.items()},
        "baseline_model_recall_at_k": ({str(k): round(v, 4) for k, v in old.items()}
                                        if old is not None else None),
        "note": "Recall is over all ranked candidates with must-visits retained; hand cap is exact only at recorded K=40.",
    }
    os.makedirs(args.out, exist_ok=True)
    model.booster_.save_model(os.path.join(args.out, "model.txt"))
    meta = {"features": features.FEATURES, "categorical": features.CATEGORICAL,
            "vocab": vocab, "k": 40, "gen": args.gen, "seed": args.seed,
            "report": report}
    with open(os.path.join(args.out, "meta.json"), "w", encoding="utf-8") as stream:
        json.dump(meta, stream, ensure_ascii=False, indent=2)
    with open(os.path.join(args.out, "test_ids.json"), "w", encoding="utf-8") as stream:
        json.dump(sorted(row["id"] for row in test), stream, ensure_ascii=False, indent=2)
    print(json.dumps(report, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
