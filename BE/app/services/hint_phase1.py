"""Predict-and-Search (PaS) zero-variable trust region for CP-SAT.

On by default (v5 model). Disable with ``DAVEL_PAS_MODE=off`` (or empty).
Env vars:
- ``DAVEL_PAS_MODE``: unset or ``"model"`` enables; ``off``/``0``/``false``/empty disables.
- ``DAVEL_PAS_MODEL``: path to schema-2/3 LightGBM model directory (default:
  ``BE/ml/pas/models/v5_lgbm``).
- ``DAVEL_PAS_M``: number of lowest-probability eligible POIs placed in ``S0``
  (default ``28``).
- ``DAVEL_PAS_DELTA``: trust-region relaxation ``sum(visit[i] for i in S0) <= delta``
  (default ``1``).
- ``DAVEL_PAS_MIN_ELIGIBLE``: skip the region below this non-protected pool size
  (default ``38``, from the training distribution).
- ``DAVEL_PAS_MEAL_KEEP``: keep this many highest-scored eligible restaurants
  outside S0 (default ``3``; ``0`` restores the previous region).
- ``DAVEL_PAS_APP``: PaS for new plans made in the app (fast budget). Unset means
  on; ``off``/``0``/``false``/empty turns it off there only. Replans never use PaS.
"""
from __future__ import annotations

from collections import deque
from contextlib import contextmanager
from contextvars import ContextVar
from functools import lru_cache
import hashlib
import json
import logging
import math
import os
from pathlib import Path

DEFAULT_MODEL_DIR = Path(__file__).resolve().parents[2] / "ml" / "pas" / "models" / "v5_lgbm"
DEFAULT_M = 28
DEFAULT_DELTA = 1
DEFAULT_MIN_ELIGIBLE = 38
DEFAULT_MEAL_KEEP = 3

_disabled: ContextVar[bool] = ContextVar("pas_disabled", default=False)
_api_main: ContextVar[tuple[float, float] | None] = ContextVar("pas_api_main", default=None)

_scope: ContextVar[dict | None] = ContextVar("hint_phase1_scope", default=None)
_events: deque[dict] = deque(maxlen=1000)  # bounded: the API process is long-lived
_log = logging.getLogger(__name__)


_OFF = ("", "off", "0", "false", "none")


def active_mode() -> str:
    """Active PaS mode, ``""`` when off. Unset means on (``"model"``)."""
    raw = os.environ.get("DAVEL_PAS_MODE")
    if raw is None:
        return "model"
    raw = raw.strip()
    return "" if raw.lower() in _OFF else raw


def enabled() -> bool:
    return bool(active_mode())


def app_enabled() -> bool:
    """PaS for the app's fast plan path. Unset means on; the plain API ignores it."""
    raw = os.environ.get("DAVEL_PAS_APP")
    return raw is None or raw.strip().lower() not in _OFF


def is_disabled() -> bool:
    return _disabled.get()


@contextmanager
def disabled():
    """Replan isolation, including callers with an existing PaS context."""
    token = _disabled.set(True)
    try:
        yield
    finally:
        _disabled.reset(token)


@contextmanager
def api_search(normal_det: float, *, allowed: bool = True):
    """Enter inside each profile thread; never change process environment."""
    disabled_token = _disabled.set(is_disabled() or not allowed)
    budget = None
    if not is_disabled() and active_mode() == "model":
        try:
            target = float(os.environ.get("DAVEL_PAS_DET") or 3.0)
            if not math.isfinite(target) or target <= 0:
                raise ValueError("DAVEL_PAS_DET must be finite and positive")
            budget = (normal_det, target)
        except ValueError as exc:
            _log.warning("PaS API budget skipped: %s", exc)
    token = _api_main.set(budget)
    try:
        yield
    finally:
        _api_main.reset(token)
        _disabled.reset(disabled_token)


def api_budget(event: dict, fallback: float | None, spec) -> float | None:
    """Resolve after scoring/region success; diagnostics/offline keep their budget."""
    from BE.app.services.objective import search_budget
    budget = _api_main.get()
    actual = fallback
    if budget is not None and fallback is not None and event.get("applied"):
        normal, target = budget
        if math.isclose(fallback, search_budget(normal, spec), rel_tol=1e-12):
            actual = search_budget(target, spec)
    event["det_limit"] = actual
    event["nominal_det"] = (None if actual is None else actual / search_budget(1.0, spec))
    return actual


def has_context() -> bool:
    return _scope.get() is not None


@contextmanager
def context(request_id, trip, ranked, by_id, cells, root_trip=None, profile=None, plan_type=None):
    day = int(trip.get("day_offset") or 0) + 1
    token = _scope.set(
        dict(
            request_id=request_id,
            day=day,
            trip=root_trip or trip,
            ranked=ranked,
            by_id=by_id,
            cells=cells,
            profile=profile or trip.get("profile") or {},
            day_trip=trip,
            plan_type=plan_type,
        )
    )
    try:
        yield
    finally:
        _scope.reset(token)


def reset() -> None:
    _events.clear()


def events() -> list[dict]:
    return [dict(e) for e in _events]


def add_region(model, visit, ids, must, zeros, delta: int) -> list[str]:
    chosen = [i for i, pid in enumerate(ids, 1) if pid in zeros and pid not in must]
    model.Add(sum(visit[i] for i in chosen) <= delta)
    return [ids[i - 1] for i in chosen]


def _resolve_model_dir() -> str:
    raw = os.environ.get("DAVEL_PAS_MODEL", "").strip()
    return raw if raw else str(DEFAULT_MODEL_DIR)


@lru_cache(maxsize=4)
def _load(path: str):
    import lightgbm as lgb
    from BE.ml.pas.features_v2 import FEATURES_V2
    from BE.ml.pas.features_v3 import FEATURES_V3

    model_dir = Path(path)
    with (model_dir / "meta.json").open(encoding="utf-8") as stream:
        meta = json.load(stream)
    if meta.get("schema") not in (2, 3):
        raise ValueError(f"Unsupported PaS schema: {meta.get('schema')}")
    expected = FEATURES_V2 if meta['schema'] == 2 else FEATURES_V3
    if list(meta.get("features") or []) != list(expected):
        raise ValueError(f"PaS schema-{meta['schema']} feature list mismatch")
    kind = meta.get("model_kind")
    if kind not in ("lgbm_binary", "lgbm_lambdarank"):
        raise ValueError(f"Unsupported PaS schema-2 model_kind: {kind}")
    model_file = model_dir / "model.txt"
    if hashlib.sha256(model_file.read_bytes()).hexdigest() != meta["model_sha256"]:
        raise ValueError("PaS schema-2 model.txt checksum mismatch")
    return lgb.Booster(model_file=str(model_file)), meta


def _parse_delta() -> int:
    raw = os.environ.get("DAVEL_PAS_DELTA")
    if raw is None or not raw.strip():
        return DEFAULT_DELTA
    delta = int(raw.strip())
    if delta < 0:
        raise ValueError("DAVEL_PAS_DELTA must be >= 0")
    return delta


def _parse_m() -> int:
    raw = os.environ.get("DAVEL_PAS_M")
    if raw is None or not raw.strip():
        return DEFAULT_M
    m = int(raw.strip())
    if m < 0:
        raise ValueError("DAVEL_PAS_M must be >= 0")
    return m


def _score_ordered(scope: dict, trip: dict, ids: list[str], protected: set[str]):
    import numpy as np
    from BE.ml.pas.features_v2 import rows_v2

    predictor, meta = _load(_resolve_model_dir())
    schema = meta.get('schema')
    if schema not in (2, 3):
        raise ValueError(f'Unsupported PaS schema: {schema}')
    builder = rows_v2
    extra = {}
    if schema == 3:
        from BE.ml.pas.features_v3 import rows_v3
        builder = rows_v3
        extra = dict(plan_type=scope.get('plan_type'), day_trip=scope.get('day_trip'))
    day_idx = int(scope.get("day") or 1)
    day_cnt = max(int(trip.get("days") or 1), day_idx)
    candidates, x_v2 = builder(
        trip,
        scope["profile"],
        scope["ranked"],
        ids,
        scope["by_id"],
        scope["cells"],
        meta["vocab"],
        must_set=protected,
        day_index=day_idx,
        day_count=day_cnt,
        **extra,
    )
    scores = predictor.predict(np.asarray(x_v2, dtype=np.float32), num_threads=1)
    if not np.isfinite(scores).all() or len(scores) != len(candidates):
        raise ValueError("PaS invalid scores")
    pos = {pid: idx for idx, pid in enumerate(ids)}
    pairs = sorted(zip(scores, candidates), key=lambda v: (v[0], pos[v[1]]))
    return [pid for _, pid in pairs], meta


def _parse_min_eligible() -> int:
    raw = os.environ.get("DAVEL_PAS_MIN_ELIGIBLE")
    threshold = DEFAULT_MIN_ELIGIBLE if raw is None or not raw.strip() else int(raw)
    if threshold < 0:
        raise ValueError("DAVEL_PAS_MIN_ELIGIBLE must be >= 0")
    return threshold


def _parse_meal_keep() -> int:
    raw = os.environ.get("DAVEL_PAS_MEAL_KEEP")
    keep = DEFAULT_MEAL_KEEP if raw is None or not raw.strip() else int(raw)
    if keep < 0:
        raise ValueError("DAVEL_PAS_MEAL_KEEP must be >= 0")
    return keep


def apply(model, visit, ids, must, pois) -> dict | None:
    if is_disabled():
        return
    mode = active_mode()
    if not mode:
        return
    scope = _scope.get()
    if scope is None:
        # A caller without request context (not every optimize() path sets one): plain solve.
        _log.warning("PaS skipped: no request context")
        return

    from BE.ml.pas.features import normalized_trip

    delta = DEFAULT_DELTA
    try:
        if mode != 'model':
            raise ValueError(f'Unsupported DAVEL_PAS_MODE: {mode}')
        delta = _parse_delta()
        m = _parse_m()
        threshold = _parse_min_eligible()
        meal_keep = _parse_meal_keep()
        trip = normalized_trip(scope["trip"], scope["by_id"])
        protected = set(must) | set(trip.get("must_visit") or [])
        ordered_all, _meta = _score_ordered(scope, trip, ids, protected=protected)
    except Exception as exc:  # fail open: a broken/missing model must never break planning
        _log.warning("PaS skipped, solving without trust region: %s", exc)
        event = dict(request_id=scope["request_id"], day=scope["day"], mode=mode,
                     s0=[], s0_size=0, delta=delta, pool_n=len(ids), applied=False,
                     meal_kept=[], error=str(exc))
        _events.append(event)
        return event
    eligible = [pid for pid in ordered_all if pid not in protected]
    if len(eligible) < threshold:
        event = dict(request_id=scope["request_id"], day=scope["day"], mode=mode,
                     s0=[], s0_size=0, delta=delta, pool_n=len(ids), applied=False,
                     reason="small_pool", eligible=len(eligible), threshold=threshold,
                     meal_kept=[],
                     model_sha256=_meta["model_sha256"])
        _events.append(event)
        return event
    from BE.app.services.soft_rules import poi_category
    restaurants = [pid for pid in eligible if poi_category(scope["by_id"].get(pid)) == "restaurant"]
    # Model order is ascending (score, pool position). Its tail contains the
    # highest-scored restaurants; stable ties preserve the model's own order.
    meal_kept = restaurants[-meal_keep:] if meal_keep else []
    # The model never saw group picks: keep them outside S0 so it cannot drop them.
    kept = set(meal_kept) | set(scope["trip"].get("soft_poi_weights") or {})
    zeros = set([pid for pid in eligible if pid not in kept][:m])
    selected = add_region(model, visit, ids, protected, zeros, delta)
    event = dict(request_id=scope["request_id"], day=scope["day"], mode=mode,
                 s0=selected, s0_size=len(selected), delta=delta, pool_n=len(ids),
                 applied=bool(selected) and delta < len(selected),
                 meal_kept=meal_kept,
                 model_sha256=_meta["model_sha256"])
    _events.append(event)
    return event
