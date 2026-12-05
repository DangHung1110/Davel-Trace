"""Small shared feature schema for pointer-v1 training and NumPy inference."""
from __future__ import annotations

import numpy as np

FEATURES = (
    "category", "visit_min", "open_now", "minutes_until_close", "score",
    "leg_min", "arrival_min", "wait_min", "minutes_left", "fee", "is_must",
    "must_remaining", "same_zone", "zone_change", "restaurant", "meal_due",
    "visited_category_count", "day_progress", "pool_position",
    "budget_m", "travelers", "pace", "outdoor_bias",
    "precedence_satisfied", "end_token",
)
WIDTH = len(FEATURES)


def encode_candidate(poi: dict, *, category_id: int, score: float, leg_min: float,
                     arrival_min: int, clock: int, end_min: int, is_must: bool,
                     must_remaining: int, same_zone: bool, restaurant: bool,
                     meal_due: bool, category_count: int, progress: int,
                     pool_position: int, end_token: bool = False,
                     precedence_satisfied: bool = True, budget_m: float = 0.0,
                     travelers: int = 1, pace: int = 2,
                     outdoor_bias: float = 0.0) -> list[float]:
    windows = poi.get("windows") or [[poi.get("open_min", 0), poi.get("close_min", 1440)]]
    dwell_raw = poi.get("visit_min", 60)
    if isinstance(dwell_raw, dict):
        dwell_raw = dwell_raw.get("p50") or dwell_raw.get("p25") or 60
    dwell = int(dwell_raw or 60)
    opened = any(max(arrival_min, int(a)) + dwell <= min(int(b), end_min) for a, b in windows)
    close = max((int(b) for _, b in windows), default=0)
    fee_raw = poi.get("fee", 0)
    if isinstance(fee_raw, dict):
        fee_raw = fee_raw.get("vnd", fee_raw.get("amount", 0))
    return [float(category_id), dwell / 240, float(opened), max(0, close-arrival_min)/720,
            float(score), float(leg_min)/120, arrival_min/1440,
            max(0, arrival_min-clock)/360, max(0, end_min-arrival_min)/720,
            float(fee_raw or 0)/1_000_000, float(is_must), must_remaining/10,
            float(same_zone), float(not same_zone), float(restaurant), float(meal_due),
            category_count/5, progress/12, pool_position/40,
            budget_m/10, travelers/10, pace/3, float(outdoor_bias),
            float(precedence_satisfied), float(end_token)]


def numpy_forward(x: np.ndarray, weights: dict[str, np.ndarray]) -> np.ndarray:
    """NumPy implementation of the exported one-head encoder and pointer scorer."""
    x = np.asarray(x, dtype=np.float32)
    h = np.tanh(x @ weights["enc_w"] + weights["enc_b"])
    q, k, v = h @ weights["q_w"], h @ weights["k_w"], h @ weights["v_w"]
    attention = q @ np.swapaxes(k, -1, -2) / np.sqrt(h.shape[-1])
    attention -= attention.max(axis=-1, keepdims=True)
    attention = np.exp(attention)
    attention /= attention.sum(axis=-1, keepdims=True)
    context = attention @ v
    z = np.concatenate((h, context, x), axis=-1)
    return (np.tanh(z @ weights["score_w"] + weights["score_b"]) @ weights["out_w"]
            + weights["out_b"]).squeeze(-1)
