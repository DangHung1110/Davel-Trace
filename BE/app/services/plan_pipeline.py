"""Canonical planner inputs shared by HTTP, evaluation and offline generation."""
import contextlib
from copy import deepcopy
import os
from BE.app.services import gate as gate_svc, gps_origin, multiday, pool, profiles, profile_filter, templates, trip_ctx
from BE.app.services import matrix as matrix_svc, rank as rank_svc, retrieval as retrieval_svc
from BE.common import PAID_ACCESS, merged_into

PIPELINE_VERSION = "shared_prepare_v2_request_first"
OFFLINE_WEATHER = "fixed_prior_30c_zero_rain"

def source_fingerprint(repo):
    """Hash actual bundled planner source, including dirty working-tree changes."""
    import hashlib
    from pathlib import Path
    repo = Path(repo)
    paths = [repo / "BE/common.py", repo / "BE/app/schemas/trip.py",
             repo / "BE/ml/objective/gen_teacher_data_v4.py",
             repo / "BE/ml/patm/model.txt", repo / "BE/ml/patm/features.py",
             repo / "BE/ml/patm/estimate_duration.py", repo / "BE/ml/patm/prior.py",
             repo / "BE/ml/patm/transition_prior.json", repo / "BE/ml/data/v2_rules.py",
             repo / "BE/ml/weather_label/labeler.py"]
    paths += sorted((repo / "BE/app/services").glob("*.py"))
    paths += [repo / "BE/data/snapshots/danang-v2" / name
              for name in ("pois.json", "matrix.json", "transfers.json")]
    digest = hashlib.sha256()
    for path in sorted(paths):
        digest.update(path.relative_to(repo).as_posix().encode())
        digest.update(path.read_bytes())
    return digest.hexdigest()


def _place_id(pid: str, by_id: dict, cells) -> tuple[str | None, str | None]:
    """A snapshot place -> (it, None) when the matrix routes it, else (None, why)."""
    if pid not in by_id:
        return None, f"khong dung diem xuat phat '{pid}': khong co trong du lieu"
    if not matrix_svc.has_row(cells, pid):
        name = by_id[pid].get("name") or pid
        return None, f"khong dung diem xuat phat '{name}': chua co ma tran di chuyen"
    return pid, None


def is_gps(origin: dict | None) -> bool:
    """A device position (lat/lon, no place named) rather than a snapshot place."""
    origin = origin or {}
    return (not origin.get("poi_id") and origin.get("lat") is not None
            and origin.get("lon") is not None)


def _origin_id(origin: dict | None, by_id: dict, cells,
               starts: dict | None = None) -> tuple[str | None, str | None]:
    """`trip.origin` -> (where each day starts, the warning about it or None).

    A snapshot place starts a day only with a matrix row (every leg comes from the
    matrix). A bare lat/lon is a GPS fix (services/gps_origin.py): a usable one is put
    in `starts` (its id -> GpsStart, which gives it a matrix row) and the day starts
    there, with a warning when its legs are only a rough guess; an unusable one starts
    the day at `fallback_poi_id` (a place, as above), else leaves an open tour, and
    the warning says why.
    """
    origin = origin or {}
    if origin.get("poi_id"):
        return _place_id(origin["poi_id"], by_id, cells)
    if not is_gps(origin):
        return None, None
    start, why = gps_origin.locate(float(origin["lat"]), float(origin["lon"]), by_id, cells,
                                   origin.get("accuracy_m"))
    if start is not None:
        if starts is not None:
            starts[start.start_id] = start
        return start.start_id, (gps_origin.far_warning(start, by_id) if start.far else None)
    fallback = origin.get("fallback_poi_id")
    if not fallback:
        return None, why
    place, place_why = _place_id(fallback, by_id, cells)
    if place is None:
        return None, f"{why}; {place_why}"
    return place, f"{why}; bat dau tu '{by_id[place].get('name') or place}'"


def _gps_report(origin: dict | None, resolved: str | None, warning: str | None,
                starts: dict, by_id: dict) -> dict | None:
    """`plan["gps_origin"]` for a GPS origin: the start it became, or why it did not."""
    if not is_gps(origin):
        return None
    if resolved in starts:
        return gps_origin.report(starts[resolved], by_id)
    return {"used": False, "lat": round(float(origin["lat"]), 5),
            "lon": round(float(origin["lon"]), 5), "origin_id": resolved, "reason": warning}


def _merge_lists(*values) -> list[str]:
    """Ordered de-dupe merge of trip + profile preference lists (missing-safe)."""
    out: list[str] = []
    for value in values:
        for item in value or []:
            item = str(item)
            if item and item not in out:
                out.append(item)
    return out


def prepare(trip, pois, cells, *, profile_provided=True, fetch_weather=True, normalized=False):
    """Prepare API-equivalent inputs without mutating caller-owned trip data."""
    # The server's own InternalTripRequest (the app's replan) also carries `paid_access`.
    trip = deepcopy(trip)
    if not normalized:
        from BE.app.schemas.trip import TripRequest
        trip = TripRequest.model_validate(trip).model_dump()
    trip["meals"] = True  # a planned day eats: lunch and dinner when it covers them
    profile = trip.get("profile") or {}
    by_id = {p["poi_id"]: p for p in pois}

    # Hard profile pre-filter (onboarding): allergy / must_avoid /
    # accessibility drop POIs BEFORE retrieval and ranking. Every drop is
    # reported as an assumption-style warning; missing tags never crash.
    pois, profile_drops = profile_filter.hard_filter(pois, profile)
    dropped_ids = {d["poi_id"] for d in profile_drops}
    # The planner only ever sees what survived the hard filter; `by_id`
    # (full snapshot) stays for drop reporting and must_visit name lookup.
    allowed_by_id = {p["poi_id"]: p for p in pois}

    # Day template V1: one of three hard archetypes, selected from the profile.
    # Only an explicitly onboarded request gets one; a legacy client that never
    # sent `profile` keeps the previous unconstrained behaviour.
    if not profile_provided:
        # TripRequest fills a neutral default profile; an omitted profile is
        # NOT onboarding, so it must not trigger the universal lunch/rest lock
        # (or a template) downstream.
        trip.pop("profile", None)
    tpl_name = templates.select_template(profile) if profile_provided else ""

    # must_visit rac tu parser (ten mon an thay vi dia diem) se lam optimizer vo
    # nghiem. Chi giu muc khop poi_id hoac ten POI trong snapshot, khong bi
    # hard-filter ho so va hop template; con lai xuong warnings.
    name_to_id = {(p.get("name") or "").strip().lower(): pid
                  for pid, p in by_id.items()}
    kept_must, dropped_must = [], []
    requested_must, unresolved_must = [], []
    retired_warnings_merged: list[str] = []
    insisted_warnings: list[str] = []
    profile_conflicts = {}
    kept_overrides = []
    override = profile_filter.resolved_must_overrides(trip, by_id)
    drop_detail = {d["poi_id"]: d for d in profile_drops}
    for m in trip.get("must_visit", []):
        key = (m or "").strip()
        pid = key if key in by_id else name_to_id.get(key.lower())
        target = merged_into(by_id.get(pid)) if pid else None
        if target and target in by_id:
            # a record folded into another one (decisions "gộp vào"): the kept one
            retired_warnings_merged.append(
                f"'{by_id[pid].get('name') or m}' da gop vao '{by_id[target].get('name')}'")
            pid = target
        if pid is None:
            unresolved_must.append(key)
        elif pid not in requested_must:
            requested_must.append(pid)
        insisted = pid is not None and (pid in override or key in override)
        if pid in dropped_ids:
            can_override = (pid not in (trip.get("avoid") or [])
                            and profile_filter.drop_reason(by_id[pid], profile,
                                                           keep_preference=True) is None)
            if by_id[pid].get("verified") and by_id[pid].get("status") != "excluded":
                profile_conflicts[pid] = {
                    **drop_detail[pid],
                    "can_override": can_override,
                }
            insisted = insisted and can_override
        if pid is None:
            dropped_must.append((m, "khong co trong du lieu"))
        elif pid in dropped_ids and not insisted:
            dropped_must.append((m, "bi loai boi ho so ca nhan"))
        elif tpl_name and not templates.allows(by_id[pid], tpl_name) and not insisted:
            dropped_must.append((m, f"khong hop template {tpl_name}"))
        else:
            if insisted and pid in dropped_ids:
                # The traveller was warned and keeps it: plan it, say why we warned.
                allowed_by_id[pid] = by_id[pid]
                pois = [*pois, by_id[pid]]
                insisted_warnings.append(
                    f"giu '{by_id[pid].get('name') or pid}' theo yeu cau du ho so canh bao: "
                    f"{profile_filter.warning(drop_detail[pid])}")
            elif insisted and tpl_name and not templates.allows(by_id[pid], tpl_name):
                insisted_warnings.append(
                    f"giu '{by_id[pid].get('name') or pid}' theo yeu cau du khong hop template {tpl_name}")
            kept_must.append(pid)
            if insisted:
                kept_overrides.append(pid)
    trip["must_visit"] = kept_must
    trip["must_visit_override"] = list(dict.fromkeys(kept_overrides))
    retired_warnings = [
        f"khong dua vao lich '{m}': {why}" for m, why in dropped_must] + retired_warnings_merged \
        + insisted_warnings

    # A day that starts at the traveller's base (or where a replan resumes) charges
    # its first drive; a base the matrix cannot route from keeps the open tour. A GPS
    # fix starts the day too, from a row of its own (`gps_starts`, gps_origin.py).
    gps_starts: dict = {}
    origin_id, origin_warning = _origin_id(trip.get("origin"), by_id, cells, gps_starts)
    gps_report = _gps_report(trip.get("origin"), origin_id, origin_warning, gps_starts, by_id)
    if origin_id:
        trip["origin_id"] = origin_id
    if origin_warning:
        retired_warnings.append(origin_warning)
    if trip.get("resume"):
        # A replan in the middle of the first day: that day starts later, from where the
        # traveller is (multiday applies it to the first day only). A place the matrix
        # cannot route leaves that day an open tour, not the base they are not at.
        resume = trip["resume"]
        resume_id, resume_warning = (_origin_id(resume["origin"], by_id, cells, gps_starts)
                                     if resume.get("origin") else (origin_id, None))
        trip["resume"] = {"start_time": resume["start_time"], "origin_id": resume_id}
        if resume.get(PAID_ACCESS):
            # InternalResume (the app's replan): what that morning already paid.
            trip["resume"][PAID_ACCESS] = list(resume[PAID_ACCESS])
        if resume_warning:
            retired_warnings.append(resume_warning)
        # `gps_origin` describes the fix the first day starts from.
        gps_report = _gps_report(resume.get("origin"), resume_id, resume_warning,
                                 gps_starts, by_id) or gps_report
    cells = matrix_svc.with_starts(cells, {sid: s.row() for sid, s in gps_starts.items()})
    # A GPS start borrows its anchor's timetable for the solver and B3. Only
    # the origin lookup gets these entries; retrieval still sees snapshot stops.
    for sid, start in gps_starts.items():
        allowed_by_id[sid] = gps_origin.origin_view(start, by_id)
    retrieval = retrieval_svc.retrieve(trip, pois, cells)
    if trip.get("areas") and not any(p.get("zone") for p in pois):
        # danang-v1 has no zones: say the choice did nothing instead of ignoring it.
        retired_warnings.append("khong loc theo khu vuc: du lieu nay chua chia khu vuc")
    # An unverified must_visit is reported under `needs_verification` (FR-013) and
    # never planned: left in the list it is a stop the solver must make and cannot,
    # and the traveller gets no plan at all.
    unverified_must = [m for m in trip["must_visit"] if not by_id[m].get("verified")]
    trip["must_visit"] = [m for m in trip["must_visit"] if m not in unverified_must]
    retired_warnings += [f"khong dua vao lich '{by_id[m].get('name')}': diem chua xac minh"
                         for m in unverified_must]
    candidate_ids = [c["poi_id"] for c in retrieval["candidates"]]
    # Trip context (dynamic state): live weather for the trip hours + the
    # conditional meal rhythm + the hourly traveler state. It closes the
    # rank rain_prob dead branch (rain per hour, max over the trip) and
    # feeds the satiety/fatigue/heat/dip/evening rules. Built even without a
    # profile (weather/time are universal) but only a profile turns on the
    # state multipliers (dynamic_state), so legacy requests stay identical.
    ctx = trip_ctx.build(trip, profile if profile_provided else {}, fetch_weather=fetch_weather)
    # C1 + onboarding: rank sees the real trip AND profile preferences
    # (food_prefs/activities drive pref_match, fitness effort fit,
    # outdoor_bias and spending_level the taste/price fit).
    user = {"budget": trip["budget"]}
    for key in ("fitness", "spending_level", "pace", "outdoor_bias",
                "accessibility"):
        if profile.get(key) is not None:
            user[key] = profile[key]
    for key in ("food_prefs", "activities"):
        merged = _merge_lists(trip.get(key), profile.get(key))
        if merged:
            user[key] = merged
    ranked = rank_svc.rank(
        [by_id[poi_id] for poi_id in candidate_ids],
        user,
        {**ctx, "hour": trip["start_time"]},
    )

    return dict(trip=trip, profile=profile, by_id=by_id, pois=pois,
                allowed_by_id=allowed_by_id, cells=cells, profile_drops=profile_drops,
                tpl_name=tpl_name, retired_warnings=retired_warnings,
                must_visit_conflicts=list(profile_conflicts.values()),
                retrieval=retrieval, ctx=ctx, ranked=ranked, gps_report=gps_report,
                # Final audit covers only the must-visits handed to the solver: places
                # dropped by the profile/template, unknown or unverified ones are
                # warnings, not a failed plan (user decision 05/12/2026).
                requested_must_visit=list(trip["must_visit"]), unresolved_must_visit=[],
                # Coverage retains original intent without changing the warning-only gate policy.
                original_must_visit=[*requested_must, *unresolved_must],
                profile_provided=profile_provided, fetch_weather=fetch_weather)


def requested_trip(prepared):
    """Gate-audited must-visits under the current warning-only drop policy."""
    trip = prepared['trip']
    return {**trip, 'must_visit': [
        *prepared.get('requested_must_visit', trip.get('must_visit') or []),
        *prepared.get('unresolved_must_visit', [])]}


def solve_prepared(prepared, profile="balanced", *, workers=1, timeout_s=60,
                   deterministic_time=5.0, pool_size=1, builder=None, **extra):
    """Solve one structural profile; HTTP retains cross-profile selection."""
    builder = builder or profiles.build_plan
    trip = prepared["trip"]
    contexts = {(trip.get("date") or "", 0, trip.get("start_time")): prepared["ctx"]}
    def solve(day_trip, used, diagnose):
        key = (day_trip.get("date") or "", int(day_trip.get("day_offset") or 0), day_trip.get("start_time"))
        if key not in contexts:
            contexts[key] = trip_ctx.build(day_trip, prepared["profile"] if prepared["profile_provided"] else {},
                                           fetch_weather=prepared["fetch_weather"])
        several = day_trip is not trip
        day_ranked = [r for r in prepared["ranked"] if r.get("poi_id") not in used]
        scope = contextlib.nullcontext()
        if os.environ.get("DAVEL_PAS_MODE", "").strip():
            from BE.app.services import hint_phase1
            if not hint_phase1.has_context():
                scope = hint_phase1.context(
                    str(trip.get("trip_id") or ""), day_trip, day_ranked,
                    prepared["allowed_by_id"], prepared["cells"], root_trip=trip,
                    profile=prepared.get("profile") or trip.get("profile") or {})
        with scope:
            return dict(builder(profile=profile, trip=day_trip,
                ranked=day_ranked,
                pois_by_id=prepared["allowed_by_id"], cells=prepared["cells"],
                template=prepared["tpl_name"], ctx=contexts[key],
                pool_size=1 if several else pool_size, workers=workers, timeout_s=timeout_s,
                deterministic_time=deterministic_time,
                **({"diagnose": diagnose} if several and "diagnose" not in extra else {}), **extra))
    plan = dict(multiday.build_trip(solve, trip,
        lambda itinerary, whole: gate_svc.report(itinerary, whole, prepared["allowed_by_id"], prepared["cells"])))
    requested = requested_trip(prepared)['must_visit']

    def audit_mandatory(item):
        dropped = set(item.get('_dropped_must', plan.get('_dropped_must') or []))
        required = [pid for pid in requested if pid not in dropped]
        kept = [pid for pid in trip['must_visit'] if pid not in dropped]
        item['resolved_constraints'] = {'must_visit': kept}
        # Audit the WHOLE trip, not each day: a later day can fulfill a named place.
        visited = {a.get('poi_id') for a in item.get('activities') or []}
        missing = [pid for pid in required if pid not in visited]
        original = prepared.get('original_must_visit', requested)
        item['request_complete'] = (not missing and set(original).issubset(visited)
                                    and pool.request_complete(item))
        context = item.get('_context') or {}
        if 'trip' in context:
            # Keep repairs consistent with the mandatory gate audit.
            context['trip'] = {**context['trip'], 'must_visit': list(required)}
        if not missing:
            return
        item['passed'] = False
        item.setdefault('constraint_status', {})['HCS'] = 0
        if 'HCS' not in item.setdefault('violations', []):
            item['violations'].append('HCS')
        names = [(prepared['by_id'].get(pid) or {}).get('name') or pid for pid in missing]
        item.setdefault('warnings', []).append(
            'phuong an chua dap ung diem bat buoc: ' + ', '.join(names))
        item['scores'] = profiles.score_plan(item)

    audit_mandatory(plan)
    for member in plan.get('_pool_plans') or []:
        audit_mandatory(member)
    return plan
