import numpy as np
import json
from types import SimpleNamespace

from BE.ml.pointer.features import FEATURES, WIDTH, encode_candidate, numpy_forward
from BE.ml.pointer.train import request_groups
from BE.app.services import pointer_hint


def test_pointer_numpy_forward_keeps_candidate_shape():
    rng = np.random.default_rng(17)
    hidden = 7
    weights = {
        "enc_w": rng.normal(size=(WIDTH, hidden)).astype(np.float32),
        "enc_b": rng.normal(size=hidden).astype(np.float32),
        "q_w": rng.normal(size=(hidden, hidden)).astype(np.float32),
        "k_w": rng.normal(size=(hidden, hidden)).astype(np.float32),
        "v_w": rng.normal(size=(hidden, hidden)).astype(np.float32),
        "score_w": rng.normal(size=(hidden * 2 + WIDTH, hidden)).astype(np.float32),
        "score_b": rng.normal(size=hidden).astype(np.float32),
        "out_w": rng.normal(size=(hidden, 1)).astype(np.float32),
        "out_b": rng.normal(size=1).astype(np.float32),
    }
    logits = numpy_forward(rng.normal(size=(5, WIDTH)).astype(np.float32), weights)
    assert logits.shape == (5,)
    assert np.isfinite(logits).all()


def test_pointer_training_groups_follow_teacher_order_and_end_token():
    trip = {"start_time": "08:00", "end_time": "12:00", "must_visit": ["a"]}
    row = {"trip": trip, "pool": ["a", "b"],
           "ranked": [["a", 0.8], ["b", 0.7]],
           "days": [{"solution": [["a", "08:10", "09:00"], ["b", "09:20", "10:00"]]}]}
    pois = {
        "a": {"poi_id": "a", "cat": "temple", "zone": "center", "visit_min": 50},
        "b": {"poi_id": "b", "cat": "beach", "zone": "coast", "visit_min": 40},
    }
    x, y, groups = request_groups(row, pois, {"a->b": 20, "b->a": 15}, {"beach": 0, "temple": 1})
    assert len(groups) == 3
    assert sum(groups) == len(x) == len(y)
    offset = 0
    for size, target in zip(groups, ("a", "b", "__END__")):
        actions = np.asarray(y[offset:offset + size])
        assert int(np.count_nonzero(actions == 3)) == 1
        if target == "__END__":
            assert x[-1][-1] == 1
        offset += size


def test_pointer_feature_schema_is_stable():
    row = encode_candidate({}, category_id=0, score=0, leg_min=0, arrival_min=0,
        clock=0, end_min=60, is_must=False, must_remaining=0, same_zone=False,
        restaurant=False, meal_due=False, category_count=0, progress=0,
        pool_position=0, end_token=True)
    assert len(row) == len(FEATURES) == WIDTH
    assert row[-1] == 1


def test_pointer_b_numpy_artifact_inference(tmp_path, monkeypatch):
    rng = np.random.default_rng(19)
    hidden = 5
    weights = {
        "enc_w": rng.normal(size=(WIDTH, hidden)).astype(np.float32),
        "enc_b": rng.normal(size=hidden).astype(np.float32),
        "q_w": rng.normal(size=(hidden, hidden)).astype(np.float32),
        "k_w": rng.normal(size=(hidden, hidden)).astype(np.float32),
        "v_w": rng.normal(size=(hidden, hidden)).astype(np.float32),
        "score_w": rng.normal(size=(hidden * 2 + WIDTH, hidden)).astype(np.float32),
        "score_b": rng.normal(size=hidden).astype(np.float32),
        "out_w": rng.normal(size=(hidden, 1)).astype(np.float32),
        "out_b": rng.normal(size=1).astype(np.float32),
    }
    np.savez(tmp_path / "model.npz", **weights)
    (tmp_path / "meta.json").write_text(json.dumps({"model": "b", "features": list(FEATURES),
                                                      "category_vocab": {"attraction": 0}}))
    monkeypatch.setenv("DAVEL_POINTER", str(tmp_path))
    poi = SimpleNamespace(category="attraction", visit_min=60, open_min=420,
                          close_min=1080, fee=0, score=2.0, restaurant=False)
    result = pointer_hint.score(poi, clock=480, arrival=500, end_min=1080, leg=20,
        must=False, must_remaining=0, same_zone=False, category_count=0,
        progress=0, pool_position=1)
    assert np.isfinite(result)
