"""Unit test for plan scorer (T032s, lane B). Profit/Utility + gate.

Preference-heavy ask -> experience top utility; tight budget ->
savings top profit; gate-failed plan excluded.

Run from repo root: python BE/tests/unit/test_score_plan.py -v
"""

import os
import sys
import unittest
from unittest import mock

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "..", ".."))

from BE.app.services.profiles import build_plan, score_plan  # noqa: E402

CS1 = {"FAR": 1, "VROH": 1, "B3": 1, "BCS": 1, "ETB": 1, "TCS": 1, "HCS": 1}
EXP = {"profile": "experience", "total_cost": 500000, "travel_min": 60,
       "preference": 4.8, "constraint_status": dict(CS1)}
SAV = {"profile": "savings", "total_cost": 0, "travel_min": 120,
       "preference": 4.2, "constraint_status": dict(CS1)}
BAD = {"profile": "balanced", "total_cost": 100000, "travel_min": 60,
       "preference": 4.5,
         "constraint_status": {"FAR": 1, "VROH": 0, "B3": 1, "BCS": 1, "ETB": 1,
                               "TCS": 0, "HCS": 0}}


class TestScorePlan(unittest.TestCase):
    @mock.patch.dict(os.environ, {"DAVEL_OBJECTIVE": "v1", "DAVEL_TASTE_RULES": "soft"})
    def test_canonical_gate_survives_soft_status_failures(self):
        from BE.app.services.response import build_plan as response_plan
        from BE.app.services.validator import validate

        pois = {pid: {"poi_id": pid, "verified": True, "cat": "attraction",
                      "opening_hours": ["08:00-18:00"], "fee": 0, "rating": 4.5}
                for pid in ("a", "b")}
        cells = {"a->b": {"minutes": 5, "km": 1}}
        itinerary = {"activities": [
            {"poi_id": "a", "start": "09:00", "end": "10:00"},
            {"poi_id": "b", "start": "10:15", "end": "11:15"}]}
        trip = {"start_time": "09:00", "end_time": "12:00", "budget": 100000,
                "meals": False}
        for strict in ([], ["CATEGORY_CAP"]):
            with self.subTest(strict=strict):
                request = {**trip, "strict_rules": strict}
                validation = validate(itinerary, request, pois, cells)
                plan = response_plan({"itinerary": itinerary}, validation, request, pois, cells)
                self.assertIs(plan["passed"], not bool(strict))
                self.assertEqual(plan["constraint_status"]["CATEGORY_CAP"], 0)
                scores = score_plan(plan)
                self.assertIs(scores["gate"], plan["passed"])
                self.assertIs(scores["excluded"], not plan["passed"])
                if plan["passed"]:
                    self.assertGreater(scores["profit"], 0)
                else:
                    self.assertEqual((scores["profit"], scores["utility"]), (0, 0))

    def test_explicit_failed_gate_overrides_passing_statuses(self):
        # A multiday plan can have passing individual statuses but be incomplete.
        scores = score_plan({**EXP, "passed": False})
        self.assertFalse(scores["gate"])
        self.assertTrue(scores["excluded"])
        self.assertEqual((scores["profit"], scores["utility"]), (0, 0))

    def test_missing_canonical_gate_keeps_legacy_fail_closed(self):
        self.assertTrue(score_plan(EXP)["gate"])
        self.assertFalse(score_plan(BAD)["gate"])
        self.assertFalse(score_plan({})["gate"])

    def test_preference_heavy_experience_top_utility(self):
        self.assertGreater(score_plan(EXP)["utility"], score_plan(SAV)["utility"])
        print(f"\n utility exp {score_plan(EXP)['utility']} > sav {score_plan(SAV)['utility']}")

    def test_tight_budget_savings_top_profit(self):
        self.assertGreater(score_plan(SAV)["profit"], score_plan(EXP)["profit"])
        print(f"\n profit sav {score_plan(SAV)['profit']} > exp {score_plan(EXP)['profit']}")

    def test_gate_fail_excluded(self):
        r = score_plan(BAD)
        self.assertFalse(r["gate"])
        self.assertTrue(r["excluded"])
        self.assertEqual((r["profit"], r["utility"]), (0.0, 0.0))

    def test_pool_profit_winner_is_savings(self):
        from BE.tests.unit.test_profiles import IDS, MATRIX, POIS, TRIP
        by_id = {p["poi_id"]: p for p in POIS}
        ranked = [{"poi_id": pid} for pid in IDS]
        scored = [(prof, score_plan(build_plan(prof, TRIP, ranked, by_id, MATRIX)))
                  for prof in ("savings", "balanced", "experience")]
        self.assertTrue(all(s["gate"] for _, s in scored))
        winner = max(scored, key=lambda ps: ps[1]["profit"])[0]
        self.assertEqual(winner, "savings")


if __name__ == "__main__":
    unittest.main()
