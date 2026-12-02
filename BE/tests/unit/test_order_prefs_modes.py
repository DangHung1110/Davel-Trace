"""Order preference modes; run with python -m pytest BE/tests/unit/test_order_prefs_modes.py -q."""
from __future__ import annotations

import os
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "..", ".."))

from BE.app.services import profiles  # noqa: E402
from BE.app.services.optimizer import StubPOI, StubTrip, optimize  # noqa: E402
from BE.tests.unit.test_template_wiring import BY_ID, CELLS, RANKED, _trip  # noqa: E402
from reports.objective_v1.scripts.order_prefs_experiment import load_outputs  # noqa: E402


class TestOrderPrefsModes(unittest.TestCase):
    def setUp(self):
        self.pois = [StubPOI("a", 60, 540, 660), StubPOI("b", 60, 420, 540)]
        self.travel = {(a, b): 0 for a in ("depot", "a", "b")
                       for b in ("depot", "a", "b") if a != b}
        self.trip = StubTrip(420, 720, "depot")

    def test_hard_order_is_kept_when_feasible(self):
        pois = [StubPOI("a", 60, 420, 720), StubPOI("b", 60, 420, 720)]
        out = optimize(pois, self.travel, self.trip, precedence=[("a", "b")],
                       must_visit=["a", "b"], workers=1, deterministic_time=1)
        acts = out["itinerary"]["activities"]
        by_id = {a["poi_id"]: a for a in acts}
        self.assertLessEqual(int(by_id["a"]["end"].replace(":", "")),
                             int(by_id["b"]["start"].replace(":", "")))

    def test_soft_order_counts_and_penalizes_forced_violation(self):
        out = optimize(self.pois, self.travel, self.trip, precedence=[("a", "b")],
                       soft_precedence=30, must_visit=["a", "b"], workers=1,
                       deterministic_time=1)
        self.assertIsNotNone(out["itinerary"])
        self.assertEqual(out["soft_precedence_violations"], 1)
        self.assertLess(out["objective"], 0)

    def test_hybrid_fallback_warns_with_requested_pair(self):
        trip = _trip("08:00", "18:00")
        trip["order_prefs"] = [["beach1", "mus1"]]
        from BE.app.services import profiles as profile_service
        original = profile_service.optimize
        calls = 0

        def fail_once_then_solve(*args, **kwargs):
            nonlocal calls
            calls += 1
            if calls == 1:
                return {"status": "infeasible", "itinerary": None}
            return original(*args, **kwargs)

        with patch.dict(os.environ, {"DAVEL_ORDER_MODE": "hybrid",
                                     "DAVEL_OBJECTIVE": "v1"}), \
                patch.object(profile_service, "optimize", side_effect=fail_once_then_solve):
            plan = profile_service.build_plan(
                "balanced", trip, RANKED, BY_ID, CELLS, template="", workers=1)
        self.assertTrue(plan["activities"])
        self.assertTrue(any("thu tu yeu cau" in warning.lower() and "beach" in warning.lower()
                            for warning in plan.get("warnings", [])))
        self.assertGreaterEqual(calls, 2)

    def test_resume_reader_indexes_existing_rows_and_rejects_duplicates(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "hard.jsonl"
            path.write_text('{"id":"a"}\n{"id":"b"}\n', encoding="utf-8")
            self.assertEqual(set(load_outputs(path)), {"a", "b"})
            path.write_text('{"id":"a"}\n{"id":"a"}\n', encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "Duplicate request id a"):
                load_outputs(path)

    def test_diagnose_attributes_order_only_infeasibility_to_order_prefs(self):
        trip = _trip("08:00", "18:00")
        trip["order_prefs"] = [["beach1", "mus1"]]

        def infeasible_until_order_relaxed(*args, **kwargs):
            if not kwargs.get("precedence"):
                return {"status": "optimal", "itinerary": {"activities": []}}
            return {"status": "infeasible", "itinerary": None}

        with patch.dict(os.environ, {"DAVEL_OBJECTIVE": "v1", "DAVEL_ORDER_MODE": "hard"}), \
                patch.object(profiles, "optimize", side_effect=infeasible_until_order_relaxed):
            plan = profiles.build_plan("balanced", trip, RANKED, BY_ID, CELLS,
                                       template="", workers=1)
        self.assertEqual(plan["infeasible_by"]["rule"], "ORDER_PREFS")

    def test_diagnose_names_single_must_visit_blocker(self):
        trip = _trip("08:00", "18:00", must_visit=["mus1"])

        def feasible_only_after_dropping_museum(*args, **kwargs):
            if "mus1" not in kwargs.get("must_visit", []):
                return {"status": "optimal", "itinerary": {"activities": []}}
            return {"status": "infeasible", "itinerary": None}

        with patch.dict(os.environ, {"DAVEL_OBJECTIVE": "v1", "DAVEL_ORDER_MODE": "hard"}), \
                patch.object(profiles, "optimize", side_effect=feasible_only_after_dropping_museum):
            plan = profiles.build_plan("balanced", trip, RANKED, BY_ID, CELLS,
                                       template="", workers=1)
        culprit = plan["infeasible_by"]
        self.assertEqual(culprit["rule"], "MUST_VISIT")
        self.assertEqual(culprit["poi_id"], "mus1")
        self.assertEqual(culprit["poi_name"], BY_ID["mus1"]["name"])
        self.assertIn("mus1", culprit["label"])


if __name__ == "__main__":
    unittest.main()
