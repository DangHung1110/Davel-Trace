"""Process-isolated CP-SAT / LightGBM planning worker pool.

Offloads CPU-heavy itinerary planning from the FastAPI process when
`PLANNER_PROCESS_WORKERS > 0`, eliminating GIL contention so catalog reads,
PMTiles byte-range serving, and group WebSocket chat stay responsive.
"""

from __future__ import annotations

from concurrent.futures import ProcessPoolExecutor, TimeoutError as FutureTimeout
from concurrent.futures.process import BrokenProcessPool
from contextlib import nullcontext
import json
import multiprocessing
import os
import threading
import time

from fastapi.responses import JSONResponse

_POOL_LOCK = threading.Lock()
_POOL: ProcessPoolExecutor | None = None
_POOL_SIZE: int = 0


def solve_itinerary_job(
    trip_input: dict,
    kind: str,
    snapshot_dir: str,
    snapshot_name: str,
) -> tuple[bool, dict]:
    """Top-level picklable entrypoint executed inside a spawned worker process."""
    if snapshot_dir:
        os.environ["SNAPSHOT_DIR"] = snapshot_dir
    if snapshot_name:
        os.environ["SNAPSHOT_NAME"] = snapshot_name

    from BE.app.modules.planning_lifecycle.stable_planner import with_product_evidence
    from BE.app.routers.itinerary import ItineraryIn, plan_itinerary as legacy_itinerary
    from BE.app.schemas.trip import InternalTripRequest
    from BE.app.services import hint_phase1

    with hint_phase1.disabled() if kind != "plan" else nullcontext():
        result = legacy_itinerary(
            ItineraryIn(trip=InternalTripRequest(**trip_input)),
            False,
            interactive=(kind == "plan"),
        )
    if isinstance(result, JSONResponse):
        payload = json.loads(result.body.decode("utf-8"))
        code = payload.get("error")
        if isinstance(code, dict):
            code = code.get("code")
        return False, {
            "code": str(code or "PLANNING_FAILED"),
            "message": str(payload.get("message") or "Không thể lập lịch."),
            "status": int(result.status_code),
        }
    if not isinstance(result, dict):
        return False, {
            "code": "PLANNING_FAILED",
            "message": "Không thể lập lịch.",
            "status": 500,
        }
    return True, with_product_evidence(result, snapshot_name)


def get_planner_pool(max_workers: int) -> ProcessPoolExecutor:
    """Return a lazily initialized spawn-based ProcessPoolExecutor."""
    global _POOL, _POOL_SIZE
    size = max(1, int(max_workers))
    with _POOL_LOCK:
        if _POOL is None or _POOL_SIZE != size:
            old = _POOL
            # `spawn` avoids deadlocks with LightGBM OpenMP and OR-Tools C++ threads.
            ctx = multiprocessing.get_context("spawn")
            _POOL = ProcessPoolExecutor(max_workers=size, mp_context=ctx)
            _POOL_SIZE = size
            if old is not None:
                old.shutdown(wait=False, cancel_futures=False)
        return _POOL


def _discard_planner_pool(broken: ProcessPoolExecutor) -> None:
    """Forget a broken pool, unless another request has already replaced it."""
    global _POOL, _POOL_SIZE
    with _POOL_LOCK:
        if _POOL is broken:
            _POOL = None
            _POOL_SIZE = 0
    broken.shutdown(wait=False, cancel_futures=True)


def run_in_planner_pool(max_workers: int, timeout: float, job, *args):
    """Run `job` in the pool; if a worker dies, retry once in a new pool.

    A dead worker (for example, killed for memory) breaks the whole executor, so
    the pool is always replaced. Raises `BrokenProcessPool` if the retry dies too,
    and `FutureTimeout` when `timeout` seconds run out across both attempts.
    """
    deadline = time.monotonic() + timeout
    for attempt in range(2):
        pool = get_planner_pool(max_workers)
        try:
            future = pool.submit(job, *args)
            try:
                return future.result(timeout=max(0.0, deadline - time.monotonic()))
            except FutureTimeout:
                future.cancel()
                raise
        except BrokenProcessPool:
            _discard_planner_pool(pool)
            if attempt:
                raise


def shutdown_planner_pool() -> None:
    """Cleanly terminate the background planner process pool on app shutdown."""
    global _POOL, _POOL_SIZE
    with _POOL_LOCK:
        pool = _POOL
        _POOL = None
        _POOL_SIZE = 0
    if pool is not None:
        pool.shutdown(wait=False, cancel_futures=True)
