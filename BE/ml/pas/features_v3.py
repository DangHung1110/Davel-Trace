"""Schema 3: schema-2 inputs plus explicit structural type, with absent-context masking."""
from __future__ import annotations
import numpy as np
from BE.ml.pas.features_v2 import rows_v2, FEATURES_V2, CATEGORICAL_V2

PLAN_TYPES = ('savings', 'balanced', 'experience')
FEATURES_V3 = (*FEATURES_V2, *(f'plan_type_{t}' for t in PLAN_TYPES))
CATEGORICAL_V3 = CATEGORICAL_V2
FEATURE_SCHEMA_V3 = 3
MISSING = -1.0

# Stable ordinal ranks of a constant sentinel otherwise encode candidate position.
# All such absent optional contexts use a fixed sentinel in schema 3.
OPTIONAL_CONTEXT = {
    'origin': ('origin_minutes', 'origin_same_zone'),
    'must': ('min_to_must', 'same_zone_as_must'),
    'wish': ('wish_hits',),
}

def effective_trip(trip, day_trip=None, day_index=1):
    """Use the solver day's window/origin while preserving whole-trip day count."""
    result = {**trip, **(day_trip or {})}
    result['days'] = trip.get('days') or 1
    if day_trip is None and day_index == 1 and trip.get('resume'):
        resume = trip['resume']
        result['start_time'] = resume['start_time']
        result['origin_id'] = resume.get('origin_id')
        result['origin'] = resume.get('origin')
    return result

def upgrade_v2_rows(x, *, plan_type, has_activities):
    """Exact schema upgrade also used to re-export immutable v4 labels."""
    if plan_type not in PLAN_TYPES:
        raise ValueError(f'Unknown structural plan type: {plan_type}')
    x = np.asarray(x, dtype=np.float32).copy()
    idx = {name:i for i,name in enumerate(FEATURES_V2)}
    # Mask per candidate too: inaccessible origins must not create rank artefacts.
    for name in OPTIONAL_CONTEXT['origin'] + OPTIONAL_CONTEXT['must']:
        absent = x[:,idx[name]] < 0
        for prefix in ('pool_rank_', 'pool_z_'):
            x[absent,idx[prefix+name]] = MISSING
    if not has_activities:
        for prefix in ('pool_rank_', 'pool_z_'):
            x[:,idx[prefix+'wish_hits']] = MISSING
    types = np.zeros((len(x),3),dtype=np.float32)
    types[:,PLAN_TYPES.index(plan_type)] = 1
    return np.concatenate([x,types],axis=1)

def rows_v3(trip, profile, ranked, selected_ids, by_id, cells, vocab, *,
            plan_type, must_set=None, day_index=1, day_count=None, day_trip=None):
    trip = effective_trip(trip, day_trip, day_index)
    ids, x = rows_v2(trip, profile, ranked, selected_ids, by_id, cells, vocab,
                     must_set=must_set, day_index=day_index, day_count=day_count)
    return ids, upgrade_v2_rows(x, plan_type=plan_type, has_activities=bool(trip.get('activities')))
