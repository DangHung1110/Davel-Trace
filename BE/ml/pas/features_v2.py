"""Shared PaS v2 group-context feature builder used by BOTH Kaggle export and runtime inference.

Keeps `BE/ml/pas/features.py` untouched so schema-1 model checksums remain intact.
"""
from __future__ import annotations

from collections import Counter
import numpy as np

from BE.ml.pas import features as F

POOL_CONTEXT_BASE = (
    "pos",
    "rank_score",
    "open_overlap_min",
    "open_overlap_frac",
    "dwell_p50",
    "dwell_frac",
    "prize_prior",
    "signature",
    "guide_mentions",
    "is_must",
    "wish_hits",
    "min_to_must",
    "same_zone_as_must",
    "min_to_top1",
    "cat_rank",
    "cat_count_top50",
    "fee_budget_ratio",
    "origin_minutes",
    "origin_same_zone",
    "meal_fit",
)

EXTRA_CONTEXT_NAMES = (
    "pool_size",
    "pool_must_count",
    "pool_cat_count",
    "pool_cat_rank_score",
    "pool_zone_count",
    "travel_nn1_min",
    "travel_nn3_mean",
    "travel_nn5_mean",
    "travel_pool_mean",
    "travel_top5_score_mean",
    "day_index",
    "day_frac",
)

FEATURES_V2 = (
    *F.FEATURES,
    *(f"pool_rank_{name}" for name in POOL_CONTEXT_BASE),
    *(f"pool_z_{name}" for name in POOL_CONTEXT_BASE),
    *EXTRA_CONTEXT_NAMES,
)
CATEGORICAL_V2 = F.CATEGORICAL
FEATURE_SCHEMA_V2 = 2


def _cell_minutes(cells, a: str, b: str) -> float | None:
    if a == b:
        return 0.0
    val = F.base._minutes(cells, a, b)
    return float(val) if val is not None else None


def _rank_pct(col: np.ndarray) -> np.ndarray:
    n = len(col)
    if n <= 1:
        return np.zeros(n, dtype=np.float32)
    order = np.argsort(col, kind="mergesort")
    ranks = np.empty(n, dtype=np.float32)
    ranks[order] = np.arange(n, dtype=np.float32) / float(n - 1)
    return ranks


def enrich_group_features(
    base_x: np.ndarray,
    ids: list[str],
    protected: set[str],
    by_id: dict,
    cells,
    *,
    day_index: int = 1,
    day_count: int = 1,
) -> np.ndarray:
    """Append within-pool ranks, z-scores, category/zone competition, and travel-graph context."""
    arr = np.asarray(base_x, dtype=np.float32)
    n = len(ids)
    if n == 0:
        return np.zeros((0, len(FEATURES_V2)), dtype=np.float32)

    idx_map = {name: i for i, name in enumerate(F.FEATURES)}
    rank_cols = []
    z_cols = []
    for name in POOL_CONTEXT_BASE:
        col = arr[:, idx_map[name]]
        rank_cols.append(_rank_pct(col))
        std = float(np.std(col))
        if std > 1e-6:
            z = np.clip((col - float(np.mean(col))) / std, -5.0, 5.0).astype(np.float32)
        else:
            z = np.zeros(n, dtype=np.float32)
        z_cols.append(z)

    cats = [F.base.poi_category(by_id[pid]) for pid in ids]
    zones = [str(by_id[pid].get("zone") or "") for pid in ids]
    cat_counts = Counter(cats)
    zone_counts = Counter(zones)
    rank_scores = arr[:, idx_map["rank_score"]]

    cat_groups: dict[str, list[int]] = {}
    for i, c in enumerate(cats):
        cat_groups.setdefault(c, []).append(i)
    cat_rank_score = np.zeros(n, dtype=np.float32)
    for idxs in cat_groups.values():
        idxs_sorted = sorted(idxs, key=lambda i: (-float(rank_scores[i]), i))
        for pos, i in enumerate(idxs_sorted):
            cat_rank_score[i] = float(pos)

    top5_idx = sorted(range(n), key=lambda i: (-float(rank_scores[i]), i))[: min(5, n)]
    top5_ids = [ids[i] for i in top5_idx]

    pool_must = float(sum(1 for pid in ids if pid in protected))
    day_frac = float(day_index) / float(max(1, day_count))
    extras = np.zeros((n, len(EXTRA_CONTEXT_NAMES)), dtype=np.float32)

    for i, pid in enumerate(ids):
        dists = []
        for j, other in enumerate(ids):
            if i == j:
                continue
            d = _cell_minutes(cells, pid, other)
            if d is not None:
                dists.append(d)
        dists.sort()
        nn1 = dists[0] if len(dists) >= 1 else -1.0
        nn3 = float(np.mean(dists[:3])) if dists else -1.0
        nn5 = float(np.mean(dists[:5])) if dists else -1.0
        pmean = float(np.mean(dists)) if dists else -1.0

        top5_d = []
        for tid in top5_ids:
            if tid == pid:
                continue
            d = _cell_minutes(cells, pid, tid)
            if d is not None:
                top5_d.append(d)
        top5_mean = float(np.mean(top5_d)) if top5_d else (0.0 if pid in top5_ids else -1.0)

        extras[i] = (
            float(n),
            pool_must,
            float(cat_counts[cats[i]]),
            cat_rank_score[i],
            float(zone_counts[zones[i]]),
            nn1,
            nn3,
            nn5,
            pmean,
            top5_mean,
            float(day_index),
            day_frac,
        )

    return np.concatenate(
        [arr, np.column_stack(rank_cols), np.column_stack(z_cols), extras],
        axis=1,
    ).astype(np.float32)


def rows_v2(
    trip: dict,
    profile: dict,
    ranked: list,
    selected_ids: list[str],
    by_id: dict,
    cells,
    vocab: dict,
    *,
    must_set: set[str] | None = None,
    day_index: int = 1,
    day_count: int | None = None,
) -> tuple[list[str], np.ndarray]:
    """Single source of truth for schema-2 (88-feature) PaS rows in both export and runtime."""
    norm_trip = F.normalized_trip(trip, by_id)
    protected = set(norm_trip.get("must_visit") or []) | set(must_set or ())
    ids, base_x = F.rows(norm_trip, profile, ranked, selected_ids, by_id, cells, vocab)
    if not ids:
        return [], np.zeros((0, len(FEATURES_V2)), dtype=np.float32)
    eff_days = max(1, int(day_count if day_count is not None else (norm_trip.get("days") or 1)))
    x_v2 = enrich_group_features(
        np.asarray(base_x, dtype=np.float32),
        ids,
        protected,
        by_id,
        cells,
        day_index=int(day_index),
        day_count=eff_days,
    )
    return ids, x_v2
