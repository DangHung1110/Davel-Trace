"""J's features read off a finished day (`objective.features`): the gaps of the review.

Until 26/11 `features` took T2 (time-of-day state and rain) and T7 (the siesta) from
its caller, which no caller had for a finished plan. A2 now charges only restaurant
pairs at every distance, consistently in the solver and features. Its J must be what
CP-SAT maximised, and it could not describe the day a judge sees (`profiles._polished`
re-times the solver's day). Every solver-parity test below fails on that version.
Small synthetic days solved to optimality on one worker, like test_objective_v1.
"""

from __future__ import annotations

import os
import sys
import unittest

sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "..")))

from BE.app.services import objective  # noqa: E402
from BE.app.services.optimizer import StubPOI, StubTrip, optimize  # noqa: E402
from BE.common import to_min  # noqa: E402

MEALS = ((10 * 60 + 30, 14 * 60), (17 * 60, 21 * 60))
BANDS = [(8 * 60, 12 * 60), (12 * 60, 18 * 60)]


def _poi(pid, group, zone, score, restaurant=False, visit=60, windows=None, booking=False):
    wins = windows or ((7 * 60, 21 * 60),)
    return StubPOI(pid, visit_min=visit, open_min=wins[0][0], close_min=wins[-1][1],
                   score=score, restaurant=restaurant,
                   category="restaurant" if restaurant else group,
                   windows=tuple(wins) if len(wins) > 1 else (),
                   group="" if restaurant else group, zone=zone, booking=booking)


def _travel(pois, same=10, cross=30):
    return {(a.poi_id, b.poi_id): same if a.zone == b.zone else cross
            for a in pois for b in pois if a.poi_id != b.poi_id}


def _spec(**kw):
    base = dict(w=objective.weights("v1"), k0=6, pace=2, food_tour=False,
                strict=frozenset(), breakfast=False)
    base.update(kw)
    return objective.Spec(**base)


def _solve(pois, travel, spec, start=8 * 60, end=18 * 60, **kw):
    out = optimize(pois, travel, StubTrip(start, end, origin_id=None), workers=1,
                   timeout_s=30, objective=spec, **kw)
    assert out["status"] == "optimal", out.get("status")
    return out


def _acts_min(out):
    return [{"poi_id": a["poi_id"], "start": to_min(a["start"])}
            for a in out["itinerary"]["activities"]]


def _model_j(out):
    return out["objective"] / (1000.0 * out["unit"])


def _wet_day():
    pois = [
        _poi("museum", "history", "trung_tam", 4.0),
        _poi("beach", "beach", "son_tra", 5.0),
        _poi("view", "viewpoint", "son_tra", 3.0, windows=((13 * 60, 17 * 60),)),
        _poi("lunch", "", "trung_tam", 3.5, restaurant=True, windows=MEALS),
    ]
    scores = {("museum", 0): 1.2, ("museum", 1): 0.9, ("beach", 0): 1.1, ("beach", 1): 0.6,
              ("view", 0): 1.0, ("view", 1): 1.0}
    costs = {("beach", 1): 1.2, ("view", 1): 1.2}    # the afternoon is wet
    return pois, _travel(pois), scores, costs


class TestStateAndRain(unittest.TestCase):
    def _check(self, spec):
        pois, travel, scores, costs = _wet_day()
        out = _solve(pois, travel, spec, must_visit=["view"], state_bands=BANDS,
                     state_score=scores, state_cost=costs)
        f = objective.features(_acts_min(out), {p.poi_id: p for p in pois}, travel, spec,
                               8 * 60, 18 * 60, bands=BANDS, state_scores=scores,
                               state_costs=costs)
        self.assertGreater(f["rain"], 0.0)       # the must-visit viewpoint is open air
        self.assertNotEqual(f["state"], 0.0)
        self.assertAlmostEqual(_model_j(out), objective.objective_value(f, spec), delta=0.01)

    def test_solver_objective_equals_features_with_state_and_rain(self):
        self._check(_spec(k0=4))

    def test_the_solver_reads_the_rain_weight(self):
        self._check(_spec(k0=4, w={**objective.weights("v1"), "w_rain": 0.25}))

    def test_a_weights_file_without_w_rain_keeps_the_old_rain_cost(self):
        w = {k: v for k, v in objective.weights("v1").items() if k != "w_rain"}
        self.assertEqual(_spec(w=w).rain_weight(), 1.0)


class TestSiesta(unittest.TestCase):
    def _day(self):
        pois = [
            _poi("temple", "religious", "son_tra", 4.0),
            _poi("museum", "history", "trung_tam", 4.4),
            _poi("cafe", "cafe", "trung_tam", 2.0, visit=45),
            _poi("lunch", "", "trung_tam", 3.5, restaurant=True, windows=MEALS),
        ]
        return pois, _travel(pois)

    def test_solver_objective_equals_features_with_a_siesta(self):
        pois, travel = self._day()
        spec = _spec(k0=3, pace=1)
        out = _solve(pois, travel, spec, rest_after_lunch=60)
        self.assertTrue(out["rest_taken"])
        f = objective.features(_acts_min(out), {p.poi_id: p for p in pois}, travel, spec,
                               8 * 60, 18 * 60, rest_minutes=60)
        self.assertGreater(f["rest"], 0.0)
        self.assertAlmostEqual(_model_j(out), objective.objective_value(f, spec), delta=0.01)

    def test_a_stop_inside_the_siesta_ends_it(self):
        pois, travel = self._day()
        stubs = {p.poi_id: p for p in pois}
        spec = _spec(k0=3, pace=1)
        free = [{"poi_id": "museum", "start": 9 * 60}, {"poi_id": "lunch", "start": 12 * 60},
                {"poi_id": "temple", "start": 14 * 60 + 10}]
        busy = free[:2] + [{"poi_id": "temple", "start": 13 * 60 + 30}]
        rest = [objective.features(acts, stubs, travel, spec, 8 * 60, 18 * 60,
                                   rest_minutes=60)["rest"] for acts in (free, busy)]
        self.assertGreater(rest[0], 0.0)
        self.assertEqual(rest[1], 0.0)

    def test_a_strict_siesta_is_a_constraint_not_a_bonus(self):
        pois, travel = self._day()
        spec = _spec(k0=3, pace=1, strict=frozenset({"REST_FOLLOWS_LUNCH"}))
        acts = [{"poi_id": "museum", "start": 9 * 60}, {"poi_id": "lunch", "start": 12 * 60},
                {"poi_id": "temple", "start": 14 * 60 + 10}]
        f = objective.features(acts, {p.poi_id: p for p in pois}, travel, spec,
                               8 * 60, 18 * 60, rest_minutes=60)
        self.assertEqual(f["rest"], 0.0)


class TestIdlePenalty(unittest.TestCase):
    def test_v2_candidate_b_changes_only_wait_and_tau(self):
        v1 = objective.weights("v1")
        candidate = objective.weights("v2_candidate_b")
        self.assertEqual({k for k in v1 if k not in {"version", "note"}
                          and v1[k] != candidate[k]}, {"w_wait", "tau"})
        self.assertEqual(objective.mode(), "v1")

    def test_forty_minute_unexplained_gap_costs_forty_times_w_wait(self):
        pois = [_poi("a", "history", "trung_tam", 4.0, visit=60,
                     windows=((8 * 60, 9 * 60),)),
                _poi("b", "beach", "son_tra", 3.0, visit=60,
                     windows=((10 * 60 + 2, 11 * 60 + 2),))]
        travel = _travel(pois, same=0, cross=10)
        w = dict(objective.weights("v1"), w_wait=0.022800713704229123)
        spec = _spec(w=w)
        out = _solve(pois, travel, spec, start=8 * 60, end=12 * 60,
                     must_visit=["a", "b"])
        acts = _acts_min(out)
        f = objective.features(acts, {p.poi_id: p for p in pois}, travel, spec,
                               8 * 60, 12 * 60)
        self.assertEqual(f["wait"], 40)
        self.assertAlmostEqual(spec.coef("w_wait") * f["wait"],
                               40 * spec.coef("w_wait"))
        self.assertAlmostEqual(_model_j(out), objective.objective_value(f, spec), delta=0.01)

    def test_pace_one_sixty_minute_midday_break_is_not_idle(self):
        pois = [_poi("lunch", "", "trung_tam", 3.5, restaurant=True,
                     windows=((11 * 60, 12 * 60),)),
                _poi("temple", "religious", "trung_tam", 4.0,
                     windows=((13 * 60, 14 * 60),))]
        travel = _travel(pois, same=10, cross=10)
        spec = _spec(pace=1, w={**objective.weights("v1"), "w_wait": 0.02})
        out = _solve(pois, travel, spec, start=11 * 60, end=16 * 60,
                     rest_after_lunch=60, must_visit=["lunch", "temple"])
        acts = _acts_min(out)
        f = objective.features(acts, {p.poi_id: p for p in pois}, travel, spec,
                               11 * 60, 16 * 60, rest_minutes=60)
        self.assertEqual(f["wait"], 0)
        self.assertAlmostEqual(_model_j(out), objective.objective_value(f, spec), delta=0.01)

    def test_main_meal_at_window_open_does_not_charge_prior_gap(self):
        pois = [_poi("museum", "history", "trung_tam", 4.0, visit=60,
                     windows=((15 * 60 + 48, 16 * 60 + 48),)),
                _poi("dinner", "", "trung_tam", 3.5, restaurant=True,
                     windows=((17 * 60 + 30, 21 * 60),))]
        travel = _travel(pois, same=10, cross=10)
        spec = _spec(w={**objective.weights("v1"), "w_wait": 0.02})
        out = _solve(pois, travel, spec, start=15 * 60 + 48, end=21 * 60,
                     must_visit=["museum", "dinner"])
        f = objective.features(_acts_min(out), {p.poi_id: p for p in pois}, travel,
                               spec, 15 * 60 + 48, 21 * 60)
        self.assertEqual(f["wait"], 0)
        self.assertAlmostEqual(_model_j(out), objective.objective_value(f, spec), delta=0.01)

    def test_meal_opening_exempts_only_thirty_of_a_long_gap(self):
        pois = [_poi("museum", "history", "trung_tam", 4.0, visit=60,
                     windows=((13 * 60 + 38, 14 * 60 + 38),)),
                _poi("dinner", "", "trung_tam", 3.5, restaurant=True,
                     windows=((17 * 60 + 30, 21 * 60),))]
        travel = _travel(pois, same=10, cross=10)
        spec = _spec(w={**objective.weights("v1"), "w_wait": 0.02})
        out = _solve(pois, travel, spec, start=13 * 60 + 38, end=21 * 60,
                     must_visit=["museum", "dinner"])
        f = objective.features(_acts_min(out), {p.poi_id: p for p in pois}, travel,
                               spec, 13 * 60 + 38, 21 * 60)
        self.assertEqual(f["wait"], 120)
        self.assertAlmostEqual(f["wait"] * spec.coef("w_wait"), 120 * 0.02)
        self.assertAlmostEqual(_model_j(out), objective.objective_value(f, spec), delta=0.01)

    def test_breakfast_window_open_is_not_a_main_meal_exemption(self):
        pois = [_poi("museum", "history", "trung_tam", 4.0, visit=30,
                     windows=((5 * 60 + 30, 6 * 60),)),
                _poi("breakfast", "", "trung_tam", 3.5, restaurant=True,
                     windows=((6 * 60 + 30, 8 * 60),))]
        travel = _travel(pois, same=10, cross=10)
        spec = _spec(breakfast=True)
        acts = [{"poi_id": "museum", "start": 5 * 60 + 30},
                {"poi_id": "breakfast", "start": 6 * 60 + 30}]
        f = objective.features(acts, {p.poi_id: p for p in pois}, travel, spec,
                               5 * 60 + 30, 10 * 60)
        self.assertEqual(f["wait"], 8)

    def test_lunch_rest_is_not_charged_as_idle(self):
        pois = [_poi("museum", "history", "trung_tam", 4.4),
                _poi("lunch", "", "trung_tam", 3.5, restaurant=True, windows=MEALS),
                _poi("temple", "religious", "trung_tam", 4.0)]
        travel = _travel(pois, same=10, cross=10)
        spec = _spec(w={**objective.weights("v1"), "w_wait": 0.02})
        out = _solve(pois, travel, spec, rest_after_lunch=60,
                     must_visit=["museum", "lunch", "temple"])
        acts = _acts_min(out)
        f = objective.features(acts, {p.poi_id: p for p in pois}, travel, spec,
                               8 * 60, 18 * 60, rest_minutes=60)
        self.assertTrue(objective.rest_taken(acts, {p.poi_id: p for p in pois},
                                             spec, 60))
        self.assertAlmostEqual(_model_j(out), objective.objective_value(f, spec), delta=0.01)

    def test_v1_zero_wait_weight_keeps_fixed_plans(self):
        for start, end, must in ((8 * 60, 18 * 60, ["museum"]),
                                 (8 * 60, 18 * 60, ["museum", "lunch"]),
                                 (8 * 60, 21 * 60, ["museum", "lunch", "dinner"])):
            pois = [_poi("museum", "history", "trung_tam", 4.4),
                    _poi("lunch", "", "trung_tam", 3.5, restaurant=True,
                         windows=MEALS),
                    _poi("dinner", "", "trung_tam", 3.4, restaurant=True,
                         windows=MEALS)]
            travel = _travel(pois)
            w = objective.weights("v1")
            with_term = _solve(pois, travel, _spec(w=w), start=start, end=end,
                               must_visit=must)
            without_key = _solve(pois, travel, _spec(w={k: v for k, v in w.items()
                                                         if k != "w_wait"}),
                                 start=start, end=end, must_visit=must)
            self.assertEqual(_acts_min(with_term), _acts_min(without_key))


class TestMealPairs(unittest.TestCase):
    def test_lunch_and_dinner_pay_what_the_solver_charges(self):
        pois = [
            _poi("museum", "history", "trung_tam", 4.4),
            _poi("bridge", "outdoor_urban", "trung_tam", 3.0, visit=30),
            _poi("lunch", "", "trung_tam", 3.5, restaurant=True, windows=MEALS),
            _poi("dinner", "", "trung_tam", 3.4, restaurant=True, windows=MEALS),
        ]
        travel = _travel(pois)
        spec = _spec(k0=4)
        out = _solve(pois, travel, spec, end=21 * 60, must_visit=["lunch", "dinner"])
        f = objective.features(_acts_min(out), {p.poi_id: p for p in pois}, travel, spec,
                               8 * 60, 21 * 60)
        self.assertEqual(f["meal_far"], 1.0)     # the two meals are hours apart
        self.assertAlmostEqual(_model_j(out), objective.objective_value(f, spec), delta=0.01)

    def test_a_class_is_the_meal_of_the_slot_it_overlaps(self):
        pois = [
            _poi("class", "cooking_class", "trung_tam", 4.0, visit=150,
                 windows=((9 * 60, 11 * 60 + 30),), booking=True),
            _poi("lunch", "", "trung_tam", 3.5, restaurant=True,
                 windows=((12 * 60, 13 * 60 + 30),)),
            _poi("museum", "history", "trung_tam", 4.4),
        ]
        travel = _travel(pois)
        spec = _spec(k0=4)
        out = _solve(pois, travel, spec, must_visit=["class", "lunch"])
        f = objective.features(_acts_min(out), {p.poi_id: p for p in pois}, travel, spec,
                               8 * 60, 18 * 60)
        self.assertEqual(f["meal_crowd"], 1.0)   # 09:00-11:30 class + 12:00 lunch, one slot
        self.assertAlmostEqual(_model_j(out), objective.objective_value(f, spec), delta=0.01)


class TestShownTimes(unittest.TestCase):
    def test_features_follow_the_times_a_plan_shows(self):
        stubs = {p.poi_id: p for p in (_poi("museum", "history", "trung_tam", 4.0),
                                        _poi("dinner", "", "trung_tam", 3.5, restaurant=True,
                                             windows=MEALS))}
        travel = _travel(list(stubs.values()))
        scores = {("museum", 0): 1.2, ("museum", 1): 0.7}
        spec = _spec()
        solver = [{"poi_id": "museum", "start": 10 * 60}, {"poi_id": "dinner", "start": 17 * 60 + 40}]
        shown = [{"poi_id": "museum", "start": 15 * 60 + 30}, {"poi_id": "dinner", "start": 17 * 60 + 20}]
        raw, seen = (objective.features(acts, stubs, travel, spec, 8 * 60, 21 * 60,
                                        bands=BANDS, state_scores=scores)
                     for acts in (solver, shown))
        self.assertGreater(raw["meal"], seen["meal"])     # 17:20 is before the dinner window
        self.assertGreater(raw["state"], seen["state"])   # the museum left its good band

    def test_shown_acts_reads_a_plan(self):
        acts = objective.shown_acts([{"poi_id": "a", "start": "09:15", "end": "10:00"},
                                     {"kind": "note"}, {"poi_id": "b", "start": 600}])
        self.assertEqual(acts, [{"poi_id": "a", "start": 555, "end": 600},
                                {"poi_id": "b", "start": 600}])

    def test_features_name_every_term_once(self):
        self.assertEqual(len(objective.FEATURES), len(set(objective.FEATURES)))
        stubs = {"a": _poi("a", "beach", "son_tra", 1.0)}
        f = objective.features([{"poi_id": "a", "start": 9 * 60}], stubs, {}, _spec(),
                               8 * 60, 18 * 60)
        self.assertEqual(set(f), set(objective.FEATURES))


class TestIdleMinutes(unittest.TestCase):
    """`wait` (step 2b): idle minutes between stops, measured for the pilot only."""

    def _day(self):
        pois = [_poi("museum", "history", "trung_tam", 4.0),
                _poi("lunch", "", "trung_tam", 3.5, restaurant=True, windows=MEALS),
                _poi("temple", "religious", "trung_tam", 3.0)]
        return {p.poi_id: p for p in pois}, _travel(pois)  # 10-minute legs, one zone

    def test_a_hole_before_lunch_is_idle_the_ride_and_the_overhead_are_not(self):
        stubs, travel = self._day()
        # museum 09:00-10:00, then 10 minutes of riding + the 12-minute stop overhead
        acts = [{"poi_id": "museum", "start": 9 * 60}, {"poi_id": "lunch", "start": 11 * 60}]
        self.assertEqual(objective.idle_minutes(acts, stubs, travel), 38)
        tight = [acts[0], {"poi_id": "lunch", "start": 10 * 60 + 22}]
        self.assertEqual(objective.idle_minutes(tight, stubs, travel), 0)

    def test_the_siesta_after_lunch_is_not_idle(self):
        stubs, travel = self._day()
        acts = [{"poi_id": "lunch", "start": 12 * 60}, {"poi_id": "temple", "start": 14 * 60 + 10}]
        self.assertEqual(objective.idle_minutes(acts, stubs, travel, rest_minutes=60), 10)
        self.assertEqual(objective.idle_minutes(acts, stubs, travel), 48)

    def test_meal_at_window_open_exempts_at_most_thirty_minutes(self):
        stubs, travel = self._day()
        spec = _spec()
        acts = [{"poi_id": "museum", "start": 9 * 60}, {"poi_id": "lunch", "start": 11 * 60}]
        f = objective.features(acts, stubs, travel, spec, 8 * 60, 18 * 60)
        self.assertEqual(f["wait"], 8)
        self.assertEqual(spec.coef("w_wait"), 0.0)
        self.assertEqual(objective.objective_value(f, spec),
                         objective.objective_value({**f, "wait": 0.0}, spec))


class TestDisplayedDurations(unittest.TestCase):
    def test_stretched_visit_reads_state_and_rain_at_displayed_quartiles(self):
        stub = _poi("museum", "history", "center", 4, visit=60)
        acts = objective.shown_acts([{"poi_id": "museum", "start": "08:00", "end": "10:00"}])
        f = objective.features(acts, {"museum": stub}, {}, _spec(), 480, 1080,
                               bands=[(540, 600)], state_scores={("museum", 0): 0},
                               state_costs={("museum", 0): .8})
        self.assertEqual(f["state"], -.5)
        self.assertEqual(f["rain"], .4)

    def test_stretched_lunch_delays_the_siesta(self):
        stubs = {"lunch": _poi("lunch", "", "center", 3, restaurant=True, visit=30),
                 "museum": _poi("museum", "history", "center", 4)}
        acts = objective.shown_acts([
            {"poi_id": "lunch", "start": "12:00", "end": "13:00"},
            {"poi_id": "museum", "start": "13:45", "end": "14:45"}])
        self.assertFalse(objective.rest_taken(acts, stubs, _spec(), 60))
        acts[1].update(start=14 * 60, end=15 * 60)
        self.assertTrue(objective.rest_taken(acts, stubs, _spec(), 60))

    def test_stretched_visit_is_not_waiting(self):
        stubs = {"museum": _poi("museum", "history", "center", 4, visit=60),
                 "lunch": _poi("lunch", "", "center", 3, restaurant=True)}
        acts = objective.shown_acts([
            {"poi_id": "museum", "start": "09:00", "end": "10:30"},
            {"poi_id": "lunch", "start": "11:00", "end": "12:00"}])
        self.assertEqual(objective.idle_minutes(acts, stubs, {("museum", "lunch"): 10}), 8)

    def test_distant_pairs_are_measured_without_changing_j(self):
        stubs = {p: _poi(p, "", "center", 4, restaurant=True) for p in ("lunch", "dinner")}
        f = objective.features([{"poi_id": "lunch", "start": 720},
                                {"poi_id": "dinner", "start": 1080}],
                               stubs, {}, _spec(), 480, 1260)
        self.assertEqual(f["meal_far"], 1)
        self.assertEqual(objective.objective_value(f, _spec()),
                         objective.objective_value({**f, "meal_far": 0}, _spec()))


class TestStartSlack(unittest.TestCase):
    def test_two_hour_late_start_costs_120_w_start_and_v1_is_free(self):
        stub = _poi("late", "nature", "center", 4,
                    windows=((10 * 60, 12 * 60),))
        acts = [{"poi_id": "late", "start": 10 * 60}]
        base = objective.weights("v1")
        v1 = _spec(w=base)
        learned = _spec(w={**base, "w_start": .02})
        f_v1 = objective.features(acts, {"late": stub}, {}, v1, 8 * 60, 12 * 60)
        f = objective.features(acts, {"late": stub}, {}, learned, 8 * 60, 12 * 60)
        self.assertEqual(f["start_slack"], 120)
        self.assertEqual(f["start_slack"] * learned.coef("w_start"), 120 * .02)
        self.assertEqual(objective.objective_value(f_v1, v1),
                         objective.objective_value({**f_v1, "start_slack": 0}, v1))

    def test_solver_charges_start_slack_with_feature_parity(self):
        stub = _poi("late", "nature", "center", 4,
                    windows=((10 * 60, 12 * 60),))
        spec = _spec(w={**objective.weights("v1"), "w_start": .02})
        out = _solve([stub], {}, spec, start=8 * 60, end=12 * 60,
                     must_visit=["late"])
        acts = _acts_min(out)
        f = objective.features(acts, {"late": stub}, {}, spec, 8 * 60, 12 * 60)
        self.assertEqual(f["start_slack"], 120)
        self.assertAlmostEqual(_model_j(out), objective.objective_value(f, spec), delta=0.01)


class TestCandidateE(unittest.TestCase):
    def test_v1_keeps_meal_and_end_terms_disabled(self):
        spec = objective.build_spec({"meals": True, "start_time": "08:00",
                                     "end_time": "22:00"}, w=objective.weights("v1"))
        self.assertEqual(spec.coef("w_end"), 0)
        self.assertEqual(spec.coef("w_end_hinge"), 0)
        self.assertEqual(spec.coef("meal_missing_penalty"), 0)
        self.assertEqual(spec.coef("repeat_cap_penalty"), 0)
        self.assertEqual(spec.coef("time_window_penalty"), 0)
        self.assertEqual(spec.coef("ride_cap_penalty"), 0)
        self.assertEqual(objective.required_main_meals(spec, 8 * 60, 22 * 60), [])

    def test_required_meal_penalty_only_applies_to_fully_covered_requested_windows(self):
        base = objective.weights("v1")
        required = _spec(w={**base, "meal_required": True,
                            "meal_missing_penalty": 100.0}, meals_requested=True)
        museum = _poi("museum", "history", "center", 4)
        acts = [{"poi_id": "museum", "start": 9 * 60, "end": 10 * 60}]
        covered = objective.features(acts, {"museum": museum}, {}, required, 8 * 60, 18 * 60)
        self.assertEqual(covered["meal_missing"], 1)
        self.assertEqual(objective.objective_value(covered, required),
                         objective.objective_value({**covered, "meal_missing": 0}, required) - 100)

        partial = objective.features(acts, {"museum": museum}, {}, required, 8 * 60, 12 * 60 + 30)
        self.assertEqual(partial["meal_missing"], 0)
        legacy = _spec(w=base, meals_requested=True)
        unchanged = objective.features(acts, {"museum": museum}, {}, legacy, 8 * 60, 18 * 60)
        self.assertEqual(unchanged["meal_missing"], 0)

    def test_e3_requires_meal_on_a_sixty_minute_partial_window_only(self):
        e3 = _spec(w={**objective.weights("v1"), "meal_required": True,
                      "meal_required_min_overlap": 60,
                      "meal_missing_penalty": 100.0}, meals_requested=True)
        self.assertEqual(objective.required_main_meals(e3, 7 * 60, 12 * 60),
                         [("lunch", 11 * 60, 13 * 60)])
        self.assertEqual(objective.required_main_meals(e3, 7 * 60, 11 * 60 + 30), [])
        self.assertEqual(objective.required_main_meals(e3, 13 * 60, 18 * 60), [])

        # E2 does not carry the overlap key, so partial windows keep old behavior.
        e2 = _spec(w={**objective.weights("v1"), "meal_required": True,
                      "meal_missing_penalty": 100.0}, meals_requested=True)
        self.assertEqual(objective.required_main_meals(e2, 7 * 60, 12 * 60), [])

    def test_short_day_meal_penalty_and_available_lunch_match_solver(self):
        spec = _spec(w={**objective.weights("v1"), "meal_required": True,
                        "meal_required_min_overlap": 60,
                        "meal_missing_penalty": 100.0}, meals_requested=True)
        museum = _poi("museum", "history", "center", 4)
        out = _solve([museum], {}, spec, start=7 * 60, end=12 * 60)
        f = objective.features(_acts_min(out), {"museum": museum}, {}, spec,
                               7 * 60, 12 * 60)
        self.assertEqual(f["meal_missing"], 1)
        self.assertAlmostEqual(_model_j(out), objective.objective_value(f, spec), delta=0.01)

        lunch = _poi("lunch", "", "center", 1, restaurant=True,
                     windows=((11 * 60, 12 * 60),))
        pois = [museum, lunch]
        travel = _travel(pois)
        served = _solve(pois, travel, spec, start=7 * 60, end=12 * 60)
        acts = _acts_min(served)
        f = objective.features(acts, {p.poi_id: p for p in pois}, travel, spec,
                               7 * 60, 12 * 60)
        self.assertEqual(f["meal_missing"], 0)
        self.assertAlmostEqual(_model_j(served), objective.objective_value(f, spec), delta=0.01)

    def test_end_hinge_feature_uses_profile_threshold_and_objective_weight(self):
        poi = _poi("museum", "history", "center", 4)
        acts = [{"poi_id": "museum", "start": 9 * 60, "end": 10 * 60}]
        spec = _spec(w={**objective.weights("v1"), "w_end_hinge": .01,
                        "end_hinge_min": 120})
        features = objective.features(acts, {"museum": poi}, {}, spec, 8 * 60, 18 * 60)
        self.assertEqual(features["end_slack"], 8 * 60)
        self.assertEqual(features["end_slack_hinge"], 6 * 60)
        free = objective.objective_value({**features, "end_slack_hinge": 0}, spec)
        self.assertAlmostEqual(objective.objective_value(features, spec), free - 3.6)

        slow = _spec(w={**spec.w}, pace=1)
        slow_features = objective.features(acts, {"museum": poi}, {}, slow, 8 * 60, 18 * 60)
        self.assertEqual(slow_features["end_slack_hinge"], 5 * 60)

    def test_end_hinge_solver_matches_features_and_uses_fixed_visit_duration(self):
        spec = _spec(w={**objective.weights("v1"), "w_end_hinge": .01,
                        "end_hinge_min": 120})
        poi = _poi("museum", "history", "center", 4, visit=60,
                    windows=((8 * 60, 9 * 60),))
        travel = {("home", "museum"): 0, ("museum", "home"): 30}
        out = optimize([poi], travel, StubTrip(8 * 60, 18 * 60, origin_id="home"),
                       workers=1, timeout_s=30, objective=spec, must_visit=["museum"])
        self.assertEqual(out["status"], "optimal")
        shown = out["itinerary"]["activities"]
        self.assertEqual(shown[0]["end"], "09:00")
        acts = objective.shown_acts(shown)
        features = objective.features(acts, {"museum": poi}, travel, spec,
                                      8 * 60, 18 * 60, origin_id="home")
        self.assertEqual(features["end_slack"], 8 * 60 + 30)
        self.assertEqual(features["end_slack_hinge"], 8 * 60 + 30 - 120)
        self.assertAlmostEqual(_model_j(out), objective.objective_value(features, spec), delta=0.01)

    def test_missing_meal_penalty_does_not_make_solver_infeasible(self):
        spec = _spec(w={**objective.weights("v1"), "meal_required": True,
                        "meal_missing_penalty": 100.0}, meals_requested=True)
        museum = _poi("museum", "history", "center", 4)
        out = _solve([museum], {}, spec, start=8 * 60, end=18 * 60)
        f = objective.features(_acts_min(out), {"museum": museum}, {}, spec, 8 * 60, 18 * 60)
        self.assertEqual(f["meal_missing"], 1)
        self.assertAlmostEqual(_model_j(out), objective.objective_value(f, spec), delta=0.01)

    def test_required_restaurant_beats_a_sight_and_solver_matches_features(self):
        spec = _spec(w={**objective.weights("v1"), "meal_required": True,
                        "meal_missing_penalty": 100.0}, meals_requested=True)
        museum = _poi("museum", "history", "center", 4)
        lunch = _poi("lunch", "", "center", 1, restaurant=True, windows=MEALS)
        pois = [museum, lunch]
        travel = _travel(pois)
        out = _solve(pois, travel, spec, start=8 * 60, end=18 * 60)
        acts = _acts_min(out)
        f = objective.features(acts, {p.poi_id: p for p in pois}, travel, spec,
                               8 * 60, 18 * 60)
        self.assertEqual(f["meal_missing"], 0)
        self.assertAlmostEqual(_model_j(out), objective.objective_value(f, spec), delta=0.01)

    def test_w_end_uses_last_stop_end_plus_return_ride_and_matches_solver(self):
        spec = _spec(w={**objective.weights("v1"), "w_end": .01})
        poi = _poi("museum", "history", "center", 4, windows=((8 * 60, 9 * 60),))
        travel = {("home", "museum"): 0, ("museum", "home"): 30}
        out = optimize([poi], travel, StubTrip(8 * 60, 18 * 60, origin_id="home"),
                       workers=1, timeout_s=30, objective=spec, must_visit=["museum"])
        self.assertEqual(out["status"], "optimal")
        acts = _acts_min(out)
        f = objective.features(acts, {"museum": poi}, travel, spec, 8 * 60, 18 * 60,
                               origin_id="home")
        self.assertEqual(f["end_slack"], 8 * 60 + 30)
        self.assertAlmostEqual(_model_j(out), objective.objective_value(f, spec), delta=0.01)

    def test_end_slack_is_measured_from_fixed_visit_duration(self):
        spec = _spec(w={**objective.weights("v1"), "w_end": .02})
        poi = _poi("museum", "history", "center", 4, visit=60)
        f = objective.features([{"poi_id": "museum", "start": 9 * 60, "end": 10 * 60}],
                               {"museum": poi}, {}, spec, 8 * 60, 12 * 60)
        self.assertEqual(f["end_slack"], 2 * 60)
        self.assertAlmostEqual(objective.objective_value(f, spec),
                               objective.objective_value({**f, "end_slack": 0}, spec) - 2.4)

    def test_meal_fallback_covers_shifted_day_and_solver_matches_features(self):
        spec = _spec(w={**objective.weights("v1"), "meal_required": True,
                        "meal_required_min_overlap": 60,
                        "meal_required_fallback_min": 240,
                        "meal_missing_penalty": 100}, meals_requested=True)
        self.assertEqual(objective.required_main_meals(spec, 13 * 60, 18 * 60),
                         [("any", 13 * 60, 17 * 60 + 1)])
        lunch = _poi("lunch", "", "center", 1, restaurant=True,
                     windows=((13 * 60, 18 * 60),))
        museum = _poi("museum", "history", "center", 4)
        pois = [lunch, museum]
        travel = _travel(pois)
        out = _solve(pois, travel, spec, start=13 * 60, end=18 * 60)
        acts = _acts_min(out)
        f = objective.features(acts, {p.poi_id: p for p in pois}, travel, spec,
                               13 * 60, 18 * 60)
        self.assertEqual(f["meal_missing"], 0)
        self.assertAlmostEqual(_model_j(out), objective.objective_value(f, spec), delta=0.01)

    def test_e4_repeat_cap_and_same_market_food_feature_with_request_exemption(self):
        cafes = [StubPOI(f"c{i}", score=4, category="cafe", group="cafe") for i in range(3)]
        market = StubPOI("market", score=4, category="market", group="market",
                         kind="market", name="Chợ Cồn")
        food = StubPOI("food", score=4, category="restaurant", restaurant=True,
                       name="Khu ẩm thực Chợ Cồn")
        stubs = {p.poi_id: p for p in cafes + [market, food]}
        acts = [{"poi_id": p.poi_id, "start": 9 * 60 + i * 60}
                for i, p in enumerate(cafes + [market, food])]
        spec = _spec(w={**objective.weights("v1"), "repeat_cap_penalty": 75})
        self.assertEqual(objective.repeat_cap_violations(acts, stubs, spec), 3)
        requested = objective.build_spec(
            {"activities": ["cà phê"], "must_visit": [], "profile": {}},
            w={**objective.weights("v1"), "repeat_cap_penalty": 75})
        self.assertEqual(objective.repeat_cap_violations(acts[:3], stubs, requested), 1)

    def test_e4_soft_repeat_cap_is_solver_feature_parity(self):
        spec = _spec(w={**objective.weights("v1"), "repeat_cap_penalty": 75})
        cafes = [StubPOI(f"c{i}", visit_min=30, open_min=8 * 60, close_min=17 * 60,
                         score=10, category="cafe", group="cafe") for i in range(3)]
        travel = _travel(cafes, same=5)
        out = _solve(cafes, travel, spec, start=8 * 60, end=17 * 60,
                     min_stops=3, max_stops=3)
        acts = _acts_min(out)
        f = objective.features(acts, {p.poi_id: p for p in cafes}, travel, spec,
                               8 * 60, 17 * 60)
        self.assertEqual(f["repeat_cap"], 2)
        self.assertAlmostEqual(_model_j(out), objective.objective_value(f, spec), delta=0.01)

    def test_e4_time_window_penalty_is_soft_and_solver_feature_parity(self):
        spec = _spec(w={**objective.weights("v1"), "time_window_penalty": 75})
        beach = StubPOI("beach", visit_min=60, open_min=20 * 60, close_min=21 * 60,
                        score=5, category="beach", group="beach", kind="beach")
        out = _solve([beach], {}, spec, start=20 * 60, end=21 * 60, min_stops=1)
        acts = _acts_min(out)
        f = objective.features(acts, {"beach": beach}, {}, spec, 20 * 60, 21 * 60)
        self.assertEqual(f["time_window"], 1)
        self.assertAlmostEqual(_model_j(out), objective.objective_value(f, spec), delta=0.01)
        requested = objective.build_spec({"activities": ["tắm biển"], "profile": {}},
                                         w=spec.w)
        self.assertEqual(objective.time_window_rules(beach, requested), ())

    def test_e4_ride_caps_exempt_must_legs_and_match_solver(self):
        weights = {**objective.weights("v1"), "ride_cap_min": {"1": 60, "2": 60, "3": 60},
                   "ride_cap_penalty": 1.0, "long_leg_cap_min": 40}
        spec = _spec(w=weights)
        a = StubPOI("a", visit_min=30, open_min=8 * 60, close_min=12 * 60,
                    score=4, category="park", zone="a")
        b = StubPOI("b", visit_min=30, open_min=8 * 60, close_min=12 * 60,
                    score=4, category="museum", zone="b")
        travel = {("a", "b"): 80, ("b", "a"): 80}
        out = _solve([a, b], travel, spec, start=8 * 60, end=12 * 60,
                     min_stops=2, max_stops=2)
        acts = _acts_min(out)
        f = objective.features(acts, {"a": a, "b": b}, travel, spec, 8 * 60, 12 * 60)
        self.assertEqual(f["ride_cap"], 20)
        self.assertEqual(f["long_leg_cap"], 40)
        self.assertAlmostEqual(_model_j(out), objective.objective_value(f, spec), delta=0.01)

    def test_e4_must_visits_exempt_repeat_and_time_window_penalties(self):
        weights = {**objective.weights("v1"), "repeat_cap_penalty": 75,
                   "time_window_penalty": 75, "ride_cap_min": {"2": 60},
                   "ride_cap_penalty": 1.0, "long_leg_cap_min": 40}
        trip = {"must_visit": ["c1", "c2", "beach"], "profile": {"pace": 2}}
        spec = objective.build_spec(trip, w=weights)
        cafes = [StubPOI(pid, visit_min=30, group="cafe", category="cafe", kind="cafe",
                         name=pid) for pid in ("c1", "c2")]
        beach = StubPOI("beach", visit_min=60, group="beach", category="beach",
                        kind="beach", name="Beach")
        stubs = {p.poi_id: p for p in cafes + [beach]}
        acts = [{"poi_id": "c1", "start": 8 * 60},
                {"poi_id": "c2", "start": 9 * 60},
                {"poi_id": "beach", "start": 20 * 60}]
        self.assertEqual(objective.repeat_cap_violations(acts[:2], stubs, spec), 0)
        self.assertEqual(objective.time_window_violations(acts[2:], stubs, spec), 0)
        f = objective.features(acts, stubs, {("c1", "c2"): 80, ("c2", "beach"): 80},
                               spec, 8 * 60, 21 * 60)
        self.assertEqual(f["ride_cap"], 0)
        self.assertEqual(f["long_leg_cap"], 0)

    def test_e4_end_hinge_weight_changes_only_pace_two_and_three(self):
        weights = {**objective.weights("v1"), "w_end_hinge": .005,
                   "end_hinge_by_pace": {"1": .005, "2": .01, "3": .015}}
        for pace, expected in ((1, .005), (2, .01), (3, .015)):
            spec = objective.build_spec({"profile": {"pace": pace}}, w=weights)
            self.assertEqual(objective.end_hinge_weight(spec), expected)

    def test_e4_vegetarian_meal_uses_existing_dish_tag_and_solver_parity(self):
        weights = {**objective.weights("v1"), "meal_required": True,
                   "meal_required_min_overlap": 60, "meal_missing_penalty": 100,
                   "vegetarian_missing_penalty": 100}
        spec = objective.build_spec({"meals": True, "food_prefs": ["chay"],
                                     "start_time": "07:00", "end_time": "12:00",
                                     "profile": {}}, w=weights)
        nonveg = StubPOI("meat", visit_min=60, open_min=11 * 60, close_min=12 * 60,
                         score=10, restaurant=True, category="restaurant")
        runtime_veg = objective.stub_keys({"poi_id": "veg", "cat": "restaurant",
                                           "dishes": ["m\u00f3n chay"], "tags": ["restaurant"]})
        veg = StubPOI("veg", visit_min=60, open_min=11 * 60, close_min=12 * 60,
                      score=1, restaurant=True, category="restaurant", **runtime_veg)
        travel = _travel([nonveg, veg])
        out = _solve([nonveg, veg], travel, spec, start=7 * 60, end=12 * 60)
        self.assertIn("veg", [a["poi_id"] for a in out["itinerary"]["activities"]])
        acts = _acts_min(out)
        f = objective.features(acts, {"meat": nonveg, "veg": veg}, travel, spec,
                               7 * 60, 12 * 60)
        self.assertEqual(f["vegetarian_missing"], 0)
        self.assertAlmostEqual(_model_j(out), objective.objective_value(f, spec), delta=0.01)

        unavailable = StubPOI("early-veg", visit_min=60, open_min=7 * 60,
                              close_min=8 * 60, score=1, restaurant=True,
                              category="restaurant", vegetarian=True)
        out = _solve([nonveg, unavailable], _travel([nonveg, unavailable]), spec,
                     start=7 * 60, end=12 * 60)
        f = objective.features(_acts_min(out), {"meat": nonveg, "early-veg": unavailable},
                               _travel([nonveg, unavailable]), spec, 7 * 60, 12 * 60)
        self.assertEqual(f["vegetarian_missing"], 0)
        self.assertAlmostEqual(_model_j(out), objective.objective_value(f, spec), delta=0.01)


if __name__ == "__main__":
    unittest.main()
