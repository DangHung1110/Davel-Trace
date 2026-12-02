"""Optional NumPy/LightGBM sequence scores used only as advisory solver hints."""
from __future__ import annotations

import json
import os
from functools import lru_cache

import numpy as np

from BE.ml.pointer.features import FEATURES, encode_candidate, numpy_forward


def model_dir() -> str | None:
    return os.environ.get("DAVEL_POINTER", "").strip() or None


@lru_cache(maxsize=2)
def _load(path: str):
    with open(os.path.join(path, "meta.json"), encoding="utf-8") as stream:
        meta = json.load(stream)
    if meta.get("features") != list(FEATURES) and tuple(meta.get("features", ())) != FEATURES:
        raise ValueError(f"pointer feature schema mismatch: {path}")
    if meta.get("model") == "b":
        with np.load(os.path.join(path, "model.npz")) as data:
            weights = {name: data[name].copy() for name in data.files}
        return "b", weights, meta
    import lightgbm as lgb
    return "a", lgb.Booster(model_file=os.path.join(path, "model.txt")), meta


def score_group(items: list[tuple[object, dict]]) -> list[float] | None:
    path = model_dir()
    if not path:
        return None
    kind, model, meta = _load(path)
    vocab = meta.get("category_vocab", {})
    rows = []
    for poi, ctx in items:
        cat = str(getattr(poi, "category", "") or "unknown")
        rows.append(encode_candidate({"visit_min": poi.visit_min, "open_min": poi.open_min,
                            "close_min": poi.close_min, "fee": poi.fee},
            category_id=vocab.get(cat, len(vocab)), score=float(poi.score), leg_min=ctx["leg"],
            arrival_min=ctx["arrival"], clock=ctx["clock"], end_min=ctx["end_min"],
            is_must=ctx["must"], must_remaining=ctx["must_remaining"],
            same_zone=ctx["same_zone"], restaurant=poi.restaurant,
            meal_due=(poi.restaurant and (11*60 <= ctx["clock"] < 14*60
                                          or 17*60 <= ctx["clock"] < 21*60)),
            category_count=ctx["category_count"], progress=ctx["progress"],
            pool_position=ctx["pool_position"],
            budget_m=ctx.get("budget_m", 0.0), travelers=ctx.get("travelers", 1),
            pace=ctx.get("pace", 2), outdoor_bias=ctx.get("outdoor_bias", 0.0),
            precedence_satisfied=not any(
                len(pair) == 2 and pair[1] == poi.poi_id
                and pair[0] in ctx.get("pool_ids", set())
                and pair[0] not in ctx.get("visited", set())
                for pair in ctx.get("precedence", []))))
    x = np.asarray(rows, dtype=np.float32)
    if kind == "a":
        return [float(v) for v in model.predict(x)]
    return [float(v) for v in numpy_forward(x, model)]


def score(poi, **context) -> float | None:
    scores = score_group([(poi, context)])
    return scores[0] if scores else None
