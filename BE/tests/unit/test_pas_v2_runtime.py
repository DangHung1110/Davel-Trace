"""Unit tests for opt-in PaS v2 schema-2 LightGBM runtime and default-off guarantee."""
from __future__ import annotations

import hashlib
import json
from pathlib import Path

import lightgbm as lgb
import numpy as np
from ortools.sat.python import cp_model
import pytest

from BE.app.services import hint_phase1 as P, optimizer as O
from BE.ml.pas import features as F
from BE.ml.pas.features_v2 import FEATURES_V2
from BE.tests.unit.test_template_wiring import CELLS, POIS, _trip


def _sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def _make_tiny_lgbm_v2_dir(tmp_path: Path, vocab: dict) -> Path:
    model_dir = tmp_path / "deploy_lgbm_binary"
    model_dir.mkdir(parents=True, exist_ok=True)
    rng = np.random.default_rng(7)
    x_tr = rng.normal(0, 1, (40, len(FEATURES_V2))).astype(np.float32)
    y_tr = np.asarray([0, 1] * 20, dtype=np.int32)
    clf = lgb.LGBMClassifier(
        n_estimators=5,
        num_leaves=4,
        min_child_samples=5,
        random_state=7,
        verbosity=-1,
        n_jobs=1,
    )
    clf.fit(x_tr, y_tr)
    model_file = model_dir / "model.txt"
    clf.booster_.save_model(str(model_file))
    meta = {
        "schema": 2,
        "model_kind": "lgbm_binary",
        "features": list(FEATURES_V2),
        "vocab": vocab,
        "model_sha256": _sha256(model_file),
    }
    (model_dir / "meta.json").write_text(json.dumps(meta), encoding="utf-8")
    return model_dir


def test_schema2_lgbm_runtime_apply(tmp_path, monkeypatch):
    monkeypatch.setenv("DAVEL_PAS_MEAL_KEEP", "0")  # isolate the tiny scoring fixture
    monkeypatch.setenv("DAVEL_PAS_MIN_ELIGIBLE", "0")  # exercise scoring on the tiny fixture
    by = {p["poi_id"]: p for p in POIS}
    vocab = F.base.build_vocab(POIS)
    ids = list(by)[:6]
    ranked = [[pid, 1.0 - 0.05 * i] for i, pid in enumerate(ids)]
    trip = {**_trip(days=2), "must_visit": [ids[0]]}
    stubs = [O.StubPOI(pid, score=i) for i, pid in enumerate(ids)]

    mdir = _make_tiny_lgbm_v2_dir(tmp_path, vocab)
    P._load.cache_clear()
    monkeypatch.setenv("DAVEL_PAS_MODE", "model")
    monkeypatch.setenv("DAVEL_PAS_MODEL", str(mdir))
    monkeypatch.setenv("DAVEL_PAS_M", "3")
    monkeypatch.setenv("DAVEL_PAS_DELTA", "1")

    m = cp_model.CpModel()
    v = {i: m.NewBoolVar(pid) for i, pid in enumerate(ids, 1)}
    P.reset()
    with P.context("q", trip, ranked, by, CELLS):
        P.apply(m, v, ids, set(), stubs)
    ev = P.events()[-1]
    assert ev["s0_size"] == 3 and ev["delta"] == 1 and ids[0] not in ev["s0"]


def test_schema2_refuses_mismatched_model_checksum(tmp_path):
    vocab = F.base.build_vocab(POIS)
    mdir = _make_tiny_lgbm_v2_dir(tmp_path, vocab)
    meta_path = mdir / "meta.json"
    meta = json.loads(meta_path.read_text(encoding="utf-8"))
    meta["model_sha256"] = "0" * 64
    meta_path.write_text(json.dumps(meta), encoding="utf-8")

    P._load.cache_clear()
    with pytest.raises(ValueError, match="checksum mismatch"):
        P._load(str(mdir))


def test_default_repo_model_loads_and_applies(monkeypatch):
    monkeypatch.setenv("DAVEL_PAS_MEAL_KEEP", "0")  # test previous tiny-pool region explicitly
    monkeypatch.setenv("DAVEL_PAS_MIN_ELIGIBLE", "0")  # exercise scoring on the tiny fixture
    assert P.DEFAULT_MODEL_DIR.name == "v5_lgbm"
    assert _sha256(P.DEFAULT_MODEL_DIR / "model.txt") == (
        "f04fc72bd990b098c8f0b80fae74af17c1e723fff2b6646f995323dc5b333f39")
    by = {p["poi_id"]: p for p in POIS}
    ids = list(by)[:6]
    ranked = [[pid, 1.0 - 0.05 * i] for i, pid in enumerate(ids)]
    trip = {**_trip(days=1), "must_visit": [ids[0]]}
    stubs = [O.StubPOI(pid, score=i) for i, pid in enumerate(ids)]

    P._load.cache_clear()
    monkeypatch.setenv("DAVEL_PAS_MODE", "model")
    monkeypatch.delenv("DAVEL_PAS_MODEL", raising=False)
    monkeypatch.delenv("DAVEL_PAS_M", raising=False)
    monkeypatch.delenv("DAVEL_PAS_DELTA", raising=False)

    m = cp_model.CpModel()
    v = {i: m.NewBoolVar(pid) for i, pid in enumerate(ids, 1)}
    P.reset()
    with P.context("q", trip, ranked, by, CELLS, plan_type="balanced"):
        P.apply(m, v, ids, set(), stubs)
    ev = P.events()[-1]
    assert ev.get("error") is None and ev["applied"]
    # 5 eligible non-protected POIs, default m=28 caps at 5, default delta=1
    assert ev["s0_size"] == 5 and ev["delta"] == 1 and ids[0] not in ev["s0"]


@pytest.mark.parametrize("off", ["off", "", "0", "false", " OFF "])
def test_off_does_not_load_or_alter_model(monkeypatch, off):
    monkeypatch.setenv("DAVEL_PAS_MODE", off)
    monkeypatch.delenv("DAVEL_PAS_MODEL", raising=False)
    monkeypatch.setenv("DAVEL_PAS_MODEL", "C:/nonexistent/should_not_be_loaded")

    called = []
    monkeypatch.setattr(P, "_load", lambda *a, **kw: called.append(1))

    m = cp_model.CpModel()
    ids = ["a", "b", "c"]
    v = {i: m.NewBoolVar(pid) for i, pid in enumerate(ids, 1)}
    before_proto = str(m.Proto())
    P.reset()
    P.apply(m, v, ids, set(), [])
    after_proto = str(m.Proto())

    assert called == []
    assert P.events() == []
    assert before_proto == after_proto


def test_broken_model_fails_open(monkeypatch, tmp_path):
    by = {p["poi_id"]: p for p in POIS}
    ids = list(by)[:6]
    ranked = [[pid, 1.0 - 0.05 * i] for i, pid in enumerate(ids)]
    P._load.cache_clear()
    monkeypatch.setenv("DAVEL_PAS_MODE", "model")
    monkeypatch.setenv("DAVEL_PAS_MODEL", str(tmp_path / "missing_model_dir"))
    m = cp_model.CpModel()
    v = {i: m.NewBoolVar(pid) for i, pid in enumerate(ids, 1)}
    before = str(m.Proto())
    P.reset()
    with P.context("q", _trip(days=1), ranked, by, CELLS):
        P.apply(m, v, ids, set(), [])
    assert str(m.Proto()) == before
    assert P.events()[-1]["s0_size"] == 0 and P.events()[-1]["error"]


def test_missing_context_fails_open(monkeypatch):
    monkeypatch.setenv("DAVEL_PAS_MODE", "model")
    m = cp_model.CpModel()
    ids = ["a", "b"]
    v = {i: m.NewBoolVar(pid) for i, pid in enumerate(ids, 1)}
    before = str(m.Proto())
    P.apply(m, v, ids, set(), [])
    assert str(m.Proto()) == before


def test_unset_mode_defaults_to_shipped_v5(monkeypatch):
    monkeypatch.delenv("DAVEL_PAS_MODE", raising=False)
    monkeypatch.delenv("DAVEL_PAS_MODEL", raising=False)
    assert P.enabled() and P.active_mode() == "model"
    assert P.DEFAULT_MODEL_DIR.name == "v5_lgbm"
    P._load.cache_clear()
    _, meta = P._load(P._resolve_model_dir())
    assert meta["schema"] == 3
    assert meta["model_sha256"] == "f04fc72bd990b098c8f0b80fae74af17c1e723fff2b6646f995323dc5b333f39"
