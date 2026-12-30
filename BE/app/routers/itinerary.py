"""POST /v1/itinerary (T020, lane C). TripRequest -> profile plans.

Onboarding profile (shared FE/BE contract, catalog freeze): `trip.profile`
allergy/must_avoid/accessibility is a HARD pre-filter (before retrieval and
rank), and party/fitness/pace selects one of three day templates (family-slow,
friends-fast, couple-calm) that constrains the optimizer (stop band, required
categories, locked rest window, late end). Drops are surfaced as warnings.
A legacy request that never sent `profile` keeps the previous unconstrained
behaviour (template name None).

GET /v1/itinerary/{id} (contracts/api.md "đọc lịch", offline cache key) reads
a stored plan back. The body is the same public plan object POST /v1/itinerary
returns (leading-underscore context keys stripped), so a client can cache the
POST response and re-read it by id. Unknown id -> 404 envelope.

`?diverse=true` (default OFF) asks each profile for a CP-SAT solution pool
(>=95 % of the optimum), validates every member and returns the greedy MMR
top-3 by (quality - POI-set Jaccard).

USER DECISION (default contract): `profiles` may be omitted, in which case the
three structural objectives (savings/balanced/experience) are returned. In
BOTH modes the final plans are checked pairwise: a pair whose POI-set Jaccard
exceeds `pool.MAX_PAIRWISE_JACCARD` (0.6) loses its lower-quality plan, which
is re-solved ONCE with that ceiling as a hard constraint against the plans it
must differ from. The distances and replacement evidence travel in
`solution_pool`.

Latency (Phase 2): the profiles are independent CP-SAT solves that release
the GIL, so they run in parallel, each on its share of the CPU cores. On the
742-POI snapshot that is p50 ~5.3 s instead of ~15.5 s for three profiles, at
an objective within the run-to-run noise of the sequential search.
"""

from __future__ import annotations

import os
from concurrent.futures import ThreadPoolExecutor
from uuid import uuid4

from fastapi import APIRouter
from pydantic import BaseModel

from BE.app.config import get_settings
from BE.app.routers import error
from BE.app.routers import select as select_svc
from BE.app.schemas.trip import TripRequest
from BE.app.services import matrix as matrix_svc
from BE.app.services import pool as pool_svc
from BE.app.services import profile_filter
from BE.app.services import gate as gate_svc
from BE.app.services import gps_origin
from BE.app.services import multiday
from BE.app.services import rank as rank_svc
from BE.common import PAID_ACCESS, merged_into, visit_fee
from BE.app.services import ranker as ranker_svc
from BE.app.services import retrieval as retrieval_svc
from BE.app.services import templates
from BE.app.services import trip_ctx, plan_pipeline, hint_phase1
from BE.app.services.optimizer import POOL_DEFAULT_BAND
from BE.app.services.profiles import build_plan

router = APIRouter(prefix="/v1", tags=["itinerary"])

# Assumption-style warnings: verified hard-filter drops are listed, capped so a
# broad allergy does not turn the plan response into a 200-line changelog.
MAX_FILTER_WARNINGS = 30
# FR-013 "can xac minh" list in the response: enough to act on, not the
# whole unverified snapshot (~700 POIs today).
MAX_NEEDS_VERIFICATION = 20

# Diverse mode (?diverse=true): solutions enumerated per profile, plans returned.
# N=8 matches the "N>=8 where feasible" requirement; MMR returns 3.
DIVERSE_POOL = 8
DIVERSE_K = 3

# Cross-option Jaccard guarantee: a conflicting profile is re-solved once with
# the ceiling as a hard constraint (the old 5-member pool enumeration took
# ~18 s). Measured on the 742-POI snapshot, 24 constrained re-solves: 2 s and
# 3 s give the same mean utility (0.928 vs 0.927), all passing, so a short budget;
# in work units, so a busy machine cannot change which plan comes back.
DISTINCT_DETERMINISTIC_TIME = 3.0


class ItineraryIn(BaseModel):
    trip: TripRequest
    # USER DECISION: /v1/itinerary always returns genuinely different options.
    # Omitting `profiles` now means all three structural objectives, not the
    # old single "balanced" plan. An explicit list is still honoured verbatim.
    profiles: list[str] = ["savings", "balanced", "experience"]


# One worker and a budget of WORK, not seconds: the same request gets the same plan
# at any load (measured on one machine; another solver build or a machine that falls
# back to the rule because it cannot load the PATM model may differ), a request costs
# 3 threads instead of a core each, and a busy server answers later instead of running
# out of time and returning nothing.
# Measured on 7 scenarios at 5 s wall on 4 workers: 4/21 plans repeated, 43 CPU s a
# request; at 6 work units on 1 worker: 21/21 repeated, 18 CPU s, same stops and rating.
# The budget was 8 units under CP-SAT's default presolve; with the lighter presolve of
# `optimizer.SEARCH_PRESOLVE_ITERATIONS` 5 units reach a better day sooner (the numbers
# are with those settings).
PLAN_WORKERS = 1
PLAN_DETERMINISTIC_TIME = 5.0
# API wall guards; offline callers retain their own deterministic budgets.
PLAN_WALL_LIMIT_S = float(os.environ.get("DAVEL_PLAN_WALL_S") or 30.0)
POOL_ENUM_WALL_CAP_S = float(os.environ.get("DAVEL_POOL_ENUM_WALL_S") or 25.0)
# The app needs actionable options while the user is waiting. It uses the same
# objectives and hard gate with a smaller search allowance per solve.
APP_PLAN_DETERMINISTIC_TIME = 0.85
APP_DISTINCT_DETERMINISTIC_TIME = 0.85
APP_PLAN_WALL_LIMIT_S = float(os.environ.get("DAVEL_APP_PLAN_WALL_S") or 7.0)


from BE.app.services.plan_pipeline import _place_id, is_gps, _origin_id, _gps_report


@router.post("/itinerary")
def itinerary(body: ItineraryIn, diverse: bool = False):
    """One plan per requested profile; omitted profiles = all three.

    Default (no `profiles`): savings/balanced/experience, i.e. cost-first,
    rating-first and novelty-first. Every request is checked with the pairwise
    Jaccard ceiling and reports it under `solution_pool`.
    With `diverse=true` every profile enumerates a CP-SAT solution pool
    (>=95 % OPT), every member is validated, and greedy MMR picks 3
    pairwise-different plans by (quality - POI-set Jaccard); the enumeration
    stats travel in each plan's `solution_pool`.
    """
    return plan_itinerary(body, diverse)


def plan_itinerary(body: ItineraryIn, diverse: bool = False, *, interactive: bool = False):
    settings = get_settings()
    try:
        pois = retrieval_svc.load_pois_json(
            os.path.join(settings.snapshot_dir, "pois.json"))
    except (FileNotFoundError, NotADirectoryError):
        return error("SNAPSHOT_MISSING",
                     f"snapshot dir {settings.snapshot_dir} chua co (doi lane A T003b)", 503)

    prepared = plan_pipeline.prepare(body.trip.model_dump(), pois,
        matrix_svc.load_cells(settings.snapshot_dir),
        profile_provided="profile" in body.trip.model_fields_set, normalized=True)
    trip, profile, by_id, pois, allowed_by_id, cells, profile_drops, tpl_name, retired_warnings, retrieval, ctx, ranked, gps_report = (
        prepared[k] for k in ("trip", "profile", "by_id", "pois", "allowed_by_id", "cells",
                             "profile_drops", "tpl_name", "retired_warnings", "retrieval", "ctx", "ranked", "gps_report"))
    drop_counts: dict[str, int] = {}
    verified_drops = [d for d in profile_drops
                      if (by_id.get(d["poi_id"]) or {}).get("verified")]
    for drop in verified_drops:
        drop_counts[drop["rule"]] = drop_counts.get(drop["rule"], 0) + 1

    # --- profile plans -----------------------------------------------------
    # Default (no `profiles`): three STRUCTURAL objectives. Explicit profiles
    # are still honoured verbatim and in order.
    base_warnings = ([f"hard-filter ho so: loai {len(verified_drops)} POI "
                      f"da xac minh"] if verified_drops else [])
    base_warnings += [profile_filter.warning(d)
                      for d in verified_drops[:MAX_FILTER_WARNINGS]]
    if len(verified_drops) > MAX_FILTER_WARNINGS:
        base_warnings.append(
            f"... va {len(verified_drops) - MAX_FILTER_WARNINGS} POI khac")
    base_warnings += retired_warnings
    if ctx.get("weather_source") == "none":
        base_warnings.append(
            "khong lay duoc du bao thoi tiet, dung nhiet do gia dinh "
            f"{ctx.get('temp_c')}C (mua coi nhu 0%)")
    elif ctx.get("weather_stale"):
        base_warnings.append("du bao thoi tiet dang la cache cu")

    def decorate(plan: dict, profile_name: str) -> dict:
        """Router fields + shared warnings, applied to argmax AND replacements."""
        plan = dict(plan)
        plan["itinerary_id"] = str(uuid4())
        plan["trip_id"] = body.trip.trip_id
        plan["profile"] = profile_name
        activities = []
        for activity in plan.get("activities") or []:
            place = by_id.get(activity.get("poi_id")) or {}
            name = activity.get("name") or activity.get("title") or place.get("name")
            activities.append({**activity, "name": name} if name else activity)
        plan["activities"] = activities
        from BE.app.services.objective import active_metadata
        plan['objective'] = active_metadata()
        plan["profile_filter"] = {"dropped": len(verified_drops),
                                  "dropped_all": len(profile_drops),
                                  "rules": drop_counts}
        if gps_report is not None:
            plan["gps_origin"] = gps_report
        if prepared["must_visit_conflicts"]:
            plan["must_visit_conflicts"] = prepared["must_visit_conflicts"]
        if trip.get("must_visit_override"):
            plan["must_visit_override"] = trip["must_visit_override"]
        warnings = base_warnings + list(plan.get("warnings") or [])
        if warnings:
            plan["warnings"] = warnings
        else:
            plan.pop("warnings", None)
        return plan

    search_time = APP_PLAN_DETERMINISTIC_TIME if interactive else PLAN_DETERMINISTIC_TIME
    wall_limit_s = APP_PLAN_WALL_LIMIT_S if interactive else PLAN_WALL_LIMIT_S
    # ContextVars do not automatically cross profile thread boundaries.
    # In the app's fast budget PaS only adds its region; the budget is not cut.
    pas_allowed = (not hint_phase1.is_disabled()
                   and (not interactive or hint_phase1.app_enabled()))

    def build_one(profile_name: str, pool_size: int = 1,
                  deterministic_time: float = search_time, **extra) -> dict:
        if interactive and "diagnose" not in extra:
            extra["diagnose"] = False
        with hint_phase1.api_search(PLAN_DETERMINISTIC_TIME, allowed=pas_allowed):
            plan = plan_pipeline.solve_prepared(prepared, profile_name, pool_size=pool_size,
                workers=PLAN_WORKERS, timeout_s=wall_limit_s,
                pool_wall_cap_s=POOL_ENUM_WALL_CAP_S,
                deterministic_time=deterministic_time, builder=build_plan, **extra)
        plan["profile"] = profile_name
        return plan

    # Independent solves -> parallel; `map` keeps the requested order.
    jobs = [(name, DIVERSE_POOL if diverse and index == 0 else 1)
            for index, name in enumerate(body.profiles)]
    with ThreadPoolExecutor(max_workers=max(1, len(jobs))) as executor:
        raw = list(executor.map(lambda job: build_one(job[0], job[1]), jobs))

    def refill(plan: dict, others: list[dict]) -> list[dict]:
        """Re-solve this profile with Jaccard <= ceiling to every kept plan.

        Only called when a pair exceeds the ceiling. The ladder stops at the
        rung the replaced plan used, so the alternative keeps every wish and
        template rule the original kept; no plan (or a failing one) means
        "no alternative" and the guarantee reports the pair as exhausted.
        """
        profile_name = plan.get("profile")
        if profile_name not in body.profiles or plan.get("_rung") is None:
            return []
        distinct_sets = [frozenset(pool_svc.poi_set(o)) for o in others]
        budget_time = (
            APP_DISTINCT_DETERMINISTIC_TIME
            if interactive
            else DISTINCT_DETERMINISTIC_TIME
        )
        fresh = build_one(
            profile_name,
            deterministic_time=budget_time,
            distinct_from=distinct_sets,
            max_rung=plan["_rung"],
        )
        if interactive and (not fresh.get("activities") or not fresh.get("passed")):
            # When AI constraints pin several must-visit spots in one area, 0.6
            # Jaccard may be infeasible; relax to 0.85 so all 3 profiles stay distinct.
            fresh = build_one(
                profile_name,
                deterministic_time=budget_time,
                distinct_from=distinct_sets,
                distinct_ceiling=0.85,
                max_rung=plan["_rung"],
            )
        if not fresh.get("activities") or not fresh.get("passed"):
            return []
        return [fresh]

    guarantee = None
    pool_stats = None
    request_first = bool(body.trip.activities or body.trip.must_visit)
    if diverse:
        # Diverse mode: the first profile's pool + every profile's argmax are
        # merged, then greedy MMR picks the top-3 pairwise-different plans.
        merged: list[dict] = []
        for plan in raw:
            stats = plan.get("solution_pool") or {}
            members = plan.get("_pool_plans") or []
            if not members:
                argmax = dict(plan)
                argmax["_quality"] = 1.0
                merged.append(argmax)
                continue
            floor = stats.get("floor_objective")
            qs = pool_svc.normalize_quality(
                [{"objective": m.get("_objective")} for m in members],
                band=POOL_DEFAULT_BAND,
                floor=float(floor) if floor is not None else None)
            for member, q in zip(members, qs):
                member["_quality"] = q
                merged.append(member)
        merged = pool_svc.prefer_complete(merged)
        picked = pool_svc.mmr_select(
            merged, k=DIVERSE_K, qualities=[m["_quality"] for m in merged])
        # USER DECISION: the returned options must be genuinely different, in
        # BOTH modes. MMR is greedy, so a late pick can still cross the
        # ceiling; replace the loser from the same merged pool.
        picked, guarantee = pool_svc.enforce_pairwise(
            picked, pool_svc.MAX_PAIRWISE_JACCARD,
            refill=lambda _plan, _others: merged, allow_fewer=request_first)
        first_stats = (raw[0].get("solution_pool") or {}) if raw else {}
        pool_stats = pool_svc.pool_report(
            {"found": len(merged), "in_band": len(merged),
             "requested": DIVERSE_POOL, "band": POOL_DEFAULT_BAND,
             "band_base_objective": first_stats.get("band_base_objective"),
             "best_objective": first_stats.get("best_objective"),
             "floor_objective": first_stats.get("floor_objective"),
             "best_status": first_stats.get("best_status"),
             "attempts": first_stats.get("attempts"),
             "elapsed_s": round(sum(float(
                 (p.get("solution_pool") or {}).get("enumeration_s") or 0.0)
                 for p in raw), 3)},
            picked, len(merged))
        pool_stats.update(_guarantee_fields(guarantee))
        plans = []
        previous: list[dict] = []
        for rank, member in enumerate(picked, start=1):
            plan = decorate(member, member.get("profile") or "balanced")
            plan["diverse_rank"] = rank
            sets = pool_svc.poi_set(plan)
            sims = [pool_svc.jaccard(sets, pool_svc.poi_set(p))
                    for p in previous]
            mmr = {"rank": rank,
                   "quality": round(pool_svc.plan_quality(member), 4),
                   "similarity": round(max(sims, default=0.0), 4),
                   "score": round(pool_svc.plan_quality(member)
                                  - max(sims, default=0.0), 4),
                   "jaccard_to_selected": [round(s, 4) for s in sims]}
            plan["solution_pool"] = {**pool_stats, "mmr": mmr}
            previous.append(plan)
            plans.append(plan)
    else:
        if interactive:
            # Interactive app flow (both direct planning and AI-guided planning):
            # always preserve all three structural profiles (savings/balanced/experience)
            # when each passes the gate, ranking complete options first while still
            # encouraging cross-option diversity via refill.
            passed = [p for p in raw if p.get("passed", True) is True]
            if passed:
                raw = passed
            if len(raw) > 1:
                raw, guarantee = pool_svc.enforce_pairwise(
                    raw,
                    pool_svc.MAX_PAIRWISE_JACCARD,
                    refill=refill,
                    allow_fewer=False,
                )
            else:
                _picked, guarantee = pool_svc.enforce_pairwise(raw)
        else:
            raw = pool_svc.prefer_complete(raw)
            if len(raw) > 1:
                raw, guarantee = pool_svc.enforce_pairwise(
                    raw, pool_svc.MAX_PAIRWISE_JACCARD, refill=refill, allow_fewer=request_first)
            else:
                _picked, guarantee = pool_svc.enforce_pairwise(raw)
        plans = [decorate(plan, plan.get("profile") or "balanced")
                 for plan in raw]
        if len(plans) > 1:
            report_items = []
            for rank, plan in enumerate(plans, start=1):
                report_items.append({
                    "profile": plan.get("profile"),
                    "activities": plan.get("activities") or [],
                    "mmr": {"rank": rank,
                            "quality": round(pool_svc.plan_quality(plan), 4),
                            "similarity": None, "score": None},
                })
            pool_stats = pool_svc.pool_report(
                {"requested": len(body.profiles), "found": len(plans),
                 "in_band": len(plans), "elapsed_s": 0.0},
                report_items, len(plans))
            pool_stats.update(_guarantee_fields(guarantee))

    if len(plans) < len(body.profiles) and any(pool_svc.request_complete(p) for p in plans):
        for plan in plans:
            plan.setdefault('warnings', []).append(
                f'chi tra {len(plans)} phuong an dap ung du yeu cau; '
                'khong chen phuong an thieu yeu cau de du so lua chon')

    # Make every returned itinerary immediately selectable. The store keeps
    # the full plan (incl. T061e `_context` for /replan); the public
    # response drops leading-underscore keys.
    select_svc.register(plans)
    public = [_public(plan) for plan in plans]
    out = {"plans": public, "selected": None,
           "retrieval": _retrieval_report(retrieval, by_id,
                                          trip.get("activities") or [])}
    from BE.app.services.objective import active_metadata
    out['objective'] = active_metadata()
    if pool_stats is not None:
        out["solution_pool"] = pool_stats
    # Shadow LLM ranker (Hướng 3): log-only, never on the response path.
    # Default OFF keeps the old behaviour and adds zero latency; when ON the
    # daemon thread may still be running after this response is returned.
    if os.environ.get("RANKER_SHADOW", "0") == "1":
        try:
            ranker_svc.spawn_shadow(
                query=_shadow_query(trip), plans=public,
                reference=_shadow_reference(public, by_id))
        except Exception:  # pragma: no cover - spawn_shadow itself never raises
            pass
    return out


def _retrieval_report(retrieval: dict, by_id: dict,
                      activities: list[str]) -> dict:
    """FR-013/FR-024: what retrieval kept out of the plan, and why.

    `needs_verification` lists unverified POIs as "can xac minh" (must_visit
    first, then those matching a requested activity, then by rating), capped
    at MAX_NEEDS_VERIFICATION; `excluded` counts verified drops per reason.
    """
    wanted = retrieval_svc.wanted_types(activities)

    def order(entry: dict) -> tuple:
        poi = by_id.get(entry["poi_id"]) or {}
        return (not entry.get("must_visit"),
                retrieval_svc.poi_category(poi) not in wanted,
                -float(poi.get("rating") or 0))

    pending = sorted(retrieval["needs_verification"], key=order)
    excluded: dict[str, int] = {}
    for entry in retrieval["excluded"]:
        excluded[entry["reason"]] = excluded.get(entry["reason"], 0) + 1
    return {
        "candidates": len(retrieval["candidates"]),
        "needs_verification_total": len(pending),
        "needs_verification": [
            {"poi_id": e["poi_id"],
             "name": (by_id.get(e["poi_id"]) or {}).get("name", ""),
             "cat": retrieval_svc.poi_category(by_id.get(e["poi_id"]) or {}),
             "must_visit": bool(e.get("must_visit")),
             "reasons": e.get("reasons") or [],
             "uncertainty": e.get("uncertainty") or []}
            for e in pending[:MAX_NEEDS_VERIFICATION]],
        "excluded": excluded,
        "unmatched_activities": retrieval.get("unmatched_activities") or [],
    }


def _shadow_query(trip: dict) -> dict:
    """Request facts for the ranker prompt (no user ids, no secrets)."""
    keys = ("city", "days", "start_time", "end_time", "budget", "travelers",
            "transport", "activities", "food_prefs", "must_visit", "avoid")
    return {k: trip[k] for k in keys if trip.get(k) not in (None, "", [])}


def _shadow_reference(plans: list[dict], by_id: dict) -> list[dict]:
    """Solver verdicts + POI facts per plan for the ranker's reference block."""
    refs = []
    for index, plan in enumerate(plans):
        pois = []
        for act in plan.get("activities") or []:
            poi = by_id.get(act.get("poi_id")) or {}
            pois.append({"poi_id": act.get("poi_id"),
                         "type": poi.get("type"),
                         "price_level": poi.get("price_level"),
                         "fee": visit_fee(poi),
                         "rating": poi.get("rating"),
                         "intensity": poi.get("intensity")})
        refs.append({
            "plan_id": plan.get("itinerary_id") or index,
            "feasible": (bool(plan.get("passed", True))
                         and not (plan.get("violations") or [])),
            "cost": plan.get("total_cost"),
            "violations": plan.get("violations") or [],
            "soft_violations": plan.get("soft_violations") or [],
            "travel_min": plan.get("travel_min"),
            "preference": plan.get("preference"),
            "pois": pois,
        })
    return refs


def _guarantee_fields(report: dict | None) -> dict:
    """Cross-option Jaccard evidence -> `solution_pool` fields."""
    report = report or {}
    return {
        "max_jaccard": report.get("max_jaccard"),
        "jaccard_ok": report.get("satisfied"),
        "satisfied": report.get("satisfied"),
        "max_pairwise_similarity": report.get("max_pairwise_similarity"),
        "pairwise_distances": report.get("pairwise_distances", []),
        "replaced": report.get("replaced", []),
        "exhausted": report.get("exhausted", []),
    }


def _merge_lists(*values) -> list[str]:
    """Ordered de-dupe merge of trip + profile preference lists (missing-safe)."""
    out: list[str] = []
    for value in values:
        for item in value or []:
            item = str(item)
            if item and item not in out:
                out.append(item)
    return out


def _public(plan: dict) -> dict:
    """Plan -> public shape (drop private leading-underscore keys)."""
    return {k: v for k, v in plan.items() if not k.startswith("_")}


@router.get("/itinerary/{itinerary_id}")
def get_itinerary(itinerary_id: str):
    plan = select_svc.get_store()["plans"].get(itinerary_id)
    if plan is None:
        return error("UNKNOWN_ITINERARY",
                     f"khong co plan {itinerary_id}", 404)
    return _public(plan)
