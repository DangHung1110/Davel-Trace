import importlib.util
from pathlib import Path


SCRIPT = (Path(__file__).resolve().parents[3] / "reports" / "objective_v1" /
          "scripts" / "eval_objective.py")
spec = importlib.util.spec_from_file_location("eval_objective", SCRIPT)
eval_objective = importlib.util.module_from_spec(spec)
spec.loader.exec_module(eval_objective)


def test_weights_path_with_windows_drive_and_profile():
    weights = (SCRIPT.parents[3] / "BE" / "app" / "services" /
               "objective_weights" / "v2_candidate_e.json")

    assert eval_objective.split_config(f"{weights}:savings") == (
        str(weights), "savings")


def test_objective_name_with_profile():
    assert eval_objective.split_config("v2_candidate_e:experience") == (
        "v2_candidate_e", "experience")


def test_weights_file_without_profile_keeps_balanced_default():
    weights = (SCRIPT.parents[3] / "BE" / "app" / "services" /
               "objective_weights" / "v2_candidate_e.json")

    assert eval_objective.split_config(str(weights)) == (str(weights), "")
