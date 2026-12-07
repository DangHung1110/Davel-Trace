"""Capture the actual solver seam and probe saved plans without changing weights."""
import argparse
from dataclasses import asdict, replace
import json
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from reports.objective_v1.scripts import eval_objective_decision as evaluate


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--id', required=True)
    parser.add_argument('--profile', default='balanced')
    parser.add_argument('--out', type=Path, required=True)
    parser.add_argument('--probe-wishes', action='store_true')
    parser.add_argument('--inspect-hint', action='store_true')
    args = parser.parse_args()
    evaluate.init_worker('e4')
    from BE.app.services import profiles, objective, optimizer, plan_pipeline
    captured = {}

    class Captured(Exception):
        pass

    def capture(pois, travel, trip, **kwargs):
        captured.update(pois=pois, travel=travel, trip=trip, kwargs=kwargs)
        raise Captured

    profiles.optimize = capture
    evaluate.STATE['evaluate']._G['profile_name'] = args.profile
    record = next(r for r in evaluate.inputs() if r['id'] == args.id)
    try:
        evaluate.solve(record)
    except Captured:
        pass
    assert captured, 'Did not reach the actual optimizer seam'
    pois, travel, trip, kw = (captured[k] for k in ('pois', 'travel', 'trip', 'kwargs'))
    spec = kw['objective']
    stubs = {p.poi_id: p for p in pois}
    result = {'id': args.id, 'profile': args.profile,
              'source': plan_pipeline.source_fingerprint(ROOT),
              'stubs': [asdict(p) for p in pois], 'required_any': kw.get('required_any'),
              'cross_score_in_e4_currency': {}, 'wish_probes': []}
    baseline = ROOT.parent / 'davel_distill_data/eval/objective_decision_shared_20261202'
    for arm in ('v1', 'e4'):
        if args.profile != 'balanced':
            continue  # The frozen 289-request comparison contains balanced plans only.
        row = evaluate.load_jsonl(baseline / f'{arm}.jsonl')[args.id]
        missing = [p for p, _s, _e in row['solution'] if p not in stubs]
        if missing:
            result['cross_score_in_e4_currency'][arm] = {'unavailable_pois': missing}
            continue
        acts = [{'poi_id': p, 'start': s, 'end': e} for p, s, e in row['solution']]
        f = objective.features(objective.shown_acts(acts), stubs, travel, spec,
            trip.start_min, trip.end_min, origin_id=trip.origin_id,
            edge_scores=kw.get('edge_scores'), bands=kw.get('state_bands'),
            state_scores=kw.get('state_score'), state_costs=kw.get('state_cost'),
            rest_minutes=kw.get('rest_after_lunch'))
        result['cross_score_in_e4_currency'][arm] = {
            'j': objective.objective_value(f, spec), 'features': f,
            'contributions': {key: objective.objective_value(
                {name: val if name == key else 0 for name in f}, spec)
                for key, val in f.items()}}
    if args.probe_wishes:
        groups = kw.get('required_any') or []
        for index, group in enumerate(groups):
            out = optimizer.optimize(pois, travel, trip, **{**kw, 'required_any': [group]})
            result['wish_probes'].append({'group': index, 'status': out['status'],
                'reason': out.get('reason'), 'itinerary': out.get('itinerary')})
    if args.inspect_hint:
        from ortools.sat.python import cp_model
        from BE.app.services.validator import validate
        from BE.common import hhmm
        greedy = optimizer._greedy_hint
        seed = []

        def capture_hint(*args, **kwargs):
            out = greedy(*args, **kwargs)
            seed[:] = out
            return out

        def inspect(model, _cp_model):
            acts = [{'poi_id': pois[i-1].poi_id, 'start': hhmm(start),
                     'end': hhmm(start+pois[i-1].visit_min)} for i, start in seed]
            prepared = evaluate.STATE['prepared']
            result['hint'] = {'activities': acts, 'validation': validate(
                {'activities': acts}, prepared['trip'],
                {pid: profiles._gate_view(p) for pid, p in prepared['allowed_by_id'].items()},
                prepared['cells'])}
            proto = model.Proto()
            bindings = list(zip(proto.solution_hint.vars, proto.solution_hint.values))
            model.ClearHints()
            assumptions = {}
            for index, value in bindings:
                name = proto.variables[index].name
                flag = model.NewBoolVar('audit_' + str(index))
                model.Add(model.GetIntVarFromProtoIndex(index) == value).OnlyEnforceIf(flag)
                model.AddAssumption(flag)
                assumptions[flag.Index()] = {'variable': name, 'value': value}
            solver = cp_model.CpSolver()
            solver.parameters.num_search_workers = 1
            solver.parameters.max_time_in_seconds = 20
            solver.parameters.max_deterministic_time = 2
            status = solver.Solve(model)
            result['hint']['fixed_model_status'] = solver.StatusName(status)
            if status == cp_model.INFEASIBLE:
                result['hint']['sufficient_core'] = [assumptions[i] for i in
                    solver.SufficientAssumptionsForInfeasibility()]
            raise Captured

        optimizer._greedy_hint = capture_hint
        optimizer._complete_hint = inspect
        try:
            optimizer.optimize(pois, travel, trip, **{**kw, 'solution_pool': 1})
        except Captured:
            pass
        original_hint = result.get('hint')
        if original_hint and original_hint.get('fixed_model_status') == 'INFEASIBLE':
            fixed_seed = list(seed)
            optimizer._greedy_hint = lambda *a, **k: fixed_seed
            checks = {}
            for coefficient in ('w_wait', 'w_start', 'w_end_hinge', 'meal_missing_penalty',
                                'repeat_cap_penalty', 'time_window_penalty', 'ride_cap_penalty'):
                w = {**spec.w, coefficient: 0}
                if coefficient == 'w_end_hinge':
                    w['end_hinge_by_pace'] = {}
                trial = replace(spec, w=w)
                try:
                    optimizer.optimize(pois, travel, trip,
                        **{**kw, 'solution_pool': 1, 'objective': trial})
                except Captured:
                    pass
                checks[coefficient] = result['hint']['fixed_model_status']
            result['hint'] = original_hint
            result['soft_feasibility_diagnostic_only'] = checks
    with args.out.open('x', encoding='utf-8') as stream:
        json.dump(result, stream, ensure_ascii=False, indent=2)
    print('WROTE', args.out, flush=True)


if __name__ == '__main__':
    main()
