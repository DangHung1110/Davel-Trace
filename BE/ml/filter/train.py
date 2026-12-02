"""Train and evaluate the learned candidate filter on teacher JSONL."""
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
VALID_STATUSES = {"optimal", "feasible-timeout", "feasible"}


def _rows(data_dir: str, gen: str | None = None):
    for path in sorted(glob.glob(os.path.join(data_dir, "**", "teacher_*.jsonl"), recursive=True)):
        with open(path, encoding="utf-8") as stream:
            for line in stream:
                try:
                    row = json.loads(line)
                except json.JSONDecodeError:
                    continue
                if row.get("id") and row.get("trip") and row.get("ranked") \
                        and (gen is None or row.get("gen") == gen) \
                        and row.get("solution") and "error" not in row:
                    if row.get("day_solves") and len(row.get("days") or []) > 1:
                        for day in row["days"]:
                            matched = next((d for d in reversed(row["day_solves"])
                                            if d.get("solution") == day.get("solution")), None)
                            if matched and matched.get("solution") and matched.get("ranked"):
                                yield {**row, **matched}
                    else:
                        yield row


def _status(row: dict) -> str:
    status = row.get("solver_status")
    return "feasible-timeout" if status in {"feasible", "feasible-timeout"} else status


def label_weight(row: dict, timeout_weight: float = 0.5) -> float:
    return 1.0 if _status(row) == "optimal" else timeout_weight


def split_ids(data_dir: str, seed: int = SPLIT_SEED, test_fraction: float = 0.15,
              gen: str | None = None) -> set[str]:
    """Choose test IDs independently within each bucket; requests never split across sides."""
    buckets: dict[str, list[str]] = {}
    for row in _rows(data_dir, gen):
        if _status(row) in VALID_STATUSES:
            buckets.setdefault(row.get("coverage_bucket") or "unknown", []).append(row["id"])
    test = set()
    for bucket, ids in buckets.items():
        ranked = sorted(set(ids), key=lambda rid: hashlib.sha256(
            f"{seed}:{bucket}:{rid}".encode()).digest())
        n_test = max(1, round(len(ranked) * test_fraction)) if len(ranked) > 1 else 0
        test.update(ranked[:n_test])
    return test


def _feature_rows(row: dict, by_id: dict, cells: dict, vocab: dict):
    trip = {**(row.get("prepared_trip") or row["trip"]), "profile": row.get("profile")}
    return features.rows(trip, row.get("profile"), row["ranked"], by_id, cells, vocab)


def _rss_mb() -> float | None:
    try:
        import resource
        value = resource.getrusage(resource.RUSAGE_SELF).ru_maxrss
        return round(value / (1024 if os.name != "darwin" else 1024**2), 1)
    except ImportError:  # Windows
        try:
            import psutil
            return round(psutil.Process().memory_info().peak_wset / 1024**2, 1)
        except (ImportError, AttributeError):
            return None


def _recall(records: list[tuple[dict, list[str], int, int]], scores: np.ndarray, k: int) -> float | None:
    hits = total = 0
    for row, ids, count, offset in records:
        chosen = {ids[i] for i in np.argsort(-scores[offset:offset + count])[:k]}
        chosen.update((row.get("prepared_trip") or row["trip"]).get("must_visit") or [])
        truth = {stop[0] for stop in row["solution"]}
        hits += len(chosen & truth)
        total += len(truth)
    return hits / total if total else None


def _group_metrics(groups, scores):
    groups_by_status = {"optimal": [], "feasible-timeout": [], "all": []}
    groups_by_bucket: dict[str, list] = {}
    for group in groups:
        row = group[0]
        status = _status(row)
        groups_by_status["all"].append(group)
        if status == "optimal":
            groups_by_status["optimal"].append(group)
        else:
            groups_by_status["feasible-timeout"].append(group)
        groups_by_bucket.setdefault(row.get("coverage_bucket") or "unknown", []).append(group)
    out = {}
    for name, rows in [("optimal", groups_by_status["optimal"]),
                       ("feasible_timeout", groups_by_status["feasible-timeout"]),
                       ("all", groups_by_status["all"]), *sorted(groups_by_bucket.items())]:
        out[name] = {str(k): _recall(rows, scores, k) for k in KS}
    return out


def train(args) -> dict:
    import lightgbm as lgb

    test_ids = split_ids(args.data, args.seed, gen=args.gen)
    if not test_ids:
        raise SystemExit("no eligible planned teacher requests found")
    all_ids = {r["id"] for r in _rows(args.data, args.gen) if _status(r) in VALID_STATUSES}
    train_ids = all_ids - test_ids
    if not train_ids or not test_ids:
        raise SystemExit("request split produced an empty train or test set")

    pois = load_pois(args.snapshot)
    by_id = {p["poi_id"]: p for p in pois}
    cells = load_matrix_cells(args.snapshot)
    vocab = features.build_vocab(pois)
    # Per-request float32 arrays avoid retaining Python float lists for millions of rows.
    x_chunks, y_chunks, w_chunks = [], [], []
    trained_requests = 0
    trained_request_ids = set()
    for row in _rows(args.data, args.gen):
        if row["id"] not in train_ids or _status(row) not in VALID_STATUSES \
                or (_status(row) != "optimal" and args.timeout_weight == 0):
            continue
        ids, values = _feature_rows(row, by_id, cells, vocab)
        if not values:
            continue
        trained_requests += 1
        trained_request_ids.add(row["id"])
        x_chunks.append(np.asarray(values, dtype=np.float32))
        truth = {stop[0] for stop in row["solution"]}
        y_chunks.append(np.fromiter((int(pid in truth) for pid in ids), dtype=np.int8))
        weight = label_weight(row, args.timeout_weight)
        w_chunks.append(np.full(len(ids), weight, dtype=np.float32))
    if not x_chunks:
        raise SystemExit("training split contains no ranked candidates")
    x_train = np.concatenate(x_chunks)
    y_train = np.concatenate(y_chunks)
    sample_weight = np.concatenate(w_chunks)
    train_row_count, train_positive_count = len(y_train), int(y_train.sum())
    del x_chunks, y_chunks, w_chunks
    if len(set(y_train)) < 2:
        raise SystemExit("training split does not contain both label classes")

    model = lgb.LGBMClassifier(
        n_estimators=500, learning_rate=0.05, num_leaves=63,
        min_child_samples=20, subsample=0.8, subsample_freq=1,
        colsample_bytree=0.8, random_state=args.seed,
        deterministic=True, force_col_wise=True, verbosity=-1,
    )
    cat = [features.FEATURES.index(name) for name in features.CATEGORICAL]
    model.fit(x_train, y_train, sample_weight=sample_weight,
              feature_name=features.FEATURES, categorical_feature=cat)
    del x_train, y_train, sample_weight

    groups = []
    x_test_chunks = []
    test_offset = 0
    for row in _rows(args.data, args.gen):
        if row["id"] not in test_ids or _status(row) not in VALID_STATUSES:
            continue
        ids, values = _feature_rows(row, by_id, cells, vocab)
        if values:
            x_test_chunks.append(np.asarray(values, dtype=np.float32))
            groups.append((row, ids, len(ids), test_offset))
            test_offset += len(ids)
    x_test = np.concatenate(x_test_chunks) if x_test_chunks else np.empty((0, len(features.FEATURES)), dtype=np.float32)
    scores = model.predict_proba(x_test)[:, 1] if len(x_test) else np.array([], dtype=np.float32)
    metrics = _group_metrics(groups, scores)
    hand = {str(k): None for k in KS}
    hand_hits = hand_total = 0
    for row, _ids, _count, _offset in groups:
        truth = {stop[0] for stop in row["solution"]}
        picked = set(row.get("pool") or [])
        hand_hits += len(truth & picked)
        hand_total += len(truth)
    if hand_total:
        hand["40"] = hand_hits / hand_total

    baseline_metrics = {}
    for name, folder in args.baseline_model:
        path = Path(folder) / "model.txt"
        meta_path = Path(folder) / "meta.json"
        if not path.is_file() or not meta_path.is_file():
            continue
        baseline = lgb.Booster(model_file=str(path))
        meta = json.loads(meta_path.read_text(encoding="utf-8"))
        # Existing baseline models use the same candidate rows and feature schema.
        base_x = np.concatenate([np.asarray(_feature_rows(row, by_id, cells, meta["vocab"])[1], dtype=np.float32)
                                 for row, _, _, _ in groups])
        base_scores = baseline.predict(base_x)
        baseline_metrics[name] = _group_metrics(groups, base_scores)

    report = {
        "model": args.model_name, "dataset": args.gen, "timeout_weight": args.timeout_weight,
        "eligible_requests": len(all_ids),
        "train_requests": len(trained_request_ids), "train_day_examples": trained_requests, "test_requests": len(test_ids),
        "train_rows": train_row_count, "train_positive_rows": train_positive_count,
        "seed": args.seed,
        "split": "per coverage_bucket: sha256(seed:bucket:request_id), first ~15% test",
        "recall_at_k": metrics, "hand_cap_recall_at_k": hand,
        "baselines": baseline_metrics, "peak_rss_mb": _rss_mb(),
    }
    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    model.booster_.save_model(str(out / "model.txt"))
    meta = {"features": features.FEATURES, "categorical": features.CATEGORICAL,
            "vocab": vocab, "k": 40, "gen": args.gen, "seed": args.seed,
            "timeout_weight": args.timeout_weight, "report": report}
    (out / "meta.json").write_text(json.dumps(meta, ensure_ascii=False, indent=2), encoding="utf-8")
    (out / "metrics.json").write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    (out / "test_ids.json").write_text(json.dumps(sorted(test_ids), ensure_ascii=False, indent=2), encoding="utf-8")
    print(json.dumps(report, ensure_ascii=False, indent=2))
    return report


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--data", required=True, help="teacher JSONL folder (recursive)")
    parser.add_argument("--out", required=True)
    parser.add_argument("--gen", default="v4")
    parser.add_argument("--snapshot", default=SNAPSHOT)
    parser.add_argument("--seed", type=int, default=SPLIT_SEED)
    parser.add_argument("--timeout-weight", type=float, default=0.5)
    parser.add_argument("--model-name", default="filter_v4")
    parser.add_argument("--baseline-model", action="append", default=[], metavar="NAME=DIR")
    args = parser.parse_args()
    if not 0 <= args.timeout_weight <= 1:
        parser.error("--timeout-weight must be between 0 and 1")
    baseline_values = args.baseline_model
    args.baseline_model = []
    for value in baseline_values:
        if "=" not in value:
            parser.error("--baseline-model must be NAME=DIR")
        args.baseline_model.append(value.split("=", 1))
    train(args)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
