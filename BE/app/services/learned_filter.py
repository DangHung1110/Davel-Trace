"""Optional learned candidate selection. Disabled unless explicitly configured."""
from __future__ import annotations

import json
import os
from functools import lru_cache

from BE.ml.filter import features


def model_dir() -> str | None:
    return os.environ.get("DAVEL_LEARNED_FILTER", "").strip() or None


@lru_cache(maxsize=4)
def _load(path: str):
    import lightgbm as lgb
    model = lgb.Booster(model_file=os.path.join(path, "model.txt"))
    with open(os.path.join(path, "meta.json"), encoding="utf-8") as stream:
        meta = json.load(stream)
    if meta.get("features") != features.FEATURES:
        raise ValueError(f"learned filter feature schema mismatch: {path}")
    return model, meta


def select(candidates: list[dict], trip: dict, ranked: list, pois_by_id: dict,
           cells: dict, protected_ids: set[str], k: int) -> list[dict]:
    """Select top-K predictions while retaining the existing cap's protected set."""
    path = model_dir()
    if not path or len(candidates) <= k:
        return candidates
    booster, meta = _load(path)
    ids, rows = features.rows(trip, trip.get("profile"), ranked, pois_by_id,
                              cells, meta["vocab"])
    probabilities = dict(zip(ids, booster.predict(rows))) if rows else {}
    ordered = sorted((p["poi_id"] for p in candidates),
                     key=lambda pid: (-probabilities.get(pid, 0.0), pid))
    kept = set(protected_ids).intersection({p["poi_id"] for p in candidates})
    for pid in ordered:
        if len(kept) >= k:
            break
        kept.add(pid)
    return [p for p in candidates if p["poi_id"] in kept]
