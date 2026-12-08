import os
import sys
import unittest
from unittest import mock

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "..", ".."))

from BE.app.services import learned_filter  # noqa: E402
from BE.ml.filter import features  # noqa: E402


class DummyModel:
    def predict(self, rows):
        return [0.9 if row[2] == 0.7 else 0.1 for row in rows]


class LearnedFilterTests(unittest.TestCase):
    def setUp(self):
        self.pois = {
            "must": {"poi_id": "must", "cat": "beach", "zone": "north"},
            "meal": {"poi_id": "meal", "cat": "restaurant", "zone": "north"},
            "other": {"poi_id": "other", "cat": "museum", "zone": "south"},
            "low": {"poi_id": "low", "cat": "park", "zone": "south"},
        }
        self.trip = {"start_time": "07:00", "end_time": "18:00",
                     "must_visit": ["must"], "activities": []}
        self.ranked = [["must", 0.9], ["meal", 0.8], ["other", 0.7]]
        self.vocab = features.build_vocab(list(self.pois.values()))

    def test_features_are_shared_schema_width(self):
        ids, matrix = features.rows(self.trip, {}, self.ranked, self.pois, {}, self.vocab)
        self.assertEqual(ids, ["must", "meal", "other"])
        self.assertEqual(len(matrix), 3)
        self.assertTrue(all(len(row) == len(features.FEATURES) for row in matrix))
        self.assertEqual(matrix[0][features.FEATURES.index("is_must")], 1)

    def test_filter_is_off_when_environment_is_unset(self):
        with mock.patch.dict(os.environ, {}, clear=True):
            result = learned_filter.select(
                list(self.pois.values()), self.trip, self.ranked, self.pois, {}, set(), 1)
        self.assertEqual(result, list(self.pois.values()))

    def test_selection_keeps_must_and_current_meal_safety_options(self):
        candidates = [self.pois[pid] for pid in ("must", "meal", "other", "low")]
        ranked = [[pid, score] for pid, score in
                  (("must", 0.9), ("meal", 0.8), ("other", 0.7), ("low", 0.6))]
        meta = {"vocab": self.vocab, "features": features.FEATURES}
        with mock.patch.dict(os.environ, {"DAVEL_LEARNED_FILTER": "model-dir"}), \
                mock.patch.object(learned_filter, "_load", return_value=(DummyModel(), meta)):
            result = learned_filter.select(candidates, self.trip, ranked, self.pois,
                                           {}, {"must", "meal"}, 3)
        ids = {poi["poi_id"] for poi in result}
        self.assertIn("must", ids)
        self.assertIn("meal", ids)
        self.assertIn("other", ids)  # highest model score fills remaining capacity
        self.assertNotIn("low", ids)


if __name__ == "__main__":
    unittest.main()
