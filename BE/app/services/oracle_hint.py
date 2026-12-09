"""Eval-only reference replay; never loaded by the default optimizer path."""
from contextlib import contextmanager
from contextvars import ContextVar
from functools import lru_cache
import json
import os

from BE.common import to_min

_context = ContextVar('oracle_hint_context', default=None)
_events = []


@contextmanager
def context(request_id: str, day: int = 1):
    token = _context.set((request_id, day))
    try:
        yield
    finally:
        _context.reset(token)


def reset():
    _events.clear()


def events():
    return [dict(event) for event in _events]


@lru_cache(maxsize=2)
def _load(path):
    rows = {}
    with open(path, encoding='utf-8') as stream:
        for line in stream:
            row = json.loads(line)
            if row['id'] in rows:
                raise ValueError('duplicate oracle request id')
            rows[row['id']] = row.get('solution') or []
    return rows


def replay(walk, arguments):
    scoped = _context.get()
    if scoped is None:
        raise ValueError('oracle requires explicit request/day context')
    if os.environ.get('DAVEL_POINTER', '').strip():
        raise ValueError('oracle experiment requires pointer OFF')
    request_id, day = scoped
    rows = _load(os.environ['DAVEL_HINT_ORACLE'])
    if request_id not in rows:
        raise ValueError(f'oracle request not found: {request_id}')
    target = [(stop[0], to_min(stop[1])) for stop in rows[request_id]
              if int(stop[3] if len(stop) > 3 else 1) == day]
    variant = os.environ.get('DAVEL_HINT_VARIANT', 'timed').strip() or 'timed'
    if variant not in {'timed', 'order', 'noise1', 'noise2'}:
        raise ValueError('unknown oracle hint variant')
    operations = []
    if variant.startswith('noise'):
        from BE.app.services.hint_phase1 import corrupt
        ids, operations = corrupt([pid for pid, _ in target], arguments['pois'], request_id, day, int(variant[-1]))
        target = [(pid, None) for pid in ids]
    times = dict(target)
    if len(times) != len(target):
        raise ValueError('duplicate POI in oracle day')
    event = dict(request_id=request_id, day=day, reference_stops=len(target), placed=0,
                 blocked_poi=None, reason='no_reference_day' if not target else 'complete')
    if variant != 'timed':
        event.update(variant=variant, corruption_operations=operations, target_ids=[pid for pid, _ in target])

    def choose(state):
        progress = state['progress']
        if progress >= len(target):
            return None
        pid, start = target[progress]
        item = next((item for item in state['candidates'] if item[4].poi_id == pid), None)
        if item is None:
            event.update(blocked_poi=pid, reason=state['rejections'].get(pid, 'missing_pool_or_no_candidate'))
            return None
        if variant == 'timed':
            assert item[2] == start
        return item[1]

    hint = walk(**{**arguments, '_select': choose, '_pointer_mask': True,
                   '_starts': times if variant == 'timed' else None})
    actual = [(arguments['pois'][index-1].poi_id, start) for index, start in hint]
    assert ([pid for pid, _ in actual] == [pid for pid, _ in target[:len(actual)]])
    if variant == 'timed':
        assert actual == target[:len(actual)], 'oracle emitted a non-reference stop/start'
    event['placed'] = len(hint)
    if len(hint) < len(target) and event['blocked_poi'] is None:
        event.update(blocked_poi=target[len(hint)][0], reason='walk_ended_before_target')
    _events.append(event)
    return hint
