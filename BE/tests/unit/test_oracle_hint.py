"""Eval-only reference hints: exact starts, day scoping and honest prefixes."""
import json
import pytest
from BE.app.services import optimizer as O


def _reference(tmp_path, solution):
    path=tmp_path/'reference.jsonl'
    path.write_text(json.dumps({'id':'q','solution':solution})+'\n',encoding='utf-8')
    return str(path)


def test_oracle_replays_exact_reference_times_and_day(tmp_path,monkeypatch):
    from BE.app.services import oracle_hint as H
    monkeypatch.setenv('DAVEL_HINT_ORACLE',_reference(tmp_path,[['b','09:00','10:00',1],['a','10:30','11:30',1],['a','13:00','14:00',2]]))
    pois=[O.StubPOI('a',score=10),O.StubPOI('b',score=1)]
    with H.context('q',1):
        assert O._greedy_hint(pois,{('b','a'):10},O.StubTrip(origin_id=None),set())==[(2,540),(1,630)]
    with H.context('q',2):
        assert O._greedy_hint(pois,{},O.StubTrip(origin_id=None),set())==[(1,780)]


@pytest.mark.parametrize('second,travel',[('missing',{}),('a',{}),('a',{('b','a'):60})])
def test_unplaceable_reference_keeps_only_feasible_prefix(tmp_path,monkeypatch,second,travel):
    from BE.app.services import oracle_hint as H
    monkeypatch.setenv('DAVEL_HINT_ORACLE',_reference(tmp_path,[['b','09:00','10:00',1],[second,'10:10','11:10',1]]))
    with H.context('q',1):
        assert O._greedy_hint([O.StubPOI('a'),O.StubPOI('b')],travel,O.StubTrip(origin_id=None),set())==[(2,540)]
    assert H.events()[-1]['placed']==1
    assert H.events()[-1]['reference_stops']==2
    assert H.events()[-1]['blocked_poi']==second


def test_off_does_not_read_reference_or_change_hint_bytes(monkeypatch):
    from BE.app.services import oracle_hint as H
    monkeypatch.delenv('DAVEL_HINT_ORACLE',raising=False)
    monkeypatch.delenv('DAVEL_POINTER',raising=False)
    monkeypatch.setattr(H,'_load',lambda p:pytest.fail('oracle file read with feature off'))
    args=([O.StubPOI('a',score=3),O.StubPOI('b',score=1)],{('a','b'):10,('b','a'):10},O.StubTrip(origin_id=None),set())
    ordinary=json.dumps(O._greedy_hint(*args)).encode()
    assert ordinary == b'[[1, 420], [2, 502]]'  # Frozen 3ae02cc result, including serialized bytes.
    with H.context('q',2):
        assert json.dumps(O._greedy_hint(*args)).encode()==ordinary


def test_enabled_oracle_requires_explicit_request_context(tmp_path,monkeypatch):
    monkeypatch.setenv('DAVEL_HINT_ORACLE',_reference(tmp_path,[['a','09:00','10:00',1]]))
    with pytest.raises(ValueError,match='context'):
        O._greedy_hint([O.StubPOI('a')],{},O.StubTrip(origin_id=None),set())


def test_oracle_does_not_override_hard_budget(tmp_path,monkeypatch):
    from BE.app.services import oracle_hint as H
    monkeypatch.setenv('DAVEL_HINT_ORACLE',_reference(tmp_path,[['a','09:00','10:00',1]]))
    with H.context('q',1):
        assert O._greedy_hint([O.StubPOI('a',fee=100)],{},O.StubTrip(origin_id=None),set(),max_fee=50)==[]
    assert H.events()[-1]['reason']=='budget'
