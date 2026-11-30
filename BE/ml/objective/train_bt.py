"""Fit nonnegative Bradley–Terry weights with a fixed value anchor.

The renderer key is discovered beside labels/pairs, or supplied with --key.
"""
import argparse
import json
import math
from pathlib import Path
import random
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[3]))
from BE.app.services import objective
from BE.ml.objective.gen_pairs import COEFS, SCHEMA_VERSION, file_hash, weights_hash
from BE.ml.objective.render_pairs import pair_hash

POOL_LAMBDAS = (.1, .3, 1., 3., 10.)
LEGACY_MEAL_END_FEATURE_SCHEMA = 'objective-shown-v5-start-slack'
LEGACY_END_HINGE_FEATURE_SCHEMA = 'objective-shown-v6-meal-end-slack'
LEGACY_RULE_FEATURES = frozenset({'repeat_cap', 'time_window', 'ride_cap',
                                  'long_leg_cap', 'vegetarian_missing'})
LEGACY_V7_FEATURE_SCHEMA = 'objective-shown-v7-meal-overlap-end-hinge'
LEGACY_V7_FEATURES = tuple(name for name in objective.FEATURES
                            if name not in LEGACY_RULE_FEATURES)
LEGACY_END_HINGE_FEATURES = tuple(name for name in LEGACY_V7_FEATURES
                                  if name != 'end_slack_hinge')
LEGACY_MEAL_END_FEATURES = tuple(name for name in LEGACY_V7_FEATURES
                                 if name not in ('meal_missing', 'end_slack', 'end_slack_hinge'))
LEGACY_START_FEATURE_SCHEMA = 'objective-shown-v4-a2-pairs'
LEGACY_START_FEATURES = tuple(name for name in LEGACY_V7_FEATURES
                               if name not in ('start_slack', 'meal_missing', 'end_slack',
                                               'end_slack_hinge'))


DOWNSTREAM_TOOLS = {'judge_pairs.py', 'train_bt.py', 'analyze_pairs.py', 'pool_pairs.py'}
# These frozen pool batches were created with this recorded dispatcher revision;
# current pool pair integrity is checked independently by pairs_sha256.
FROZEN_POOL_DISPATCHERS = {'gen_pairs.py': {
    '8cc5bd7e1721c71c30491ce6284b98f79f1a0b9044177e48d176f31e35a23464',
    '585992a87095a15f20776e98e075f688b7570f360e3a310a98bb46997dc63225',
}}
FROZEN_POOL_SOURCE_HASHES = {
    'objective.py': {
        '446afa7d24159a3eeff2245e9c0e5cac6a5712b3d334f1ac7fecb5d3579387d9',
        'b134194c01f05ceff2ebfa13224eacfd54bb3df56f43068d9072eafcd3d58eba',
    },
    'optimizer.py': {
        'b1751ad2af499b8720358aad65957e1eff2c6e8cd6e5bd56e4be1fac95c5d6c4',
        'c2d7ec435f3666b93baf21219c51061960f1419314f756c712939f11d9b1a4ac',
    },
}


def rows(path):
    return [json.loads(s) for s in Path(path).read_text(encoding='utf-8').splitlines() if s.strip()]


def validate_dataset(path, pairs, base):
    """Reject old/mixed pilots and changed objective/data before fitting any label."""
    sidecar = Path(str(path) + '.manifest.json')
    if not sidecar.is_file():
        raise ValueError('Missing dataset manifest; generate pairs with the current pipeline')
    meta = json.loads(sidecar.read_text(encoding='utf-8'))
    expected = {'schema_version': SCHEMA_VERSION, 'feature_schema': objective.FEATURE_SCHEMA,
                'a2_rule': objective.A2_RULE, 'features': list(objective.FEATURES),
                'baseline_weights_sha256': weights_hash(base)}
    current_schema = all(meta.get(k) == v for k, v in expected.items())
    legacy_schema = (meta.get('schema_version') == 4
                     and meta.get('feature_schema') == LEGACY_START_FEATURE_SCHEMA
                     and meta.get('a2_rule') == objective.A2_RULE
                     and meta.get('features') == list(LEGACY_START_FEATURES)
                     and meta.get('baseline_weights_sha256') == weights_hash(base))
    legacy_meal_end_schema = (meta.get('schema_version') == 5
                              and meta.get('feature_schema') == LEGACY_MEAL_END_FEATURE_SCHEMA
                              and meta.get('a2_rule') == objective.A2_RULE
                              and meta.get('features') == list(LEGACY_MEAL_END_FEATURES)
                              and meta.get('baseline_weights_sha256') == weights_hash(base))
    legacy_end_hinge_schema = (meta.get('schema_version') == 6
                               and meta.get('feature_schema') == LEGACY_END_HINGE_FEATURE_SCHEMA
                               and meta.get('a2_rule') == objective.A2_RULE
                               and meta.get('features') == list(LEGACY_END_HINGE_FEATURES)
                               and meta.get('baseline_weights_sha256') == weights_hash(base))
    legacy_v7_schema = (meta.get('schema_version') == 7
                        and meta.get('feature_schema') == LEGACY_V7_FEATURE_SCHEMA
                        and meta.get('a2_rule') == objective.A2_RULE
                        and meta.get('features') == list(LEGACY_V7_FEATURES)
                        and meta.get('baseline_weights_sha256') == weights_hash(base))
    if (not current_schema and not legacy_schema and not legacy_meal_end_schema
            and not legacy_end_hinge_schema and not legacy_v7_schema):
        raise ValueError('Incompatible dataset schema/objective/weights; regenerate this pilot')
    if not meta.get('complete') or meta.get('pairs_sha256') != file_hash(path):
        raise ValueError('Dataset is incomplete or its contents do not match the manifest')
    root = Path(__file__).resolve().parents[3]
    source_root = Path(meta['repo_root'])
    for source, digest in meta['hashes'].items():
        original = Path(source)
        if original.name in DOWNSTREAM_TOOLS:
            # Post-generation selection/judging/training tools cannot change the
            # frozen pair rows; pairs_sha256 still authenticates their exact contents.
            continue
        frozen_hashes = (FROZEN_POOL_DISPATCHERS.get(original.name, set())
                         | FROZEN_POOL_SOURCE_HASHES.get(original.name, set()))
        if meta.get('mode') in ('pool', 'ab') and digest in frozen_hashes:
            continue
        if original.is_relative_to(source_root):
            current = root / original.relative_to(source_root)
            # Training logic is not used to generate the frozen pairs; this CLI
            # must be able to evolve without invalidating their generation hashes.
            if current.resolve() == Path(__file__).resolve():
                continue
            if not current.is_file() or file_hash(current) != digest:
                raise ValueError(f'Dataset code/data changed: {current}; regenerate this pilot')
    provenance = {k: meta[k] for k in ('feature_schema', 'a2_rule',
                                      'baseline_weights_sha256', 'dataset_sha256')}
    for pair in pairs:
        if (pair.get('schema_version') != meta.get('schema_version')
                or any((pair.get('context') or {}).get(k) != v for k, v in provenance.items())
                or pair.get('id') not in meta['request_ids']):
            raise ValueError('Pair provenance does not match its dataset manifest')
        design(pair, 'base', base)
        if meta.get('mode') in ('pool', 'ab'):
            from BE.ml.objective.pool_pairs import request_split
            expected_split = request_split(pair['id'])
            if (pair.get('split') != expected_split
                    or meta.get('splits', {}).get(pair['id']) != expected_split
                    or pair['id'] in meta.get('excluded_pilot_ids', [])):
                raise ValueError('Pair split does not match frozen request assignment')
    return meta


def recompute_wait_features(pairs, pois_by_id):
    """Refresh shown-plan wait in memory; fail closed when a pair lacks provenance."""
    from BE.app.services import templates
    from BE.app.services.optimizer import poi_to_stub
    from BE.common import deadline, to_min

    changed = start_changed = 0
    for pair in pairs:
        trip = pair.get('trip') or {}
        profile = trip.get('profile') or {}
        template = templates.select_template(profile) if profile else None
        limits = (templates.template_constraints(template, trip) if template else
                  templates.universal_constraints(trip))
        rest = limits.get('rest_minutes') if limits.get('rest_after_lunch') else None
        start_min = to_min(trip.get('start_time', '07:00'))
        end_min = deadline(trip)
        spec = objective.build_spec(trip, w=objective.weights('v1'), profile='balanced')
        windows = objective.meal_windows(spec, start_min, end_min)
        if any(not isinstance(pair.get(k), dict) or 'wait' not in pair[k]
               for k in ('fA', 'fB')):
            raise ValueError(f"Cannot recompute wait: missing stored feature vectors for {pair.get('id')}")
        old_a, old_b = float(pair['fA']['wait']), float(pair['fB']['wait'])
        if not math.isfinite(old_a) or not math.isfinite(old_b):
            raise ValueError(f"Cannot recompute wait: nonfinite stored wait for {pair.get('id')}")
        old_delta = old_a - old_b
        old_start = {side: pair[f'f{side}'].get('start_slack') for side in ('A', 'B')}
        if any(value is not None and not math.isfinite(float(value))
               for value in old_start.values()):
            raise ValueError(f"Cannot recompute start_slack: nonfinite stored value for {pair.get('id')}")
        updated = {}
        for side in ('A', 'B'):
            stops = (pair.get(side) or {}).get('stops')
            if not isinstance(stops, list) or not stops:
                raise ValueError(f"Cannot recompute wait: missing {side}.stops for {pair.get('id')}")
            acts, stubs, travel = [], {}, {}
            previous = None
            for stop in stops:
                pid = stop.get('poi_id')
                poi = pois_by_id.get(pid)
                if poi is None:
                    raise ValueError(f"Cannot recompute wait: POI {pid!r} missing from snapshot for {pair.get('id')}")
                if stop.get('start') is None or stop.get('end') is None:
                    raise ValueError(f"Cannot recompute wait: missing shown start/end for {pair.get('id')}:{pid}")
                acts.append({'poi_id': pid, 'start': stop['start'], 'end': stop['end']})
                stubs[pid] = poi_to_stub(poi, trip, score=1.0)
                if previous is not None:
                    ride = stop.get('ride_min_from_prev')
                    if not isinstance(ride, (int, float)) or not math.isfinite(ride) or ride < 0:
                        raise ValueError(f"Cannot recompute wait: invalid ride_min_from_prev for {pair.get('id')}:{pid}")
                    travel[(previous, pid)] = int(ride)
                previous = pid
            shown = objective.shown_acts(acts)
            updated[side] = objective.idle_minutes(shown, stubs, travel, rest, windows)
            updated[f'{side}_start_slack'] = max(0, int(shown[0]['start']) - start_min)
        new_delta = updated['A'] - updated['B']
        changed += abs(old_delta - new_delta) > 1e-9
        old_start_delta = (None if any(value is None for value in old_start.values()) else
                           float(old_start['A']) - float(old_start['B']))
        new_start_delta = updated['A_start_slack'] - updated['B_start_slack']
        start_changed += (old_start_delta is None
                          or abs(old_start_delta - new_start_delta) > 1e-9)
        for side in ('A', 'B'):
            pair[f'f{side}']['wait'] = updated[side]
            pair[f'f{side}']['start_slack'] = updated[f'{side}_start_slack']
    return {'pairs': len(pairs), 'delta_wait_changed': changed,
            'delta_start_slack_changed': start_changed}


def resolve_recompute_wait(extra_coefs, requested=None):
    return bool({'w_wait', 'w_start'} & set(extra_coefs)) if requested is None else bool(requested)


def consistent(pairs, labels, key):
    votes = {}
    for label in labels:
        k, attempt = int(label['pair']), int(label['pass'])
        if not 1 <= k <= len(pairs) or attempt not in (1, 2):
            raise ValueError('Invalid pair/pass')
        winner = label['winner']
        if winner not in ('left', 'right', 'tie'):
            raise ValueError('Invalid winner')
        mapping = key[f'P{k}-{attempt}']
        if mapping['id'] != pairs[k - 1]['id']:
            raise ValueError('Key does not match pair request id')
        if mapping.get('pair_sha256') != pair_hash(pairs[k - 1]):
            raise ValueError('Key does not match pair contents')
        if mapping.get('left') not in ('base', 'perturbed'):
            raise ValueError('Invalid left mapping in renderer key')
        vote = mapping['left'] if winner == 'left' else ('perturbed' if mapping['left'] == 'base' else 'base')
        if winner == 'tie':
            vote = 'tie'
        if attempt in votes.setdefault(k, {}):
            raise ValueError('Duplicate pair/pass label')
        votes[k][attempt] = vote
    kept = [(pairs[k - 1], v[1]) for k, v in sorted(votes.items())
            if len(v) == 2 and v[1] == v[2] and v[1] != 'tie']
    ties = sum(any(w == 'tie' for w in v.values()) for v in votes.values())
    contradictions = sum(len(v) == 2 and 'tie' not in v.values() and v[1] != v[2]
                         for v in votes.values())
    missing = len(pairs) - sum(len(v) == 2 for v in votes.values())
    print(f'Consistency: {len(kept)}/{len(pairs)} ({len(kept) / max(1, len(pairs)):.1%}); '
          f'ties={ties}, contradictions={contradictions}, incomplete={missing}')
    return kept


def design(pair, winner, base, coefs=COEFS):
    # Taking objective_value differences keeps food-tour and profile overrides exact.
    features = {}
    for side in ('fA', 'fB'):
        if (set(pair[side]) not in (set(objective.FEATURES), set(LEGACY_V7_FEATURES),
                                    set(LEGACY_END_HINGE_FEATURES),
                                    set(LEGACY_MEAL_END_FEATURES), set(LEGACY_START_FEATURES))
                or any(not math.isfinite(v) for v in pair[side].values())):
            raise ValueError('Incompatible/nonfinite features; regenerate with the current schema')
        features[side] = {**{name: 0.0 for name in objective.FEATURES}, **pair[side],
                          'start_slack': float(pair[side].get('start_slack', 0.0)),
                          'meal_missing': float(pair[side].get('meal_missing', 0.0)),
                          'end_slack': float(pair[side].get('end_slack', 0.0)),
                          'end_slack_hinge': float(pair[side].get('end_slack_hinge', 0.0))}
    spec = objective.build_spec(pair['trip'], w=base, profile='balanced')
    delta = {k: features['fA'][k] - features['fB'][k] for k in objective.FEATURES}
    baseline = objective.objective_value(delta, spec)
    x = []
    for name in coefs:
        from dataclasses import replace
        bumped = replace(spec, w={**spec.w, name: spec.w.get(name, 0.0) + 1})
        x.append(objective.objective_value(delta, bumped) - baseline)
    offset = baseline - sum(base.get(k, 0.0) * v for k, v in zip(coefs, x))
    sign = 1 if winner == 'base' else -1
    return sign * offset, [sign * v for v in x]


def loss_gradient(ratios, examples, base_values, regularization):
    loss = regularization * sum((r - 1) ** 2 for r in ratios)
    grad = [2 * regularization * (r - 1) for r in ratios]
    for offset, x in examples:
        z = offset + sum(r * c * v for r, c, v in zip(ratios, base_values, x))
        loss += max(0, -z) + math.log1p(math.exp(-abs(z)))
        p = math.exp(-abs(z))
        wrong = p / (1 + p) if z >= 0 else 1 / (1 + p)
        for j, (c, v) in enumerate(zip(base_values, x)):
            grad[j] -= wrong * c * v
    return loss, grad


def fit(examples, base, regularization=1.0, frozen=()):
    if not examples:
        raise ValueError('No consistent training pairs')
    frozen = set(frozen)
    unknown = frozen - set(COEFS)
    if unknown:
        raise ValueError(f'Unknown frozen coefficients: {sorted(unknown)}')
    examples = [(offset, [0. if k in frozen else v for k, v in zip(COEFS, x)])
                for offset, x in examples]
    values = [base[k] for k in COEFS]
    try:
        from scipy.optimize import minimize
    except ImportError:
        minimize = None
    ratios = [1.0] * len(COEFS)
    if minimize:
        result = minimize(lambda r: loss_gradient(r, examples, values, regularization), ratios,
                          jac=True, method='L-BFGS-B', bounds=[(0, None)] * len(ratios),
                          options={'maxiter': 2000})
        if not result.success:
            raise RuntimeError(result.message)
        ratios = result.x
    else:
        # Projected gradient with backtracking requires only the standard library.
        for _ in range(5000):
            loss, grad = loss_gradient(ratios, examples, values, regularization)
            step = 1.0
            for _ in range(60):
                trial = [max(0, r - step * g) for r, g in zip(ratios, grad)]
                new_loss, _ = loss_gradient(trial, examples, values, regularization)
                if new_loss <= loss:
                    break
                step *= 0.5
            if max(abs(a - b) for a, b in zip(trial, ratios)) < 1e-9:
                break
            ratios = trial
    return {**base, **{k: (base[k] if k in frozen else max(0.0, float(r * c)))
                       for k, r, c in zip(COEFS, ratios, values)}}


def _typical_scales(examples, names):
    scales = {}
    for i, name in enumerate(names):
        values = sorted(abs(row[1][i]) for row in examples if abs(row[1][i]) > 1e-10)
        if not values:
            scales[name] = 1.0
        elif len(values) % 2:
            scales[name] = values[len(values) // 2]
        else:
            scales[name] = (values[len(values) // 2 - 1] + values[len(values) // 2]) / 2
    return scales


def fit_augmented(examples, base, objective_coefs, regularization=1.0, frozen=(),
                  free_coefs=(), scales=None):
    """Fit nonzero weights as ratios; zero-baseline and diagnostic terms additively."""
    if not examples:
        raise ValueError('No consistent training pairs')
    objective_coefs, free_coefs = tuple(objective_coefs), tuple(free_coefs)
    names = objective_coefs + free_coefs
    if len(set(names)) != len(names):
        raise ValueError('Coefficient names must be unique')
    frozen = set(frozen)
    if frozen - set(objective_coefs):
        raise ValueError(f'Unknown frozen coefficients: {sorted(frozen - set(objective_coefs))}')
    scales = dict(scales or _typical_scales(examples, names))
    centers, factors, bounds = [], [], []
    for name in names:
        value = float(base.get(name, 0.0))
        additive = name in free_coefs or value == 0
        scale = float(scales.get(name, 1.0)) if additive else 1.0
        if not math.isfinite(scale) or scale <= 0:
            raise ValueError(f'Invalid feature scale for {name}')
        centers.append(0.0 if additive else 1.0)
        factors.append((1.0 / scale if additive else value)
                       if name not in frozen else 0.0)
        bounds.append((None, None) if name in free_coefs else (0.0, None))
    params = list(centers)

    def loss_gradient(values):
        loss = regularization * sum((v - c) ** 2 for v, c in zip(values, centers))
        grad = [2 * regularization * (v - c) for v, c in zip(values, centers)]
        for offset, x in examples:
            terms = [f * v for f, v in zip(factors, x)]
            z = offset + sum(v * t for v, t in zip(values, terms))
            loss += max(0.0, -z) + math.log1p(math.exp(-abs(z)))
            p = math.exp(-abs(z))
            wrong = p / (1 + p) if z >= 0 else 1 / (1 + p)
            grad = [g - wrong * term for g, term in zip(grad, terms)]
        return loss, grad

    try:
        from scipy.optimize import minimize
    except ImportError:
        minimize = None
    if minimize and params:
        result = minimize(loss_gradient, params, jac=True, method='L-BFGS-B', bounds=bounds,
                          options={'maxiter': 2000})
        if not result.success:
            raise RuntimeError(result.message)
        params = list(result.x)
    elif params:
        for _ in range(5000):
            loss, grad = loss_gradient(params)
            step = 1.0
            for _ in range(60):
                trial = [v - step * g for v, g in zip(params, grad)]
                trial = [max(0.0, v) if bound[0] == 0 else v
                         for v, bound in zip(trial, bounds)]
                if loss_gradient(trial)[0] <= loss:
                    break
                step *= .5
            if max(abs(a - b) for a, b in zip(trial, params)) < 1e-9:
                break
            params = trial
    weights = dict(base)
    free = {}
    for i, name in enumerate(names):
        if name in free_coefs:
            free[name] = float(params[i] / scales[name])
        else:
            value = float(base.get(name, 0.0))
            weights[name] = (value if name in frozen else
                             float(params[i] / scales[name]) if value == 0 else
                             max(0.0, float(params[i] * value)))
    return {'weights': weights, 'free': free, 'scales': scales}


def split(data, holdout):
    ids = sorted({pair['id'] for pair, _ in data})
    if len(ids) < 2:
        raise ValueError('Need at least two request ids for train/holdout')
    random.Random(42).shuffle(ids)
    held = set(ids[:max(1, min(len(ids) - 1, round(len(ids) * holdout)) )])
    return ([p for p in data if p[0]['id'] not in held], [p for p in data if p[0]['id'] in held])


def accuracy(examples, weights, coefs=COEFS):
    if not examples:
        raise ValueError('Cannot compute accuracy without examples')
    return sum(offset + sum(weights.get(k, 0.0) * v for k, v in zip(coefs, x)) > 0
               for offset, x in examples) / len(examples)


def _pair_logloss(pairs, winners, weights, base, coefs=COEFS):
    losses = []
    for pair, winner in zip(pairs, winners):
        offset, x = design(pair, 'base', base, coefs)
        score = offset + sum(weights.get(k, 0.0) * v for k, v in zip(coefs, x))
        signed = score if winner == 'base' else -score
        losses.append(max(0., -signed) + math.log1p(math.exp(-abs(signed))))
    if not losses:
        raise ValueError('Cannot compute log-loss without consistent pairs')
    return sum(losses) / len(losses)


def coefficient_signal(pairs, base, coefs=COEFS):
    if not pairs:
        raise ValueError('Cannot measure coefficient signal without training pairs')
    designs = [design(pair, 'base', base, coefs)[1] for pair in pairs]
    return {name: sum(abs(row[i]) > 1e-8 for row in designs) / len(designs)
            for i, name in enumerate(coefs)}


def freeze_coefficients(shares, forced=(), allowed=COEFS):
    forced = set(forced)
    unknown = forced - set(allowed)
    if unknown:
        raise ValueError(f'Unknown frozen coefficients: {sorted(unknown)}')
    return {k for k, share in shares.items() if share < .05} | forced


def fit_pool(pairs, winners, base, frozen=(), lambdas=POOL_LAMBDAS, extra_coefs=()):
    """Select lambda on validation, fitting each candidate on train pairs only."""
    if len(pairs) != len(winners):
        raise ValueError('Pool pairs and winners must have the same length')
    train = [(p, w) for p, w in zip(pairs, winners) if p['split'] == 'train']
    validation = [(p, w) for p, w in zip(pairs, winners) if p['split'] == 'validation']
    if not train or not validation:
        raise ValueError('Consistent train and validation pairs are both required')
    coefs = tuple(COEFS) + tuple(extra_coefs)
    if set(extra_coefs) - {'w_wait', 'w_start'}:
        raise ValueError(f'Unsupported extra coefficients: {sorted(set(extra_coefs) - {"w_wait", "w_start"})}')
    train_examples = [design(p, w, base, coefs) for p, w in train]
    validation_pairs, validation_winners = zip(*validation)
    scores = {}
    for regularization in lambdas:
        candidate = (fit(train_examples, base, regularization, frozen=frozen)
                     if not extra_coefs else
                     fit_augmented(train_examples, base, coefs, regularization,
                                   frozen=frozen)['weights'])
        scores[str(regularization)] = _pair_logloss(validation_pairs, validation_winners,
                                                    candidate, base, coefs)
    best_lambda = min(lambdas, key=lambda value: scores[str(value)])
    learned = (fit(train_examples, base, best_lambda, frozen=frozen)
               if not extra_coefs else
               fit_augmented(train_examples, base, coefs, best_lambda,
                             frozen=frozen)['weights'])
    return learned, best_lambda, scores


def _percentile(sorted_values, fraction):
    position = (len(sorted_values) - 1) * fraction
    lower = int(position)
    upper = min(lower + 1, len(sorted_values) - 1)
    weight = position - lower
    return sorted_values[lower] * (1 - weight) + sorted_values[upper] * weight


def bootstrap_accuracy_difference(pairs, winners, base, learned, draws=2000, seed=42,
                                  coefs=COEFS):
    """Percentile CI for learned-minus-v1 accuracy, resampling request clusters."""
    if len(pairs) != len(winners) or not pairs or draws < 1:
        raise ValueError('Bootstrap requires paired test data and positive draws')
    grouped = {}
    for pair, winner in zip(pairs, winners):
        grouped.setdefault(pair['id'], []).append((pair, winner))
    ids = sorted(grouped)
    if len(ids) < 2:
        raise ValueError('Request bootstrap needs at least two test request IDs')

    def difference(sampled_ids):
        rows_ = [item for request_id in sampled_ids for item in grouped[request_id]]
        base_correct = learned_correct = 0
        for pair, winner in rows_:
            offset, x = design(pair, 'base', base, coefs)
            target = winner == 'base'
            base_correct += ((offset + sum(base.get(k, 0.0) * v for k, v in zip(coefs, x)) > 0)
                             == target)
            learned_correct += ((offset + sum(learned.get(k, 0.0) * v for k, v in zip(coefs, x)) > 0)
                                == target)
        return (learned_correct - base_correct) / len(rows_)

    rng = random.Random(seed)
    values = sorted(difference([rng.choice(ids) for _ in ids]) for _ in range(draws))
    return {'draws': draws, 'seed': seed, 'request_ids': len(ids),
            'low': _percentile(values, .025), 'high': _percentile(values, .975)}


def load_pool_labels(folder, pairs, allow_partial=False, labels_dir='labels'):
    """Map local chunk labels to global rows and validate every key against its pair."""
    folder = Path(folder)
    chunks = json.loads((folder / 'chunks.json').read_text(encoding='utf-8'))
    if not isinstance(chunks, list) or not chunks:
        raise ValueError('Pool batch has no chunks')
    expected_start = 1
    labels, global_key = [], {}
    for chunk in chunks:
        name, start, count = chunk['name'], int(chunk['global_pair_start']), int(chunk['pairs'])
        if not name.startswith('chunk') or not name[5:].isdigit():
            raise ValueError(f'Invalid chunk name: {name}')
        if start != expected_start or count < 1 or start + count - 1 > len(pairs):
            raise ValueError('Pool chunk offsets are missing, overlapping or out of range')
        expected_start += count
        local_pairs = pairs[start - 1:start - 1 + count]
        if len(local_pairs) != count:
            raise ValueError('Pool chunk extends past pairs.jsonl')
        key_path = folder / 'keys' / f'{name}.md.key.json'
        label_path = folder / labels_dir / f'{name}.labels.jsonl'
        key = json.loads(key_path.read_text(encoding='utf-8'))
        expected_key = {f'P{k}-{attempt}' for k in range(1, count + 1) for attempt in (1, 2)}
        if set(key) != expected_key:
            raise ValueError(f'Chunk key is incomplete or unexpected: {name}')
        for local, pair in enumerate(local_pairs, 1):
            for attempt in (1, 2):
                item = key[f'P{local}-{attempt}']
                if (item.get('id') != pair.get('id')
                        or item.get('pair_sha256') != pair_hash(pair)
                        or item.get('left') not in ('base', 'perturbed')):
                    raise ValueError(f'Chunk key does not match pair {name}:P{local}-{attempt}')
                global_key[f'P{start + local - 1}-{attempt}'] = item
        if not label_path.is_file():
            if not allow_partial:
                raise ValueError(f'Missing chunk labels: {label_path}')
            continue
        local_labels = rows(label_path)
        seen = set()
        expected_labels = expected_key_to_pairs(count)
        for label in local_labels:
            local, attempt = int(label['pair']), int(label['pass'])
            token = (local, attempt)
            if token not in expected_labels:
                raise ValueError(f'Unexpected local pair/pass label in {name}: {token}')
            if token in seen:
                raise ValueError(f'Duplicate local pair/pass label in {name}: {token}')
            seen.add(token)
            mapped = {**label, 'pair': start + local - 1}
            labels.append(mapped)
        if not allow_partial and seen != expected_labels:
            raise ValueError(f'Chunk labels are incomplete: {label_path}')
    if expected_start != len(pairs) + 1:
        raise ValueError('Chunks do not cover all pairs.jsonl rows')
    kept = consistent(pairs, labels, global_key)
    votes = {}
    for label in labels:
        index, attempt = int(label['pair']) - 1, int(label['pass'])
        mapping = global_key[f"P{label['pair']}-{attempt}"]
        left_vote = label['winner'] == 'left'
        vote = ('tie' if label['winner'] == 'tie' else
                mapping['left'] if left_vote else
                ('perturbed' if mapping['left'] == 'base' else 'base'))
        votes.setdefault(index, {})[attempt] = {'vote': vote, 'winner': label['winner']}
    return kept, votes


def label_model_provenance(folder, labels_dir, chunks):
    """Read actual model IDs from judge sidecars without opening label contents."""
    folder = Path(folder)
    found = {}
    for chunk in chunks:
        name = chunk['name']
        label_path = folder / labels_dir / f'{name}.labels.jsonl'
        if not label_path.is_file():
            continue
        provenance_path = Path(str(label_path) + '.provenance.json')
        if not provenance_path.is_file():
            found[name] = ['unknown']
            continue
        provenance = json.loads(provenance_path.read_text(encoding='utf-8'))
        actual = {str(model) for session in provenance.get('sessions', [])
                  for model in (session.get('model_usage') or {})}
        found[name] = sorted(actual) or [str(provenance.get('model_requested') or 'unknown')]
    models = sorted({model for values in found.values() for model in values if model != 'unknown'})
    return models, found


def expected_key_to_pairs(count):
    return {(k, attempt) for k in range(1, count + 1) for attempt in (1, 2)}


def consistency_report(pairs, votes, kept):
    row_by_identity = {id(pair): index for index, pair in enumerate(pairs)}
    kept_indices = {row_by_identity[id(pair)] for pair, _ in kept}

    def summarize(indices):
        ties = contradictions = complete = 0
        per_pass = {1: {'left': 0, 'decisive': 0}, 2: {'left': 0, 'decisive': 0}}
        for index in indices:
            pair_votes = votes.get(index, {})
            values = [pair_votes[a]['vote'] for a in (1, 2) if a in pair_votes]
            complete += len(pair_votes) == 2
            ties += 'tie' in values
            contradictions += (len(values) == 2 and 'tie' not in values and values[0] != values[1])
            for attempt, item in pair_votes.items():
                if item['winner'] != 'tie':
                    per_pass[attempt]['decisive'] += 1
                    per_pass[attempt]['left'] += item['winner'] == 'left'
        n = len(indices)
        return {'pairs': n, 'complete': complete, 'kept': sum(i in kept_indices for i in indices),
                'ties': ties, 'contradictions': contradictions, 'incomplete': n - complete,
                'left_vote_share': {str(attempt): (v['left'] / v['decisive']
                                                   if v['decisive'] else None)
                                    for attempt, v in per_pass.items()}}

    result = {'overall': summarize(list(range(len(pairs)))), 'by_split': {}}
    for split_name in ('train', 'validation', 'test'):
        result['by_split'][split_name] = summarize([i for i, p in enumerate(pairs)
                                                    if p['split'] == split_name])
    return result


def load_pool_batches(batch_dirs, labels_dirs, allow_partial, base, allow_mixed_judges=False,
                      recompute_wait=False):
    if not batch_dirs or len(batch_dirs) != len(labels_dirs):
        raise ValueError('Supply one labels directory for each pool batch')
    pairs, kept, votes, manifests, label_models = [], [], {}, [], []
    # Inspect every sidecar before loading labels, so mixed-model data is refused
    # before any of its votes can enter the training set.
    for batch_dir, labels_dir in zip(batch_dirs, labels_dirs):
        folder = Path(batch_dir)
        chunks = json.loads((folder / 'chunks.json').read_text(encoding='utf-8'))
        models, chunks_by_name = label_model_provenance(folder, labels_dir, chunks)
        if len(models) > 1 and not allow_mixed_judges:
            raise ValueError(f'Label folder mixes judge models: {folder / labels_dir}: {models}')
        label_models.append({'batch': str(folder.resolve()), 'label_folder': labels_dir,
                             'models': models or ['unknown'], 'chunks': chunks_by_name})
    actual_models = sorted({model for item in label_models for model in item['models']
                            if model != 'unknown'})
    if len(actual_models) > 1 and not allow_mixed_judges:
        raise ValueError(f'Pool batches mix judge models: {actual_models}')
    _wait_pois = None
    if recompute_wait:
        from BE.eval.baselines import load_pois
        snapshot = Path(__file__).resolve().parents[2] / 'data' / 'snapshots' / 'danang-v2'
        _wait_pois = {poi['poi_id']: poi for poi in load_pois(snapshot)}
    seen_requests = set()
    for batch_dir, labels_dir in zip(batch_dirs, labels_dirs):
        folder = Path(batch_dir)
        pair_path = folder / 'pairs.jsonl'
        batch_pairs = rows(pair_path)
        meta = validate_dataset(pair_path, batch_pairs, base)
        if meta.get('mode') not in ('pool', 'ab'):
            raise ValueError(f'Not a pool/ab dataset: {pair_path}')
        request_ids = set(meta.get('request_ids', []))
        repeated = seen_requests & request_ids
        if repeated:
            raise ValueError(f'Request IDs repeat across pool batches: {sorted(repeated)[:5]}')
        seen_requests.update(request_ids)
        if any(pair.get('split') not in ('train', 'validation', 'test') for pair in batch_pairs):
            raise ValueError(f'Pool pair is missing its frozen split: {pair_path}')
        batch_kept, batch_votes = load_pool_labels(folder, batch_pairs, allow_partial, labels_dir)
        wait_recompute = ({'enabled': True, **recompute_wait_features(batch_pairs, _wait_pois)}
                          if recompute_wait else
                          {'enabled': False, 'pairs': len(batch_pairs), 'delta_wait_changed': 0})
        print(f"[train_bt] {folder.name}: Δwait changed "
              f"{wait_recompute['delta_wait_changed']}/{wait_recompute['pairs']} pairs; "
              f"Δstart_slack changed "
              f"{wait_recompute.get('delta_start_slack_changed', 0)}/{wait_recompute['pairs']} pairs "
              f"(recompute={'on' if recompute_wait else 'off'})", flush=True)
        offset = len(pairs)
        votes.update({offset + index: value for index, value in batch_votes.items()})
        pairs.extend(batch_pairs)
        kept.extend(batch_kept)
        manifests.append({'path': str(pair_path.resolve()),
                          'dataset_sha256': meta['dataset_sha256'],
                          'request_ids': len(request_ids), 'pairs': len(batch_pairs),
                          'wait_recompute': wait_recompute})
    return pairs, kept, votes, manifests, label_models


def train_pool(kept, base, forced_freeze=(), extra_coefs=()):
    train = [(p, w) for p, w in kept if p['split'] == 'train']
    validation = [(p, w) for p, w in kept if p['split'] == 'validation']
    test = [(p, w) for p, w in kept if p['split'] == 'test']
    if not train or not validation or not test:
        raise ValueError('Consistent train, validation and test pairs are all required')
    coefs = tuple(COEFS) + tuple(extra_coefs)
    if set(extra_coefs) - {'w_wait', 'w_start'}:
        raise ValueError(f'Unsupported extra coefficients: {sorted(set(extra_coefs) - {"w_wait", "w_start"})}')
    shares = coefficient_signal([p for p, _ in train], base, coefs)
    frozen = freeze_coefficients(shares, forced_freeze, allowed=coefs)
    learned, best_lambda, validation_scores = fit_pool(
        [p for p, _ in kept], [w for _, w in kept], base, frozen=frozen,
        extra_coefs=extra_coefs)
    test_pairs, test_winners = zip(*test)
    test_examples = [design(p, winner, base, coefs) for p, winner in test]
    base_metrics = {'accuracy': accuracy(test_examples, base, coefs),
                    'log_loss': _pair_logloss(test_pairs, test_winners, base, base, coefs)}
    learned_metrics = {'accuracy': accuracy(test_examples, learned, coefs),
                       'log_loss': _pair_logloss(test_pairs, test_winners, learned, base, coefs)}
    bootstrap = bootstrap_accuracy_difference(test_pairs, test_winners, base, learned, coefs=coefs)
    return learned, {'lambda': best_lambda, 'validation_log_loss': validation_scores,
                     'learnable_coefs': list(coefs),
                     'frozen': sorted(frozen), 'signal_share': shares,
                     'train_pairs': len(train), 'validation_pairs': len(validation),
                     'test_pairs': len(test), 'test': {'v1': base_metrics,
                         'learned': learned_metrics,
                         'accuracy_difference_learned_minus_v1': learned_metrics['accuracy'] - base_metrics['accuracy'],
                         'bootstrap_95_ci': bootstrap}}


DIAGNOSTIC_FEATURES = ('fee', 'start_slack', 'end_slack', 'meals', 'stops')
DIAGNOSTIC_SCALE = {'fee': 100_000.0, 'start_slack': 1.0, 'end_slack': 1.0,
                    'meals': 1.0, 'stops': 1.0}


def _clock_minutes(value):
    hour, minute = (int(part) for part in value.split(':', 1))
    return hour * 60 + minute


def diagnostic_values(pair, side):
    plan = pair[side]
    totals = plan['totals']
    stops = plan.get('stops') or []
    start = _clock_minutes(pair['trip']['start_time'])
    end = _clock_minutes(pair['trip']['end_time'])
    first_start = _clock_minutes(stops[0]['start']) if stops else start
    last_end = _clock_minutes(stops[-1]['end']) if stops else start
    return {'fee': float(totals['fee_per_person']) / DIAGNOSTIC_SCALE['fee'],
            'start_slack': float(first_start - start),
            'end_slack': float(end - last_end),
            'meals': float(totals['meals']),
            'stops': float(totals['stops'])}


def diagnostic_design(pair, winner):
    a, b = diagnostic_values(pair, 'A'), diagnostic_values(pair, 'B')
    sign = 1 if winner == 'base' else -1
    return [sign * (a[name] - b[name]) for name in DIAGNOSTIC_FEATURES]


def sign_agreement(kept):
    checks = {'less_waiting': 0, 'less_riding': 0, 'lower_fee': 0, 'more_meals': 0}
    for pair, winner in kept:
        chosen, other = ('A', 'B') if winner == 'base' else ('B', 'A')
        chosen_totals, other_totals = pair[chosen]['totals'], pair[other]['totals']
        chosen_ride = chosen_totals['ride_min'] + chosen_totals.get('return_ride_min', 0)
        other_ride = other_totals['ride_min'] + other_totals.get('return_ride_min', 0)
        checks['less_waiting'] += pair['f' + chosen]['wait'] < pair['f' + other]['wait']
        checks['less_riding'] += chosen_ride < other_ride
        checks['lower_fee'] += chosen_totals['fee_per_person'] < other_totals['fee_per_person']
        checks['more_meals'] += chosen_totals['meals'] > other_totals['meals']
    return {'decisive_consistent_pairs': len(kept),
            'shares': {name: count / max(1, len(kept)) for name, count in checks.items()},
            'counts': checks}


def value_only_design(pair, winner, base):
    w = dict(base)
    for name in COEFS:
        w[name] = 0.0
    for name in ('w_rain', 'w_wait', 'meal_crowd_food_tour', 'dup_market_food_tour'):
        if name in w:
            w[name] = 0.0
    spec = objective.build_spec(pair['trip'], w=w, profile='balanced')
    delta = {k: pair['fA'][k] - pair['fB'][k] for k in objective.FEATURES}
    offset = objective.objective_value(delta, spec)
    sign = 1 if winner == 'base' else -1
    return sign * offset, [sign * value for value in diagnostic_design(pair, 'base')]


def _augmented_score(example, model, objective_coefs, free_coefs):
    offset, x = example
    names = tuple(objective_coefs) + tuple(free_coefs)
    coefs = [model['weights'].get(k, 0.0) for k in objective_coefs]
    coefs += [model['free'].get(k, 0.0) for k in free_coefs]
    return offset + sum(w * v for w, v in zip(coefs, x))


def fit_augmented_pool(kept, base, design_fn, objective_coefs, free_coefs=(), frozen=(),
                       lambdas=POOL_LAMBDAS):
    train = [(p, w) for p, w in kept if p['split'] == 'train']
    validation = [(p, w) for p, w in kept if p['split'] == 'validation']
    if not train or not validation:
        raise ValueError('Consistent train and validation pairs are both required')
    train_examples = [design_fn(p, w) for p, w in train]
    scores = {}
    for regularization in lambdas:
        model = fit_augmented(train_examples, base, objective_coefs, regularization,
                              frozen=frozen, free_coefs=free_coefs)
        losses = []
        for pair, winner in validation:
            signed = _augmented_score(design_fn(pair, winner), model, objective_coefs, free_coefs)
            losses.append(max(0.0, -signed) + math.log1p(math.exp(-abs(signed))))
        scores[str(regularization)] = sum(losses) / len(losses)
    best = min(lambdas, key=lambda value: scores[str(value)])
    return (fit_augmented(train_examples, base, objective_coefs, best, frozen=frozen,
                          free_coefs=free_coefs), best, scores)


def _evaluate_ablation(kept, base, model, design_fn, objective_coefs, free_coefs=(), draws=2000):
    test = [(p, w) for p, w in kept if p['split'] == 'test']
    if not test:
        raise ValueError('Ablation requires frozen test pairs')
    by_request = {}
    v1_scores, model_scores = [], []
    for pair, winner in test:
        example = design_fn(pair, winner)
        score = _augmented_score(example, model, objective_coefs, free_coefs)
        offset, x = design(pair, winner, base)
        baseline = offset + sum(base[k] * v for k, v in zip(COEFS, x))
        model_scores.append(score); v1_scores.append(baseline)
        by_request.setdefault(pair['id'], []).append((baseline > 0, score > 0))
    def metrics(scores):
        return {'accuracy': sum(value > 0 for value in scores) / len(scores),
                'log_loss': sum(max(0.0, -v) + math.log1p(math.exp(-abs(v)))
                                for v in scores) / len(scores)}
    rng = random.Random(42); ids = sorted(by_request); differences = []
    if len(ids) < 2:
        raise ValueError('Request bootstrap needs at least two test request IDs')
    for _ in range(draws):
        rows_ = [row for request_id in (rng.choice(ids) for _ in ids)
                 for row in by_request[request_id]]
        differences.append((sum(model_ok for _, model_ok in rows_)
                            - sum(v1_ok for v1_ok, _ in rows_)) / len(rows_))
    differences.sort()
    return {'v1': metrics(v1_scores), 'model': metrics(model_scores),
            'accuracy_difference_learned_minus_v1': metrics(model_scores)['accuracy'] - metrics(v1_scores)['accuracy'],
            'bootstrap_95_ci': {'draws': draws, 'seed': 42, 'request_ids': len(ids),
                                'low': _percentile(differences, .025),
                                'high': _percentile(differences, .975)}}


def _bootstrap_diagnostic_coefficients(kept, base, design_fn, objective_coefs,
                                        free_coefs, frozen, regularization, draws=500):
    grouped = {}
    for pair, winner in kept:
        if pair['split'] == 'train':
            grouped.setdefault(pair['id'], []).append((pair, winner))
    ids = sorted(grouped)
    rng = random.Random(42)
    samples = {name: [] for name in free_coefs}
    for _ in range(draws):
        sample = [row for request_id in (rng.choice(ids) for _ in ids)
                  for row in grouped[request_id]]
        examples = [design_fn(pair, winner) for pair, winner in sample]
        model = fit_augmented(examples, base, objective_coefs, regularization,
                              frozen=frozen, free_coefs=free_coefs)
        for name in free_coefs:
            samples[name].append(model['free'][name])
    result = {}
    for name, values in samples.items():
        values.sort()
        result[name] = {'estimate_from_full_train': None, 'low': _percentile(values, .025),
                        'high': _percentile(values, .975)}
    return result


def _ablation_weight_file(path, base, model, coefs, frozen):
    output = dict(base)
    output.update({name: model['weights'][name] for name in coefs if name not in frozen})
    output['note'] = 'BT ablation (b): current learnable set plus additive w_wait; diagnostic features excluded.'
    Path(path).parent.mkdir(parents=True, exist_ok=True)
    Path(path).write_text(json.dumps(output, indent=2, ensure_ascii=False) + '\n', encoding='utf-8')
    return output


def ablation_batches_main(batch_dirs, ablation_path, weights_path, labels_dirs=None,
                          allow_mixed_judges=False):
    base = objective.weights('v1')
    labels_dirs = labels_dirs or ['labels'] * len(batch_dirs)
    pairs, kept, votes, manifests, label_models = load_pool_batches(
        batch_dirs, labels_dirs, False, base, allow_mixed_judges, recompute_wait=True)
    if not kept:
        raise ValueError('No consistent labelled pairs for ablation')
    train_pairs = [p for p, _ in kept if p['split'] == 'train']
    current_shares = coefficient_signal(train_pairs, base)
    current_frozen = freeze_coefficients(current_shares)
    wait_coefs = tuple(COEFS) + ('w_wait',)
    wait_shares = coefficient_signal(train_pairs, base, wait_coefs)
    wait_frozen = freeze_coefficients(wait_shares, allowed=wait_coefs)

    a_weights, a_fit = train_pool(kept, base)
    a_model = {'weights': a_weights, 'free': {}, 'scales': {}}
    a_design = lambda p, w: design(p, w, base, COEFS)
    a_test = _evaluate_ablation(kept, base, a_model, a_design, COEFS)

    def objective_design_for(coefs):
        return lambda p, w: design(p, w, base, coefs)

    b_design = objective_design_for(wait_coefs)
    b_model, b_lambda, b_scores = fit_augmented_pool(
        kept, base, b_design, wait_coefs, frozen=wait_frozen)
    b_test = _evaluate_ablation(kept, base, b_model, b_design, wait_coefs)

    def combined_design(pair, winner):
        offset, objective_x = design(pair, winner, base, wait_coefs)
        return offset, objective_x + diagnostic_design(pair, winner)

    diag_frozen = wait_frozen
    c_model, c_lambda, c_scores = fit_augmented_pool(
        kept, base, combined_design, wait_coefs, DIAGNOSTIC_FEATURES, diag_frozen)
    c_test = _evaluate_ablation(kept, base, c_model, combined_design, wait_coefs,
                                DIAGNOSTIC_FEATURES)

    def value_only_diagnostic(pair, winner):
        return value_only_design(pair, winner, base)

    d_model, d_lambda, d_scores = fit_augmented_pool(
        kept, base, value_only_diagnostic, (), DIAGNOSTIC_FEATURES)
    d_test = _evaluate_ablation(kept, base, d_model, value_only_diagnostic, (), DIAGNOSTIC_FEATURES)

    c_ci = _bootstrap_diagnostic_coefficients(kept, base, combined_design, wait_coefs,
                                               DIAGNOSTIC_FEATURES, diag_frozen, c_lambda)
    d_ci = _bootstrap_diagnostic_coefficients(kept, base, value_only_diagnostic, (),
                                               DIAGNOSTIC_FEATURES, (), d_lambda)
    for name in DIAGNOSTIC_FEATURES:
        c_ci[name]['estimate_from_full_train'] = c_model['free'][name]
        d_ci[name]['estimate_from_full_train'] = d_model['free'][name]

    ablation = {
        'datasets': manifests, 'label_models': label_models,
        'pairs_total': len(pairs), 'consistent_pairs': len(kept),
        'split_pairs': {split_name: sum(pair['split'] == split_name for pair, _ in kept)
                        for split_name in ('train', 'validation', 'test')},
        'variants': {
            'a_current_learnable_set': {'lambda': a_fit['lambda'], 'validation_log_loss': a_fit['validation_log_loss'], 'test': a_test},
            'b_plus_w_wait': {'lambda': b_lambda, 'validation_log_loss': b_scores, 'test': b_test,
                              'w_wait': b_model['weights']['w_wait'],
                              'additive_scale': b_model['scales']['w_wait']},
            'c_plus_w_wait_and_diagnostics': {'lambda': c_lambda, 'validation_log_loss': c_scores,
                'test': c_test, 'diagnostic_coefficients': c_ci,
                'diagnostic_feature_scales': c_model['scales']},
            'd_diagnostics_with_value_only': {'lambda': d_lambda, 'validation_log_loss': d_scores,
                'test': d_test, 'diagnostic_coefficients': d_ci,
                'diagnostic_feature_scales': d_model['scales']},
        },
        'diagnostic_feature_units': {'fee': '100k VND per person', 'start_slack': 'minutes',
                                     'end_slack': 'minutes',
                                     'meals': 'count', 'stops': 'count'},
        'diagnostic_coefficient_bootstrap': {'draws': 500, 'seed': 42,
            'resampling_unit': 'train request ID', 'interval': 'percentile 95%'},
        'sign_agreement': sign_agreement(kept),
    }
    saved = _ablation_weight_file(weights_path, base, b_model, wait_coefs, wait_frozen)
    if set(saved) & set(DIAGNOSTIC_FEATURES):
        raise AssertionError('Diagnostic feature leaked into objective weights')
    Path(ablation_path).parent.mkdir(parents=True, exist_ok=True)
    Path(ablation_path).write_text(json.dumps(ablation, indent=2, ensure_ascii=False) + '\n', encoding='utf-8')
    readme = ('# Objective feature ablation\n\n'
              f"Same frozen request splits for {len(kept)} consistent pairs. Model (b) weights are in `{Path(weights_path).name}`; "
              'diagnostic columns are free-sign analysis terms and are not written to that weights file. '
              'Lambda is selected on validation; final metrics use the frozen test split.\n')
    Path(ablation_path).with_name('README.md').write_text(readme, encoding='utf-8')
    return ablation


def pool_main(batch_dir, out_weights, allow_partial=False, forced_freeze=(), labels_dir='labels',
              allow_mixed_judges=False, extra_coefs=(), ablation_out=None,
              recompute_wait=None):
    if ablation_out:
        return ablation_batches_main([batch_dir], ablation_out, out_weights,
                                     labels_dirs=[labels_dir], allow_mixed_judges=allow_mixed_judges)
    return pool_batches_main([batch_dir], out_weights, allow_partial, forced_freeze,
                             labels_dirs=[labels_dir], allow_mixed_judges=allow_mixed_judges,
                             extra_coefs=extra_coefs, recompute_wait=recompute_wait)


def pool_batches_main(batch_dirs, out_weights, allow_partial=False, forced_freeze=(), labels_dirs=None,
                      allow_mixed_judges=False, extra_coefs=(), ablation_out=None,
                      recompute_wait=None):
    if ablation_out:
        return ablation_batches_main(batch_dirs, ablation_out, out_weights, labels_dirs,
                                     allow_mixed_judges)
    base = objective.weights('v1')
    recompute_wait = resolve_recompute_wait(extra_coefs, recompute_wait)
    labels_dirs = labels_dirs or ['labels'] * len(batch_dirs)
    pairs, kept, votes, manifests, label_models = load_pool_batches(batch_dirs, labels_dirs,
                                                                    allow_partial, base, allow_mixed_judges,
                                                                    recompute_wait)
    consistency = consistency_report(pairs, votes, kept)
    learned, fit_report = train_pool(kept, base, forced_freeze, extra_coefs)
    frozen = set(fit_report['frozen'])
    output = dict(base)
    learned_coefs = tuple(COEFS) + tuple(extra_coefs)
    output.update({k: learned[k] for k in learned_coefs if k not in frozen})
    batch_names = ','.join(Path(path).name for path in batch_dirs)
    output['note'] = (f"Bradley-Terry trained from {batch_names}; consistent pairs "
                      f"train/validation/test={fit_report['train_pairs']}/"
                      f"{fit_report['validation_pairs']}/{fit_report['test_pairs']}; "
                      f"lambda={fit_report['lambda']}; frozen={','.join(sorted(frozen)) or 'none'}; "
                      'nonnegative coefficients, value anchored at v1; profile overrides unchanged.')
    out_path = Path(out_weights)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(json.dumps(output, indent=2, ensure_ascii=False) + '\n', encoding='utf-8')

    explicit = set(forced_freeze)
    coefficient_report = {}
    frozen_reasons = {}
    for name in learned_coefs:
        share = fit_report['signal_share'][name]
        reasons = []
        if share < .05:
            reasons.append('train design signal below 5%')
        if name in explicit:
            reasons.append('explicit --freeze')
        if reasons:
            frozen_reasons[name] = reasons
        coefficient_report[name] = {
            'train_nonzero_share': share, 'frozen': name in frozen,
            'freeze_reasons': reasons,
            'v1': base.get(name, 0.0), 'learned': output[name],
            'ratio_to_v1': output[name] / base[name] if base.get(name, 0.0) else None}
    report = {
        'datasets': manifests,
        'label_models': label_models,
        'pairs_total': len(pairs), 'consistent_pairs': len(kept),
        'consistency': consistency,
        'fitting': {k: fit_report[k] for k in ('train_pairs', 'validation_pairs', 'test_pairs',
                                                'lambda', 'validation_log_loss', 'frozen', 'signal_share')},
        'coefficient_ratios': coefficient_report, 'test': fit_report['test'],
        'weights_file': str(out_path.resolve()), 'allow_partial': allow_partial,
        'wait_recompute_enabled': recompute_wait}
    report_path = out_path.with_name('train_report.json')
    report_path.write_text(json.dumps(report, indent=2, ensure_ascii=False) + '\n', encoding='utf-8')
    print(json.dumps({'weights': str(out_path), 'report': str(report_path),
                      'consistent_pairs': len(kept), 'frozen': frozen_reasons,
                      'lambda': fit_report['lambda'], 'test': fit_report['test']},
                     indent=2, ensure_ascii=False))
    return report


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('positional', nargs='*', help='Pilot mode: pairs labels out_weights')
    parser.add_argument('--pool', nargs=2, metavar=('BATCH_DIR', 'OUT_WEIGHTS'),
                        help='Train from a frozen pool batch')
    parser.add_argument('--pool-batches', nargs='+', metavar='BATCH_DIR',
                        help='Train from multiple frozen pool batches')
    parser.add_argument('--out', help='Weights output path for --pool-batches')
    parser.add_argument('--labels-dir', default='labels', help='Pool mode: label folder inside the batch (e.g. labels_opus)')
    parser.add_argument('--labels-dirs', nargs='+', metavar='LABELS_DIR',
                        help='One label folder name per --pool-batches directory')
    parser.add_argument('--allow-partial', action='store_true',
                        help='Allow missing chunk/pair labels (pool mode only)')
    parser.add_argument('--allow-mixed-judges', action='store_true',
                        help='Allow labels from different actual judge models')
    parser.add_argument('--extra-coefs', nargs='+', default=[], metavar='COEFFICIENT',
                        help='Additional objective coefficients (w_wait, w_start; comma or space separated)')
    wait_group = parser.add_mutually_exclusive_group()
    wait_group.add_argument('--recompute-wait', dest='recompute_wait', action='store_true', default=None,
                            help='Recompute shown-plan wait/start_slack in memory before fitting')
    wait_group.add_argument('--no-recompute-wait', dest='recompute_wait', action='store_false',
                            help='Use stored features (default when neither w_wait nor w_start is learnable)')
    parser.set_defaults(recompute_wait=None)
    parser.add_argument('--ablation-out', help='Write frozen-split feature ablation JSON (pool-batches mode)')
    parser.add_argument('--freeze', nargs='*', default=[], metavar='COEFFICIENT',
                        help='Keep these coefficients at v1 in pool mode')
    parser.add_argument('--lambda', dest='regularization', type=float, default=1.0)
    parser.add_argument('--holdout', type=float, default=0.25)
    parser.add_argument('--key', help='Renderer .md.key.json; otherwise auto-discover a unique sidecar')
    args = parser.parse_args()
    args.extra_coefs = [name for item in args.extra_coefs for name in item.split(',') if name]
    if args.pool_batches:
        if args.pool or args.positional:
            parser.error('Do not combine --pool-batches with --pool or pilot positional arguments')
        if not args.out:
            parser.error('--pool-batches requires --out')
        if args.labels_dir != 'labels':
            parser.error('Use --labels-dirs with --pool-batches')
        if args.labels_dirs and len(args.labels_dirs) != len(args.pool_batches):
            parser.error('Provide exactly one --labels-dirs value per batch')
        if args.regularization != 1.0 or args.holdout != .25 or args.key:
            parser.error('--lambda, --holdout and --key apply only to pilot mode')
        unknown = set(args.freeze) - set(COEFS)
        if unknown:
            parser.error(f'Unknown frozen coefficients: {sorted(unknown)}')
        if set(args.extra_coefs) - {'w_wait', 'w_start'}:
            parser.error('Currently supported --extra-coefs: w_wait,w_start')
        if args.ablation_out and args.extra_coefs:
            parser.error('--extra-coefs is part of the ablation variants; omit it with --ablation-out')
        if args.ablation_out and args.recompute_wait:
            parser.error('--recompute-wait is for BT fitting, not feature ablation')
        try:
            pool_batches_main(args.pool_batches, args.out, args.allow_partial,
                              args.freeze, args.labels_dirs, args.allow_mixed_judges,
                              args.extra_coefs, args.ablation_out, args.recompute_wait)
        except (ValueError, FileNotFoundError, KeyError) as exc:
            parser.error(str(exc))
        return
    if args.pool:
        if args.positional:
            parser.error('Do not combine --pool with pilot positional arguments')
        if args.regularization != 1.0 or args.holdout != .25 or args.key:
            parser.error('--lambda, --holdout and --key apply only to pilot mode')
        unknown = set(args.freeze) - set(COEFS)
        if unknown:
            parser.error(f'Unknown frozen coefficients: {sorted(unknown)}')
        if set(args.extra_coefs) - {'w_wait', 'w_start'}:
            parser.error('Currently supported --extra-coefs: w_wait,w_start')
        try:
            pool_main(args.pool[0], args.pool[1], args.allow_partial, args.freeze, args.labels_dir,
                      args.allow_mixed_judges, args.extra_coefs, args.ablation_out,
                      args.recompute_wait)
        except (ValueError, FileNotFoundError, KeyError) as exc:
            parser.error(str(exc))
        return
    if (args.allow_partial or args.allow_mixed_judges or args.freeze or args.labels_dirs
            or args.out or args.extra_coefs or args.ablation_out):
        parser.error('Pool-only options require --pool or --pool-batches')
    if len(args.positional) != 3:
        parser.error('Pilot mode requires pairs labels out_weights')
    if args.regularization < 0 or not 0 < args.holdout < 1:
        parser.error('lambda must be nonnegative; holdout must be between zero and one')
    pairs_path, labels_path, out_weights = args.positional
    keys = sorted({p.resolve() for directory in (Path(labels_path).parent, Path(pairs_path).parent)
                   for p in directory.glob('*.md.key.json')})
    if not args.key and len(keys) != 1:
        parser.error('Supply --key when there is not exactly one renderer key beside labels/pairs')
    key = json.loads(Path(args.key or keys[0]).read_text(encoding='utf-8'))
    pairs = rows(pairs_path)
    base = objective.weights('v1')
    meta = validate_dataset(pairs_path, pairs, base)
    if meta.get('mode') in ('pool', 'ab'):
        parser.error('Pool batches require frozen train/validation/test training; this CLI is pilot train/holdout only')
    data = consistent(pairs, rows(labels_path), key)
    train, held = split(data, args.holdout)
    learned = fit([design(p, w, base) for p, w in train], base, args.regularization)
    examples = [design(p, w, base) for p, w in held]
    print(f'Train {len(train)}, holdout {len(held)}; accuracy v1={accuracy(examples, base):.3f}, learned={accuracy(examples, learned):.3f}')
    for k in COEFS:
        print(f'{k}: {base[k]:.6g} -> {learned[k]:.6g} ({(learned[k] / base[k] - 1):+.1%})')
    learned['note'] = f'Bradley-Terry learned from {len(train)} consistent preference pairs; seed 42; lambda={args.regularization}; value anchor=1. Profile overrides unchanged.'
    Path(out_weights).write_text(json.dumps(learned, indent=2, ensure_ascii=False) + '\n', encoding='utf-8')


if __name__ == '__main__':
    main()
