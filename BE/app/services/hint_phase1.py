"""Opt-in evaluation of noisy order hints and PaS zero-variable trust regions."""
from contextlib import contextmanager
from contextvars import ContextVar
from functools import lru_cache
import hashlib
import json
import os
import random

from BE.app.services import oracle_hint

_scope = ContextVar('hint_phase1_scope', default=None)
_events = []


@contextmanager
def context(request_id, trip, ranked, by_id, cells, root_trip=None, profile=None):
    day = int(trip.get('day_offset') or 0)+1
    token = _scope.set(dict(request_id=request_id, day=day, trip=root_trip or trip,
                           ranked=ranked, by_id=by_id, cells=cells, profile=profile or trip.get('profile') or {}))
    try:
        with oracle_hint.context(request_id, day):
            yield
    finally:
        _scope.reset(token)


def reset():
    _events.clear()


def events():
    return [dict(e) for e in _events]


def corrupt(sequence, pois, request_id, day, count):
    seed = os.environ.get('DAVEL_HINT_NOISE_SEED', '20261209')
    rng = random.Random(int.from_bytes(hashlib.sha256(f'{seed}:{request_id}:{day}:{count}'.encode()).digest()[:8], 'big'))
    result = list(sequence); operations = []; edges = set(); positions = set()
    scope = _scope.get()
    rank = {((p.get('poi_id')) if isinstance(p, dict) else p[0]): i for i,p in enumerate(scope['ranked'])} if scope else {}
    for _ in range(count):
        swaps = [i for i in range(len(result)-1) if i not in edges]
        replacements = [p for p in pois if p.poi_id not in set(sequence) | set(result)]
        replacements.sort(key=lambda p: (rank.get(p.poi_id, len(rank)), -p.score, p.poi_id))
        slots = [i for i in range(len(result)) if i not in positions]
        options = (['swap'] if swaps else [])+(['replace'] if replacements and slots else [])
        if not options:
            break
        if rng.choice(options) == 'swap':
            i = rng.choice(swaps); result[i],result[i+1] = result[i+1],result[i];edges.add(i)
            operations.append({'kind':'swap','index':i})
        else:
            i = rng.choice(slots); old=result[i];result[i]=replacements[0].poi_id;positions.add(i)
            operations.append({'kind':'replace','index':i,'old':old,'new':result[i]})
    return result, operations


def add_region(model, visit, ids, must, zeros, delta):
    chosen = [i for i,pid in enumerate(ids,1) if pid in zeros and pid not in must]
    model.Add(sum(visit[i] for i in chosen) <= delta)
    return [ids[i-1] for i in chosen]


@lru_cache(maxsize=2)
def _load(path):
    import lightgbm as lgb
    from BE.ml.pas.features import FEATURES
    with open(os.path.join(path,'meta.json'),encoding='utf-8') as stream:
        meta=json.load(stream)
    if meta['features'] != FEATURES or meta.get('schema') != 1:
        raise ValueError('PaS feature schema mismatch')
    from pathlib import Path
    from BE.ml.pas import features
    if hashlib.sha256(Path(features.__file__).read_bytes()).hexdigest()!=meta['feature_code_sha256']:
        raise ValueError('PaS feature code changed after training')
    if hashlib.sha256(Path(path,'model.txt').read_bytes()).hexdigest()!=meta['model_sha256']:
        raise ValueError('PaS model checksum mismatch')
    return lgb.Booster(model_file=os.path.join(path,'model.txt')),meta


def apply(model, visit, ids, must, pois):
    scope = _scope.get()
    if scope is None:
        raise ValueError('PaS requires explicit evaluation context')
    from BE.ml.pas.features import normalized_trip, rows
    mode = os.environ['DAVEL_PAS_MODE']
    trip = normalized_trip(scope['trip'],scope['by_id'])
    protected = set(must) | set(trip.get('must_visit') or [])
    injected = None
    if mode == 'oracle':
        source = oracle_hint._load(os.environ['DAVEL_PAS_REFERENCE'])
        truth = {s[0] for s in source[scope['request_id']]}
        zeros = {pid for pid in ids if pid not in truth and pid not in protected}
        eligible = [p for p in pois if p.poi_id in truth and p.poi_id not in protected]
        if eligible:
            injected = min(eligible,key=lambda p:(p.score,ids.index(p.poi_id))).poi_id
            zeros.add(injected)
    elif mode == 'model':
        predictor,meta = _load(os.environ['DAVEL_PAS_MODEL'])
        import numpy as np
        candidates,x = rows(trip,scope['profile'],scope['ranked'],ids,scope['by_id'],scope['cells'],meta['vocab'])
        scores = predictor.predict(np.asarray(x,dtype=np.float32),num_threads=1)
        if not np.isfinite(scores).all() or len(scores)!=len(candidates):
            raise ValueError('PaS invalid scores')
        m = int(os.environ.get('DAVEL_PAS_M') or meta['selected_m'])
        ordered = [pid for _,pid in sorted(zip(scores,candidates),key=lambda v:(v[0],ids.index(v[1]))) if pid not in protected]
        zeros = set(ordered[:m])
    else:
        raise ValueError('unknown PaS mode')
    selected = add_region(model,visit,ids,protected,zeros,1)
    _events.append(dict(request_id=scope['request_id'],day=scope['day'],mode=mode,
                        s0=selected,delta=1,injected_false_negative=injected,pool_n=len(ids)))
