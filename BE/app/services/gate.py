"""Canonical gate registry (T011 + T061f), shared by validator + evaluator.

ONE registry for the gate checks: gate.py owns the formulas, `BE/eval/metrics.py`
imports `CHECKS`. Every check takes the shared plain dicts (itinerary, trip, pois,
matrix) and returns ``{"passed": bool, "score": float}`` with a score in [0, 1].

HARD (fail-closed): FAR (verified POIs), PROFILE_SAFE (allergy / must_avoid /
accessibility, re-checked on the final plan), VROH (opening hours), B3 (gaps fit the
matrix, a missing cell is infeasible; a leg that rides a boat or cable car catches a
run of its timetable), BCS (budget), ETB (deadline = min(end_time,
return_time)), A1 (one restaurant per meal slot), CAFE_CAP, CATEGORY_CAP,
NO_CONSECUTIVE, NO_ADJACENT_FOOD (deprecated view of NO_CONSECUTIVE),
REST_FOLLOWS_LUNCH, and the mirrors TCS (time) and HCS (every hard gate + the lunch
of a day that spans it + must_visit and avoid). The taste rules (`soft_rules.taste_rules`) are soft unless the
trip names them in `strict_rules`; objective v1 widens that set.
SOFT (reported, never fail-closes, `SOFT_CHECKS`): F1 (food and sightseeing in a day),
TIME_FIT (each stop at an hour it makes sense), DINNER.

RULE_FREEZE (below) is the single audit surface for "which rule owns what": one
canonical rule per group, the duplicates marked deprecated with a reason and their
owner. A deprecated rule that still executes is computed from the canonical
implementation, so it can never disagree with it.
"""

from __future__ import annotations

import functools

from BE.app.services import rules
from BE.app.services import transfers

from BE.app.services.soft_rules import (
    soft_checks,
    taste_rules,
    taste_rules_hard,
    CAFE_DEFAULT_CAP,
    CAFE_MAX_CAP,
    CATEGORY_DAILY_CAP,
    DINNER_REQUIRED,
    MEAL_SLOTS,
    NON_FOOD_CAPPED,
    REST_START_TOLERANCE,
    cafe_daypart,
    cafe_need,
    covers_dinner,
    covers_slot,
    effective_rest,
    fits_time_of_day,
    is_food,
    is_meal_experience,
    is_sightseeing,
    lunch_activity,
    lunch_on_site,
    meal_slot,
    meal_window_present,
    poi_category,
    rest_span,
    same_category_edges,
)
from BE.app.services.profile_filter import drop_reason
from BE.common import deadline, in_range, paid_access, party_size, plan_cost, to_min


def _result(passed: bool, score: float | None = None) -> dict:
    """Canonical gate result: passed is a real bool, score a finite float."""
    passed = bool(passed)
    if score is None:
        score = 1.0 if passed else 0.0
    score = max(0.0, min(1.0, float(score)))
    return {"passed": passed, "score": score}


def _ordered(itinerary: dict) -> list[dict]:
    return sorted(itinerary.get("activities", []), key=lambda a: a["start"])


def split_days(itinerary: dict) -> list[dict]:
    """One itinerary per `day` (multiday.py); a one-day plan is returned as it is."""
    days: dict = {}
    for act in itinerary.get("activities", []):
        days.setdefault(act.get("day"), []).append(act)
    if len(days) <= 1:
        return [itinerary]
    return [{**itinerary, "activities": days[day]} for day in sorted(days, key=lambda d: d or 0)]


def day_trip(day: dict, trip: dict) -> dict:
    """The trip one day of a plan is judged by. A replan in the middle of the first
    day (`trip["resume"]`) starts that day later and where the traveller is; every
    other day keeps the trip's start and origin."""
    resume = trip.get("resume")
    acts = day.get("activities") or []
    if not resume or not acts or any(a.get("day", 1) != 1 for a in acts):
        return trip
    first = {key: value for key, value in trip.items() if key != "resume"}
    first["start_time"] = resume.get("start_time") or trip.get("start_time")
    if "origin_id" in resume:  # resolved by the router; None is an open tour
        first["origin_id"] = resume["origin_id"]
    return first


def _per_day(check):
    """A rule of one day: on a longer trip every day must pass it on its own
    (clock times repeat across days, and each day has its own caps and lunch)."""
    @functools.wraps(check)
    def wrapped(itinerary: dict, trip: dict, pois: dict, matrix: dict) -> dict:
        results = [check(day, day_trip(day, trip), pois, matrix)
                   for day in split_days(itinerary)]
        return _result(all(r["passed"] for r in results), min(r["score"] for r in results))
    return wrapped


def check_far(itinerary: dict, trip: dict, pois: dict, matrix: dict) -> dict:
    """Pass iff every activity uses a verified POI (non-empty plan)."""
    acts = itinerary.get("activities", [])
    if not acts:
        return _result(False, 0.0)
    bad = sum(1 for a in acts
              if a.get("poi_id") not in pois
              or not (pois.get(a["poi_id"]) or {}).get("verified"))
    return _result(bad == 0, 1.0 - bad / len(acts))


def check_profile_safe(itinerary: dict, trip: dict, pois: dict,
                       matrix: dict) -> dict:
    """Pass iff no activity hits the profile's allergy/must_avoid/access rule."""
    profile = trip.get("profile") or {}
    acts = itinerary.get("activities", [])
    if not acts or not any(profile.get(k) for k in
                           ("allergy", "must_avoid", "accessibility")):
        return _result(True, 1.0)
    from BE.app.services.profile_filter import resolved_must_overrides
    override = resolved_must_overrides(trip, pois)
    bad = sum(1 for a in acts
              if a.get('poi_id') not in override
              and drop_reason(pois.get(a.get("poi_id")) or {}, profile))
    return _result(bad == 0, 1.0 - bad / len(acts))


def check_vroh(itinerary: dict, trip: dict, pois: dict, matrix: dict) -> dict:
    """Pass iff every activity fits opening hours; score = compliant ratio."""
    acts = itinerary.get("activities", [])
    if not acts:
        return _result(True, 1.0)
    bad = 0
    for a in acts:
        poi = pois.get(a.get("poi_id"), {}) or {}
        hours = poi.get("opening_hours") or []
        s, e = to_min(a["start"]), to_min(a["end"])
        if poi.get("closed_today") or (hours and not any(in_range(s, e, h) for h in hours)):
            bad += 1
    return _result(bad == 0, 1.0 - bad / len(acts))


def _transfer(pois: dict, pid: str | None) -> "transfers.Service | None":
    return transfers.service((pois.get(pid) or {}).get("transfer")) if pid else None


def b3_legs(day: dict, trip: dict, pois: dict, matrix: dict) -> list[tuple[str, bool]]:
    """("a->b", fits) for every leg of ONE day, the rule B3 scores and lists.

    A leg fits when the gap holds its matrix minutes and, when it rides a boat or
    cable car with a timetable (POI `transfer`), when the run it needs still goes:
    `transfers.leg_arrival` from the end of the stop before (waiting for the first
    boat back, None after the last car up). A day that starts at a base
    (`trip["origin_id"]`: the lodging, or where a replan resumes) also has the leg
    from it, leaving at the day's start. An open tour has no first leg; when its
    first stop is behind such a gateway the day begins where the car or boat
    arrives, so that stop starts inside `transfers.open_start` ("->b").
    """
    acts = _ordered(day)
    origin = trip.get("origin_id")
    legs = [(x["poi_id"], to_min(x["end"]), y) for x, y in zip(acts, acts[1:])]
    if origin and acts:
        legs.insert(0, (origin, to_min(trip.get("start_time", "07:00")), acts[0]))
    out = []
    for source, ready, y in legs:
        key = f"{source}->{y['poi_id']}"
        need = (matrix.get(key, {}) or {}).get("minutes")
        if need is None:
            out.append((key, False))
            continue
        left, entered = transfers.crossing(_transfer(pois, source), _transfer(pois, y["poi_id"]))
        arrive = transfers.leg_arrival(ready, int(need), left, entered)
        out.append((key, arrive is not None and to_min(y["start"]) >= arrive))
    first = _transfer(pois, acts[0].get("poi_id")) if acts and not origin else None
    if first is not None:
        lo, hi = transfers.open_start(first)
        out.append((f"->{acts[0]['poi_id']}", lo <= to_min(acts[0]["start"]) <= hi))
    return out


@_per_day
def check_b3(itinerary: dict, trip: dict, pois: dict, matrix: dict) -> dict:
    """Pass iff each leg fits (`b3_legs`: the matrix minutes, and the timetable of a
    boat or cable car it rides); score = compliant ratio."""
    legs = b3_legs(itinerary, trip, pois, matrix)
    if not legs:
        return _result(True, 1.0)
    bad = sum(1 for _key, fits in legs if not fits)
    return _result(bad == 0, 1.0 - bad / len(legs))


def check_bcs(itinerary: dict, trip: dict, pois: dict, matrix: dict) -> dict:
    """Pass iff total cost is within budget (one formula, both sides): the stops'
    prices and what reaching them costs (a parent's ticket, the cano), less what the
    trip already paid (`BE.common.fee_breakdown`)."""
    cost = plan_cost(itinerary, pois, party_size(trip), paid_access(trip))
    return _result(cost <= int(trip.get("budget", 0)))


def check_etb(itinerary: dict, trip: dict, pois: dict, matrix: dict) -> dict:
    """`return_time` is a hard within-day deadline; min(end_time, return_time)."""
    acts = itinerary.get("activities", [])
    if not acts or not (trip.get("end_time") or trip.get("return_time")):
        return _result(True)
    last_end = max(to_min(a["end"]) for a in acts)
    return _result(last_end <= deadline(trip))


@_per_day
def check_a1(itinerary: dict, trip: dict, pois: dict, matrix: dict) -> dict:
    """Pass iff at most one restaurant sits inside each meal slot.

    Meal slots are keyed by activity START time (lunch 11:00-14:00, dinner
    17:00-21:00). Only the `restaurant` category counts — cafes, dessert
    shops and markets do not. score = compliant restaurant ratio.
    """
    counts = [0] * len(MEAL_SLOTS)
    for a in itinerary.get("activities", []):
        poi = pois.get(a.get("poi_id"), {})
        if is_meal_experience(poi):
            # cooking class: it IS the meal of every slot it overlaps
            for k, sl in enumerate(MEAL_SLOTS):
                if covers_slot(to_min(a["start"]), to_min(a["end"]), sl):
                    counts[k] += 1
            continue
        if poi_category(poi) != "restaurant":
            continue
        slot = meal_slot(a["start"])
        if slot is not None:
            counts[slot] += 1
    total = sum(counts)
    over = sum(count - 1 for count in counts if count > 1)
    return _result(over == 0, 1.0 - over / total if total else 1.0)


@_per_day
def check_cafe_cap(itinerary: dict, trip: dict, pois: dict, matrix: dict) -> dict:
    """HARD cafe quota: 1/day; 2 only split across dayparts with a cafe need.

    Dayparts are keyed by activity START (morning < 11:00, afternoon > 13:00),
    exactly like `cafe_daypart` mirrors in the optimizer. A profile without a
    cafe need (no cafe/coffee in food_prefs/activities, pace < 3) allows one
    cafe; a third cafe is always a violation. score = allowed / actual.
    """
    cafes = [a for a in _ordered(itinerary)
             if poi_category(pois.get(a.get("poi_id")) or {}) == "cafe"]
    count = len(cafes)
    if count <= CAFE_DEFAULT_CAP:
        return _result(True, 1.0)
    split = {cafe_daypart(a["start"]) for a in cafes}
    two_ok = (count == CAFE_MAX_CAP
              and cafe_need(trip.get("profile") or {})
              and split == {"morning", "afternoon"})
    if two_ok:
        return _result(True, 1.0)
    return _result(False, min(1.0, CAFE_DEFAULT_CAP / count))


@_per_day
def check_category_cap(itinerary: dict, trip: dict, pois: dict, matrix: dict) -> dict:
    """HARD daily category cap: at most ONE non-food POI per category.

    Two markets / landmarks / beaches / attractions / temples / museums /
    parks / viewpoints in the same day is a broken plan (the traveler does not
    need two night markets), not a taste choice. The profile makes no
    difference: the cap is universal and HARD, and the optimizer mirrors it
    (`category_cap`) so the solver never produces a plan this check rejects.

    Meals are exempt: `restaurant` keeps gate A1 (one per meal slot) and
    `cafe` keeps CAFE_CAP (1/day, 2 across dayparts with a cafe need).
    Categories are read through `poi_category`, so a legacy fixture without a
    category is never counted. score = allowed / actual over capped visits.
    """
    counts: dict[str, int] = {}
    for a in itinerary.get("activities", []):
        cat = poi_category(pois.get(a.get("poi_id")) or {})
        if cat in NON_FOOD_CAPPED:
            counts[cat] = counts.get(cat, 0) + 1
    total = sum(counts.values())
    if not total:
        return _result(True, 1.0)
    over = sum(count - CATEGORY_DAILY_CAP for count in counts.values()
               if count > CATEGORY_DAILY_CAP)
    return _result(over == 0, 1.0 - over / total)


@_per_day
def check_no_consecutive(itinerary: dict, trip: dict, pois: dict, matrix: dict) -> dict:
    """CANONICAL adjacency rule: no two back-to-back POIs of the same category.

    The categories come from `poi_category` (snapshot `cat`, legacy `type`),
    so a missing category is ignored rather than treated as "same". The scan
    itself is `soft_rules.same_category_edges`, shared with the validator
    offender list, NO_ADJACENT_FOOD (its deprecated restaurant-only view) and
    the soft B1 penalty. score = compliant transition ratio.
    """
    acts = _ordered(itinerary)
    if len(acts) < 2:
        return _result(True, 1.0)
    bad = len(same_category_edges(acts, pois))
    return _result(bad == 0, 1.0 - bad / (len(acts) - 1))


@_per_day
def check_no_adjacent_food(itinerary: dict, trip: dict, pois: dict,
                           matrix: dict) -> dict:
    """DEPRECATED (kept for named reporting): adjacent restaurants.

    BBQ -> vegan is just as broken as two seafood places, but that is already
    NO_CONSECUTIVE: both rules read `poi_category`, so this is the same scan
    narrowed to `restaurant`. Kept in `CHECKS` so existing reports/API clients
    keep their name; `RULE_FREEZE` records it as deprecated with
    NO_CONSECUTIVE as the canonical owner. score = compliant edge ratio.
    """
    acts = _ordered(itinerary)
    if len(acts) < 2:
        return _result(True, 1.0)
    bad = len(same_category_edges(acts, pois, only="restaurant"))
    return _result(bad == 0, 1.0 - bad / (len(acts) - 1))


REST_NO_LUNCH = "khong co bua trua"
REST_BAD_WINDOW = "cua so nghi trua sai gio/do dai"


def rest_rule_violation(itinerary: dict, trip: dict,
                        pois: dict) -> tuple[str, list[str]] | None:
    """ONE definition of REST_FOLLOWS_LUNCH, shared by gate + validator.

    Returns None when the rule holds (or is vacuous: no onboarding profile,
    or a trip that cannot hold the lunch window at all), else
    ``(reason, offending_poi_ids)``:
    - ``REST_NO_LUNCH``: a lunch window exists but no restaurant starts in
      11:00-13:00 and no all-day stop runs through it (`lunch_on_site`);
    - ``REST_BAD_WINDOW``: the declared/derived siesta does not start at the
      lunch end (0..REST_START_TOLERANCE) or has the wrong length for the
      pace (a structural failure: the window itself is wrong);
    - ``""`` with ids: the window is structurally right but activities sit
      inside it.

    The validator's `details` and the gate's score are two views of this one
    function, so they cannot drift (a plan is never "failed with no reason").
    """
    profile = trip.get("profile") or {}
    if not profile:
        return None  # legacy plan without onboarding: no lunch/rest need
    if not meal_window_present(trip, "lunch"):
        # CONDITIONAL meals: a morning half-day (or a day that cannot hold
        # the 11:30-13:30 lunch window) has no lunch, so no siesta follows.
        return None
    acts = _ordered(itinerary)
    lunch = lunch_activity(acts, pois)
    if lunch is None:
        if lunch_on_site(acts, pois) is not None:
            # An all-day place (soft_rules.ALL_DAY_MIN) feeds its visitors and is
            # where they rest: there is no drive to a restaurant to follow.
            return None
        return (REST_NO_LUNCH, [])
    span = rest_span(acts, pois, profile, deadline(trip))
    if span is None:  # defensive: lunch_activity already proved a lunch
        return (REST_NO_LUNCH, [])
    declared = effective_rest(span, itinerary.get("rest"))
    lo, hi = declared["start"], declared["end"]
    late = lo - span["lunch_end"]
    structural = (0 <= late <= REST_START_TOLERANCE
                  and declared["minutes"] == span["minutes"])
    offenders = [a.get("poi_id") for a in acts
                 if a is not lunch
                 and to_min(a["start"]) < hi and to_min(a["end"]) > lo]
    if not structural:
        return (REST_BAD_WINDOW, offenders)
    if not offenders:
        return None
    return ("", offenders)


@_per_day
def check_rest_follows_lunch(itinerary: dict, trip: dict, pois: dict,
                             matrix: dict) -> dict:
    """HARD: the siesta exists and starts at the lunch restaurant's end.

    Rest is not an activity: it is inferred from the lunch activity, exactly
    like the report/optimizer do. The rule itself is
    `rest_rule_violation` (single definition, shared with the validator);
    this check only turns it into {passed, score}.
    - no profile / no lunch window -> vacuous pass (the gate never invents
      constraints);
    - missing lunch or a mis-timed/wrong-length siesta -> hard fail, score 0;
    - activities inside the siesta -> score = compliant activity ratio.
    """
    hit = rest_rule_violation(itinerary, trip, pois)
    if hit is None:
        return _result(True, 1.0)
    reason, offenders = hit
    if reason:  # structural: no lunch, or the siesta window itself is wrong
        return _result(False, 0.0)
    others = len(_ordered(itinerary)) - 1
    return _result(False, 1.0 - len(offenders) / others if others else 1.0)


@_per_day
def check_lunch(itinerary: dict, trip: dict, pois: dict, matrix: dict) -> dict:
    """HARD, inside the HCS mirror: a day that spans lunch has one (a restaurant starting
    11:00-13:00, or an all-day stop running through the window that feeds its visitors
    on site). Not a row of `CHECKS`, so the API's `constraint_status` keeps its keys.

    Vacuous for a request with neither an onboarding profile nor planned `meals`, and
    for a day that cannot hold the lunch window (`meal_window_present`), exactly as the
    solver's `lunch_required`. REST_FOLLOWS_LUNCH also fails a missing lunch; this
    check keeps the lunch hard when objective v1 makes the siesta soft.
    """
    if not ((trip.get("profile") or {}) or trip.get("meals")):
        return _result(True, 1.0)
    if not meal_window_present(trip, "lunch"):
        return _result(True, 1.0)
    acts = _ordered(itinerary)
    if not acts:
        return _result(True, 1.0)
    if lunch_activity(acts, pois) is not None or lunch_on_site(acts, pois) is not None:
        return _result(True, 1.0)
    return _result(False, 0.0)


@_per_day
def check_f1(itinerary: dict, trip: dict, pois: dict, matrix: dict) -> dict:
    """SOFT category quota: >=1 food AND >=1 sightseeing per day.

    The optimizer/date model here is single-day (no per-activity date), so
    the whole activity list is one day. An empty plan is vacuously fine
    (FAR owns "non-empty"). score = met halves / 2, in [0, 1].
    """
    acts = itinerary.get("activities", [])
    if not acts:
        return _result(True, 1.0)
    cats = [pois.get(a.get("poi_id"), {}) for a in acts]
    has_food = any(is_food(p) for p in cats)
    has_sight = any(is_sightseeing(p) for p in cats)
    met = int(has_food) + int(has_sight)
    return _result(met == 2, met / 2.0)


def check_time_fit(itinerary: dict, trip: dict, pois: dict, matrix: dict) -> dict:
    """SOFT: every stop the planner chose sits at an hour it makes sense."""
    acts = [a for a in itinerary.get("activities", [])
            if a.get("poi_id") not in (trip.get("must_visit") or [])]
    if not acts:
        return _result(True, 1.0)
    bad = sum(1 for a in acts if not fits_time_of_day(pois.get(a.get("poi_id")),
                                                      to_min(a["start"]), to_min(a["end"])))
    return _result(bad == 0, 1.0 - bad / len(acts))


@_per_day
def check_dinner(itinerary: dict, trip: dict, pois: dict, matrix: dict) -> dict:
    """SOFT: a planned day (`meals`) that runs through dinner has one."""
    acts = itinerary.get("activities", [])
    if not acts or not trip.get("meals") or not covers_dinner(trip):
        return _result(True, 1.0)
    return _result(any(poi_category(pois.get(a.get("poi_id"), {})) == "restaurant"
                       and DINNER_REQUIRED[0] <= to_min(a["start"]) < DINNER_REQUIRED[1]
                       for a in acts))


@_per_day
def check_tcs(itinerary: dict, trip: dict, pois: dict, matrix: dict) -> dict:
    """Time mirror: VROH/B3/ETB + no overlap + inside [start, deadline]."""
    if not all(check(itinerary, trip, pois, matrix)["passed"]
               for check in (check_vroh, check_b3, check_etb)):
        return _result(False)
    acts = _ordered(itinerary)
    ws, we = to_min(trip.get("start_time", "07:00")), deadline(trip)
    for a in acts:
        s, e = to_min(a["start"]), to_min(a["end"])
        if s < ws or e > we or e <= s:
            return _result(False)
    for x, y in zip(acts, acts[1:]):
        if to_min(x["end"]) > to_min(y["start"]):
            return _result(False)
    return _result(True)


def check_hcs(itinerary: dict, trip: dict, pois: dict, matrix: dict) -> dict:
    """Hard mirror: concrete gates (incl. A1/CAFE_CAP/sequence/rest) + HCS.

    The taste rules (`soft_rules.taste_rules`: CATEGORY_CAP, NO_CONSECUTIVE, and under
    objective v1 also A1, CAFE_CAP, NO_ADJACENT_FOOD, REST_FOLLOWS_LUNCH) are mirrored
    only when they are hard for this trip (`soft_rules.taste_rules_hard`); soft, they
    are reported on their own row and must not fail the plan through this mirror.
    """
    soft_taste = taste_rules() - taste_rules_hard(trip)
    by_name = {name: fn for name, fn in CHECKS if rules.layer(name) != "mirror"}
    by_name["LUNCH"] = check_lunch
    mirrored = [by_name[name] for name in rules.HCS_MIRROR if name not in soft_taste]
    if not all(check(itinerary, trip, pois, matrix)["passed"] for check in mirrored):
        return _result(False)
    ids = [a.get("poi_id") for a in itinerary.get("activities", [])]
    if any(m in ids for m in trip.get("avoid", [])) or len(ids) != len(set(ids)):
        return _result(False)
    # FR-020: a trip of N days is N days of stops, not one day and a promise.
    if len(split_days(itinerary)) < int(trip.get("days") or 1):
        return _result(False)
    must = trip.get("must_visit", [])
    if must and not all(m in ids for m in must):
        return _result(False)
    return _result(True)


CHECKS = (("FAR", check_far), ("PROFILE_SAFE", check_profile_safe),
          ("VROH", check_vroh),
          ("B3", check_b3), ("BCS", check_bcs), ("ETB", check_etb),
          ("A1", check_a1), ("CAFE_CAP", check_cafe_cap),
          ("CATEGORY_CAP", check_category_cap),
          ("NO_CONSECUTIVE", check_no_consecutive),
          ("NO_ADJACENT_FOOD", check_no_adjacent_food),
          ("REST_FOLLOWS_LUNCH", check_rest_follows_lunch),
          ("F1", check_f1), ("TIME_FIT", check_time_fit), ("DINNER", check_dinner),
          ("TCS", check_tcs), ("HCS", check_hcs))

# F1, TIME_FIT and DINNER are quality, not feasibility: they are reported but never
# fail-closes a plan. Everything else is hard.
SOFT_CHECKS = rules.QUALITY  # F1, TIME_FIT, DINNER (rules.py, layer "quality")
HARD_CHECKS = tuple((name, fn) for name, fn in CHECKS
                    if name not in SOFT_CHECKS)


# --- RULE_FREEZE: one canonical rule per group, duplicates kept but marked ---
# Audit surface for Hướng 1 ("đóng băng rule"). Every rule that can fire
# anywhere (gate checks + soft_rules penalties) is listed once:
#   status    "active"     -> the canonical owner of its group
#             "deprecated" -> still in the code and still executed (so no
#                             report/API key disappears and the numbers do not
#                             move), but it is NO LONGER an independent rule:
#                             its implementation is the canonical one, narrowed.
#   family    the duplicate group it belongs to (rules in one family must not
#             grow a second independent definition).
#   canonical the rule that owns the family (None for a canonical rule).
#   reason    why the rule exists / why it was deprecated.
# Never delete an entry here without replacing it with a deprecation: a silent
# removal is exactly the drift this registry is meant to prevent.
RULE_FREEZE: dict[str, dict] = {
    # Hard safety gates: frozen as-is, no merge, no rename.
    "FAR": {
        "status": "active", "canonical": None, "family": "safety",
        "reason": "unknown/unverified POI is unsafe; hard safety gate, "
                  "kept untouched",
    },
    "PROFILE_SAFE": {
        "status": "active", "canonical": None, "family": "safety",
        "reason": "allergy/must_avoid/accessibility re-checked on the final "
                  "plan (defence in depth behind profile_filter.hard_filter)",
    },
    "VROH": {
        "status": "active", "canonical": None, "family": "hours",
        "reason": "opening hours / open-status safety; hard, kept untouched",
    },
    "ETB": {
        "status": "active", "canonical": None, "family": "time-window",
        "reason": "within-day deadline = min(end_time, return_time); hard, "
                  "kept untouched (return_time is never stretched)",
    },
    "BCS": {
        "status": "active", "canonical": None, "family": "budget",
        "reason": "total cost <= budget; one formula (`plan_cost`), hard",
    },
    "B3": {
        "status": "active", "canonical": None, "family": "transit",
        "reason": "every consecutive gap fits the matrix minutes; a missing "
                  "cell is infeasible, never 0/haversine; hard",
    },
    # Mirrors: aggregates over the rules above, never new constraints.
    "TCS": {
        "status": "active", "canonical": None, "family": "mirror",
        "reason": "time mirror over VROH/B3/ETB + no-overlap + inside "
                  "[start, deadline]; aggregate, adds no own rule",
    },
    "HCS": {
        "status": "active", "canonical": None, "family": "mirror",
        "reason": "fail-closed hard mirror (incl. must_visit/avoid); the "
                  "hard-vs-hard conflict guard stays untouched",
    },
    # Sequence / quota groups.
    "A1": {
        "status": "active", "canonical": None, "family": "meal-slot",
        "reason": "at most one restaurant per meal slot; the canonical "
                  "slot-count rule",
    },
    "CAFE_CAP": {
        "status": "active", "canonical": None, "family": "daily-count",
        "reason": "canonical cafe quota (1/day, 2 across dayparts with a "
                  "cafe need, never 3)",
    },
    "CATEGORY_CAP": {
        "status": "active", "canonical": None, "family": "daily-count",
        "reason": "canonical non-food cap (one per category per day); meals "
                  "are exempt (A1/CAFE_CAP)",
    },
    "NO_CONSECUTIVE": {
        "status": "active", "canonical": None, "family": "adjacency",
        "reason": "canonical adjacency rule: no two back-to-back POIs of the "
                  "same category; the shared scan every duplicate reads",
    },
    "NO_ADJACENT_FOOD": {
        "status": "deprecated", "canonical": "NO_CONSECUTIVE",
        "family": "adjacency",
        "reason": "strict subset of NO_CONSECUTIVE (both read `poi_category`); "
                  "kept as a named reporting view computed by the same scan "
                  "with only='restaurant'",
    },
    "REST_FOLLOWS_LUNCH": {
        "status": "active", "canonical": None, "family": "rest",
        "reason": "canonical siesta rule: start at lunch end, length by pace; "
                  "one definition (`rest_rule_violation`) for gate+validator. An "
                  "all-day stop through the lunch window is the lunch, eaten and "
                  "rested on site (`soft_rules.lunch_on_site`)",
    },
    # Soft layer (soft_rules.py); statuses live here so there is ONE registry.
    "F1": {
        "status": "active", "canonical": None, "family": "variety",
        "reason": ">=1 food AND >=1 sightseeing per day; SOFT (reported, "
                  "never fail-closes)",
    },
    "TIME_FIT": {
        "status": "active", "canonical": None, "family": "time-fit",
        "reason": "a stop at an hour it makes sense, by category; SOFT (the "
                  "solver windows own it, the ladder may relax it for a wish)",
    },
    "DINNER": {
        "status": "active", "canonical": None, "family": "meal-slot",
        "reason": "a planned day through dinner has one; SOFT (the ladder drops "
                  "it, with a warning, when money or hours cannot hold it)",
    },
    "A2": {
        "status": "active", "canonical": None, "family": "meal-spacing",
        "reason": "canonical meal spacing: restaurants <2.5h apart (START to "
                  "START); soft pair penalty + optimizer objective",
    },
    "B1": {
        "status": "deprecated", "canonical": "NO_CONSECUTIVE",
        "family": "adjacency",
        "reason": "soft mirror of hard NO_CONSECUTIVE; survives only as the "
                  "optimizer edge weight, not as a second adjacency rule",
    },
    "B2": {
        "status": "deprecated", "canonical": ("CATEGORY_CAP", "CAFE_CAP"),
        "family": "daily-count",
        "reason": "day-level counting is owned by CATEGORY_CAP (cap 1) and "
                  "CAFE_CAP (cap 2); B2 survives as a report-only penalty for "
                  "the uncapped types (bar/spa/...)",
    },
    "E2": {
        "status": "active", "canonical": None, "family": "time-fit",
        "reason": "bar/nightlife before 17:00; unique (VROH only sees POI "
                  "hours), soft rank penalty",
    },
}

ACTIVE_RULES = tuple(name for name, meta in RULE_FREEZE.items()
                     if meta["status"] == "active")
DEPRECATED_RULES = tuple(name for name, meta in RULE_FREEZE.items()
                         if meta["status"] == "deprecated")


def rule_status(name: str) -> str:
    """`RULE_FREEZE` lookup: "active" / "deprecated" (KeyError if unknown)."""
    return RULE_FREEZE[name]["status"]


def is_deprecated(name: str) -> bool:
    return rule_status(name) == "deprecated"


def freeze_report() -> dict:
    """Registry as a report: {"active", "deprecated", "families", "rules"}."""
    families: dict[str, list[str]] = {}
    for name, meta in RULE_FREEZE.items():
        families.setdefault(meta["family"], []).append(name)
    return {"active": list(ACTIVE_RULES),
            "deprecated": list(DEPRECATED_RULES),
            "families": families,
            "rules": {name: dict(meta) for name, meta in RULE_FREEZE.items()}}


def freeze_drift(itinerary: dict, trip: dict, pois: dict,
                 matrix: dict) -> list[str]:
    """Deprecated rules that failed while their canonical owner passed.

    Must always be empty (a deprecated rule is computed FROM its canonical
    implementation). Exposed as an audit hook for tests/review instead of
    being enforced inside the request path.
    """
    results = {name: fn(itinerary, trip, pois, matrix) for name, fn in CHECKS}
    drift = []
    for name in DEPRECATED_RULES:
        if name not in results or results[name]["passed"]:
            continue
        owners = RULE_FREEZE[name]["canonical"] or ()
        owners = (owners,) if isinstance(owners, str) else tuple(owners)
        if any(not results.get(owner, {"passed": True})["passed"]
               for owner in owners):
            continue
        drift.append(name)
    return drift


def report(itinerary: dict, trip: dict, pois: dict, matrix: dict) -> dict:
    """Full gate report for one itinerary (select / repair share this).

    {"passed", "failed", "soft_failed", "deprecated_failed", "score",
    "checks", "scores"}.
    `passed`/`failed` are HARD only (fail-closed); soft checks (F1) land in
    `soft_failed`. `deprecated_failed` names the HARD failures whose rule is
    marked deprecated in `RULE_FREEZE` (today only NO_ADJACENT_FOOD): they
    stay in `failed` for API/report compatibility, and are always implied by
    their canonical owner, never an extra constraint. `score` is the mean
    canonical score over ALL checks.
    """
    results = {name: fn(itinerary, trip, pois, matrix) for name, fn in CHECKS}
    # Taste rules (CATEGORY_CAP, NO_CONSECUTIVE) are soft unless the trip asks
    # for them: reported in `soft_failed`, never fail-closing (soft_rules).
    soft = soft_checks(SOFT_CHECKS, trip)
    failed = [name for name, res in results.items()
              if not res["passed"] and name not in soft]
    soft_failed = [name for name, res in results.items()
                   if not res["passed"] and name in soft]
    deprecated_failed = [name for name in failed if is_deprecated(name)]
    return {
        "passed": not failed,
        "failed": failed,
        "soft_failed": soft_failed,
        "deprecated_failed": deprecated_failed,
        "score": round(sum(res["score"] for res in results.values())
                       / len(results), 4),
        "checks": {name: res["passed"] for name, res in results.items()},
        "scores": {name: res["score"] for name, res in results.items()},
    }
