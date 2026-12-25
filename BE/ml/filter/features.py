"""Shared feature extraction for learned candidate filtering."""
from __future__ import annotations

from collections import Counter

from BE.app.services import retrieval
from BE.app.services.soft_rules import poi_category
from BE.common import to_min

FEATURES = [
    "pos", "pos_frac", "rank_score", "n_cand", "start_min", "window_min", "budget_m",
    "travelers", "open_overlap_min", "open_overlap_frac", "dwell_p50", "dwell_frac",
    "prize_prior", "signature", "guide_mentions", "is_must", "wish_hits", "n_activities",
    "category", "role", "zone", "price_tier", "time_profile", "pace", "spending",
    "outdoor_bias", "min_to_must", "same_zone_as_must", "min_to_top1", "cat_rank",
    "cat_count_top50",
]
CATEGORICAL = ["category", "role", "zone", "price_tier", "time_profile"]


def build_vocab(pois: list[dict]) -> dict[str, list[str]]:
    fields = {
        "category": lambda p: poi_category(p),
        "role": lambda p: p.get("role"),
        "zone": lambda p: p.get("zone"),
        "price_tier": lambda p: (p.get("price") or {}).get("tier"),
        "time_profile": lambda p: p.get("time_profile"),
    }
    return {name: sorted({str(value(p)) for p in pois}) for name, value in fields.items()}


def _code(vocab: dict, name: str, value) -> int:
    items = vocab[name]
    value = str(value)
    return items.index(value) if value in items else len(items)


def _overlap(poi: dict, start: int, end: int) -> int:
    total = 0
    for span in (poi.get("hours") or {}).get("open") or []:
        try:
            a, b = (to_min(x) for x in str(span).split("-"))
        except (ValueError, TypeError):
            continue
        if b <= a:
            b += 1440
        total += max(0, min(b, end) - max(a, start))
    return total


def _minutes(cells: dict, a: str, b: str) -> float | None:
    cell = cells.get(f"{a}->{b}")
    if isinstance(cell, dict):
        value = cell.get("minutes")
        return float(value) if value is not None else None
    return float(cell) if isinstance(cell, (int, float)) else None


def rows(trip: dict, profile: dict | None, ranked: list, pois_by_id: dict,
         cells: dict, vocab: dict) -> tuple[list[str], list[list[float]]]:
    pairs = [(r["poi_id"], float(r.get("score") or 0.0)) if isinstance(r, dict)
             else (r[0], float(r[1] or 0.0)) for r in ranked]
    pairs = [(pid, score) for pid, score in pairs if pid in pois_by_id]
    profile = profile or {}
    n = len(pairs)
    start = to_min(trip.get("start_time", "07:00"))
    end = to_min(trip.get("end_time", "18:00"))
    window = max(1, end - start)
    activities = list(trip.get("activities") or [])
    must = [pid for pid in trip.get("must_visit") or [] if pid in pois_by_id]
    must_zones = {pois_by_id[pid].get("zone") for pid in must}
    top1 = pairs[0][0] if pairs else None
    cat_seen: Counter = Counter()
    top50 = Counter(poi_category(pois_by_id[pid]) for pid, _ in pairs[:50])
    ids, matrix = [], []
    for pos, (pid, score) in enumerate(pairs):
        poi = pois_by_id[pid]
        cat = poi_category(poi)
        cat_seen[cat] += 1
        pop = poi.get("popularity") or {}
        dwell = (poi.get("dwell") or {}).get("p50") or 0
        overlap = _overlap(poi, start, end)
        to_must = [m for m in (_minutes(cells, pid, other) for other in must if other != pid)
                   if m is not None]
        to_top1 = _minutes(cells, top1, pid) if top1 and top1 != pid else 0.0
        matrix.append([
            pos, pos / max(1, n), score, n, start, window,
            (trip.get("budget") or 0) / 1e6, trip.get("travelers") or 1,
            overlap, overlap / window, dwell, dwell / window,
            pop.get("prize_prior") if pop.get("prize_prior") is not None else -1.0,
            int(bool(pop.get("signature"))), pop.get("guide_mentions") or 0,
            int(pid in must), sum(retrieval.poi_fits_wish(poi, act) for act in activities),
            len(activities), _code(vocab, "category", cat),
            _code(vocab, "role", poi.get("role")), _code(vocab, "zone", poi.get("zone")),
            _code(vocab, "price_tier", (poi.get("price") or {}).get("tier")),
            _code(vocab, "time_profile", poi.get("time_profile")),
            profile.get("pace") or 2, profile.get("spending_level") or 2,
            float(profile.get("outdoor_bias") or 0.0), min(to_must) if to_must else -1.0,
            int(poi.get("zone") in must_zones) if must else -1,
            to_top1 if to_top1 is not None else -1.0,
            cat_seen[cat], top50.get(cat, 0),
        ])
        ids.append(pid)
    return ids, matrix
