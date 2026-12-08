import json
import pytest
from reports.objective_v1.scripts import eval_pointer_v1_e2e as E


def test_stratified_sample_and_duplicate_guard(tmp_path):
    records = [dict(id=str(i), coverage_bucket="gold" if i < 70 else "random") for i in range(100)]
    ids = tmp_path / "ids.json"
    ids.write_text(json.dumps([r["id"] for r in records]))
    data = tmp_path / "teacher_shard.jsonl"
    data.write_text("\n".join(json.dumps(r) for r in records))
    sample, population = E.requests(tmp_path, ids, 123, 20)
    assert population == {"gold": 70, "random": 30}
    assert sum(r["coverage_bucket"] == "gold" for r in sample) == 14
    assert sample == E.requests(tmp_path, ids, 123, 20)[0]
    data.write_text(data.read_text()+"\n"+json.dumps(records[0]))
    with pytest.raises(ValueError, match="Duplicate"):
        E.requests(tmp_path, ids, 123, 20)


def test_signed_quality_gate_and_missing_plans():
    def row(rid, j, planned=True):
        return dict(id=rid, objective_j=j, has_plan=planned, request_complete=planned)
    reference = {"n": row("n", -100), "p": row("p", 100), "z": row("z", 0), "x": row("x", 5)}
    rows = [row("n", -110), row("p", 99), row("z", -1), row("x", None, False)]
    result = E.paired(rows, reference)
    assert result["quality_loss_ids"] == ["n", "z"]
    assert result["extra_no_plan_ids"] == ["x"]
    assert result["complete_regression_ids"] == ["x"]
    assert result["j_ge_99_n"] == 1
    assert result["negative_reference_n"] == 1


def test_low_ram_stops_without_retry(monkeypatch):
    monkeypatch.setattr(E,"free_mb",lambda:499)
    with pytest.raises(MemoryError,match="no automatic restart"):
        E.check_memory()
