import json
import tempfile
import unittest
from pathlib import Path

from BE.ml.filter.train import label_weight, split_ids, _rows


class FilterTrainingPolicyTests(unittest.TestCase):
    def test_multiday_uses_selected_day_context_and_keeps_request_split(self):
        with tempfile.TemporaryDirectory() as tmp:
            rows = []
            for i in range(10):
                a = {"solution": [["a", "09:00", "10:00"]]}
                b = {"solution": [["b", "09:00", "10:00"]]}
                rows.append({"id": str(i), "trip": {}, "ranked": [["a", 1]],
                    "gen": "v4", "solver_status": "optimal", "coverage_bucket": "multiday",
                    "solution": a["solution"] + b["solution"], "days": [a, b],
                    "day_solves": [{**a, "ranked": [["a", 1]], "prepared_trip": {"budget": 100}},
                                   {**b, "ranked": [["b", 1]], "prepared_trip": {"budget": 50}}]})
                rows[-1]["trip"] = {"budget": 150}
            Path(tmp, 'teacher_days.jsonl').write_text(
                ''.join(json.dumps(r) + '\n' for r in rows), encoding='utf-8')
            expanded = list(_rows(tmp, 'v4'))
            self.assertEqual(len(expanded), 20)
            self.assertEqual([r['prepared_trip']['budget'] for r in expanded[:2]], [100, 50])
            self.assertEqual(len(split_ids(tmp, gen='v4')), 2)

    def test_solver_status_weights_follow_policy_and_ablation_flag(self):
        self.assertEqual(label_weight({"solver_status": "optimal"}), 1.0)
        self.assertEqual(label_weight({"solver_status": "feasible-timeout"}), 0.5)
        self.assertEqual(label_weight({"solver_status": "feasible"}, 0), 0)

    def test_split_is_fixed_stratified_and_keeps_each_request_whole(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "teacher_sample.jsonl"
            rows = [
                {"id": f"{bucket}-{i}", "trip": {"start_time": "07:00"}, "ranked": [["p", 1]],
                 "solution": [["p", "09:00", "10:00"]], "solver_status": "optimal",
                 "coverage_bucket": bucket}
                for bucket in ("gold_variant", "conflict", "multiday", "random")
                for i in range(20)
            ]
            rows.append({"id": "no-plan", "trip": {"start_time": "07:00"}, "ranked": [["p", 1]],
                         "solution": [], "solver_status": "infeasible",
                         "coverage_bucket": "conflict"})
            path.write_text("".join(json.dumps(row) + "\n" for row in rows), encoding="utf-8")
            first = split_ids(tmp, seed=17)
            self.assertEqual(first, split_ids(tmp, seed=17))
            self.assertEqual(len(first), 12)
            for bucket in ("gold_variant", "conflict", "multiday", "random"):
                self.assertEqual(sum(f"{bucket}-{i}" in first for i in range(20)), 3)
            self.assertNotIn("no-plan", first)


if __name__ == "__main__":
    unittest.main()
