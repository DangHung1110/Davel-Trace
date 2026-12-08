"""Compare greedy and hard-feasible pointer replay on the same 200 records; no solve."""
import argparse
from collections import Counter
import json
from pathlib import Path
import sys

ROOT=Path(__file__).resolve().parents[3]
sys.path.insert(0,str(ROOT))


def main():
    ap=argparse.ArgumentParser()
    ap.add_argument('--data',required=True)
    ap.add_argument('--out',required=True)
    args=ap.parse_args()
    from BE.ml.pointer.train import training_records,request_groups
    from BE.common import load_pois,load_matrix_cells
    from BE.app.services import optimizer
    def no_solver(*a,**kw):
        raise AssertionError('diagnosis must not solve')
    optimizer.optimize=no_solver
    rows,_,_=training_records(args.data,200)
    pois=load_pois(str(ROOT/'BE/data/snapshots/danang-v2'))
    by_id={p['poi_id']:p for p in pois}
    cells=load_matrix_cells(str(ROOT/'BE/data/snapshots/danang-v2'))
    results={}
    for name,mask in [('before',False),('after',True)]:
        audit={}
        for row in rows:
            request_groups(row,by_id,cells,{},audit,pointer_mask=mask)
        cuts=audit.get('cuts',[])
        results[name]={'ids':[r['id'] for r in rows], 'audit':audit,
            'coverage':audit['groups']/audit['teacher_actions_including_end'],
            'secondary_cut_diagnostics':{
                'clock_ahead_of_teacher':sum(c['clock_ahead_of_teacher'] for c in cuts),
                'teacher_shorter_than_stub':sum(c['teacher_shorter_than_stub'] for c in cuts),
                'teacher_start_outside_base_windows':sum(not c['teacher_start_fits_base_windows'] for c in cuts)},
            'solver_call_field_sets':sorted({tuple(sorted(c)) for r in rows for c in r.get('solver_calls',[])}),
            'day_solve_field_sets':sorted({tuple(sorted(d)) for r in rows for d in r.get('day_solves',[])}),
            'rung_recovered':False,'solver_calls':0}
        print(name,json.dumps({k:v for k,v in audit.items() if k!='cuts'}),flush=True)
    before,after=results['before'],results['after']
    assert before['audit']['groups']==266 and before['audit']['teacher_actions_including_end']==1407
    assert before['audit']['masked_target_prefixes']==179
    assert after['coverage']>=.8,after['coverage']
    out=Path(args.out);out.mkdir(exist_ok=True,parents=True)
    for name,result in results.items():
        (out/f'{name}.json').write_text(json.dumps(result,ensure_ascii=False,indent=2),encoding='utf-8')
    print('PASS: fixed 200-record comparison, coverage >= 80%',flush=True)


if __name__=='__main__':
    main()
