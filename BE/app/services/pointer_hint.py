"""Optional NumPy/LightGBM sequence scores used only as advisory solver hints."""
from __future__ import annotations

import json
import os
from functools import lru_cache

import numpy as np

from BE.ml.pointer.features import FEATURES, FEATURE_SCHEMA, CANDIDATE_POLICY, candidate_group, numpy_forward


def model_dir() -> str | None:
    return os.environ.get("DAVEL_POINTER", "").strip() or None


@lru_cache(maxsize=2)
def _load(path: str):
    with open(os.path.join(path, "meta.json"), encoding="utf-8") as stream:
        meta = json.load(stream)
    if meta.get("feature_schema") != FEATURE_SCHEMA:
        raise ValueError(f"pointer requires feature_schema {FEATURE_SCHEMA}; retrain model: {path}")
    if meta.get("candidate_policy") != CANDIDATE_POLICY:
        raise ValueError(f"pointer requires candidate_policy {CANDIDATE_POLICY}; retrain model: {path}")
    if meta.get("features") != list(FEATURES) and tuple(meta.get("features", ())) != FEATURES:
        raise ValueError(f"pointer feature schema mismatch: {path}")
    if meta.get("model") == "b":
        with np.load(os.path.join(path, "model.npz")) as data:
            weights = {name: data[name].copy() for name in data.files}
        return "b", weights, meta
    import lightgbm as lgb
    return "a", lgb.Booster(model_file=os.path.join(path, "model.txt")), meta


def score_group(state: dict) -> list[float] | None:
    path = model_dir()
    if not path:
        return None
    kind, model, meta = _load(path)
    vocab = meta.get("category_vocab", {})
    rows = candidate_group(state, vocab)
    x = np.asarray(rows, dtype=np.float32)
    if kind == "a":
        scores = np.asarray(model.predict(x))
    else:
        scores = numpy_forward(x, model)
    if scores.shape != (len(rows),) or not np.isfinite(scores).all():
        raise ValueError("pointer returned invalid candidate scores")
    return [float(v) for v in scores]
