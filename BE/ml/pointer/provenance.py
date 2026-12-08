"""Explicit compatibility contract for replaying the frozen E4 teacher dataset."""

# The optimizer edit changes only the advisory hint walk with a pointer enabled.
# With DAVEL_POINTER unset, its walk is regression-checked against the old bundle.
# These byte hashes identify the original 10k Kaggle teacher dataset; no wildcard.
FROZEN_TEACHER_SOURCES = {
    "2814191b982bfe611172b1d7207232ca5fd7fe7e94ebe9126067003934c6c492":
    "a97b05ceebdafd9bb59a9e49b0a618bb45b76a3249c59b1159a4f354d562920f",
}


def validate_teacher(row, current_source, current_objective):
    policy = row.get("planner") or {}
    allowed = {**FROZEN_TEACHER_SOURCES, current_source: current_objective}
    source = policy.get("pipeline_sha256")
    assert source in allowed, "Unknown teacher source fingerprint"
    assert row.get("objective_sha256") == allowed[source], "Wrong teacher objective weights"
    assert row.get("objective_version") == "v2_candidate_e4", "Wrong teacher objective"
    assert policy.get("objective_sha256") == row["objective_sha256"]
    assert policy.get("objective_version") == row["objective_version"]
