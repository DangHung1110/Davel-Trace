"""CPU-only pointer training/parity and frozen-teacher audit; never calls a solver."""
from __future__ import annotations

import argparse
import ast
import json
import os
from pathlib import Path
import sys
import types
import zipfile

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0,str(ROOT))


def main():
    ap=argparse.ArgumentParser()
    ap.add_argument('--data',required=True)
    ap.add_argument('--teacher-bundle',required=True)
    ap.add_argument('--out',required=True)
    ap.add_argument('--limit',type=int,default=200)
    args=ap.parse_args()
    out=Path(args.out).resolve()
    out.mkdir(exist_ok=False,parents=True)
    os.environ.update(OMP_NUM_THREADS='1',OPENBLAS_NUM_THREADS='1',MKL_NUM_THREADS='1')
    os.environ.pop('DAVEL_POINTER',None)
    os.environ.pop('DAVEL_LEARNED_FILTER',None)
    import torch
    torch.set_num_threads(1)
    from BE.common import load_pois,load_matrix_cells
    from BE.app.services import optimizer as O
    from BE.ml.pointer.train import request_groups,replay_day,training_records,train
    from BE.ml.pointer.features import FEATURE_SCHEMA, CANDIDATE_POLICY
    # No solve call may slip into a replay or into this smoke.
    def no_solver(*a,**k):
        raise AssertionError('CPU pointer smoke must not call optimize')
    O.optimize=no_solver
    frozen=types.ModuleType('frozen_teacher_optimizer')
    sys.modules[frozen.__name__]=frozen
    with zipfile.ZipFile(args.teacher_bundle) as archive:
        old_code=archive.read('BE/app/services/optimizer.py').decode('utf-8')
        exec(compile(old_code,'frozen_teacher_optimizer.py','exec'),frozen.__dict__)
        frozen.optimize=no_solver
        changes=[]
        for name in archive.namelist():
            if not (name.startswith('BE/') and name.endswith(('.py','.json','.txt'))): continue
            path=ROOT/name
            if path.is_file() and archive.read(name).replace(b'\r\n',b'\n')!=path.read_bytes().replace(b'\r\n',b'\n'):
                changes.append(name)
        assert set(changes)=={'BE/app/services/optimizer.py','BE/app/services/pointer_hint.py',
                             'BE/ml/pointer/train.py','BE/ml/pointer/features.py'},changes
        old_ast=ast.parse(old_code)
        new_ast=ast.parse((ROOT/'BE/app/services/optimizer.py').read_text(encoding='utf-8'))
        for tree in (old_ast,new_ast):
            tree.body=[node for node in tree.body if not isinstance(node,ast.FunctionDef) or node.name!='_greedy_hint']
        assert ast.dump(old_ast)==ast.dump(new_ast),'Optimizer changed outside advisory hint walk'
    nb=json.loads((ROOT/'BE/ml/notebooks/davel_pointer_v1.ipynb').read_text(encoding='utf-8'))
    validation={'Path':Path,'json':json,'sys':sys,'repo':ROOT,'data_dir':args.data}
    exec(''.join(nb['cells'][3]['source']),validation)
    train_rows,test_rows,ids=training_records(args.data,args.limit)
    pois=load_pois(str(ROOT/'BE/data/snapshots/danang-v2'))
    by_id={p['poi_id']:p for p in pois}
    cells=load_matrix_cells(str(ROOT/'BE/data/snapshots/danang-v2'))
    compared=0
    audit={}
    for row in train_rows:
        request_groups(row,by_id,cells,{},audit)
        for day in row['days']:
            if not day.get('solution'): continue
            stubs,travel,trip,must,options=replay_day(row,day,by_id,cells)
            assert O._greedy_hint(stubs,travel,trip,must,**options)==frozen._greedy_hint(stubs,travel,trip,must,**options),row['id']
            compared+=1
    assert audit['groups']/audit['teacher_actions_including_end'] >= .8, 'Replay coverage below 80%'
    (out/'teacher_compatibility_audit.json').write_text(json.dumps({
        'feature_schema':FEATURE_SCHEMA,'candidate_policy':CANDIDATE_POLICY,'teacher_requests_validated':len(validation['seen']),
        'train_records':len(train_rows),'test_records':len(test_rows),'test_ids':len(ids),
        'normalized_changed_files':changes,'optimizer_outside_hint_ast_identical':True,
        'pointer_off_hint_days_compared':compared,'pointer_off_hint_mismatches':0,
        'replay_audit':audit,'teacher_data_rewritten':False,'solver_calls':0},indent=2),encoding='utf-8')
    scope=dict(Path=Path,json=json,os=os,sys=sys,zipfile=zipfile,torch=torch,
        WORK=out,DATA_PATH=args.data,SNAPSHOT=ROOT/'BE/data/snapshots/danang-v2',
        BUNDLE_DIR=ROOT,SEED=20261201,DRY_RUN=True,RUN_E2E=False,
        RECORD_LIMIT=args.limit,EPOCHS=1,request_groups=request_groups,
        training_records=training_records,load_pois=load_pois,load_matrix_cells=load_matrix_cells)
    from BE.app.services.soft_rules import poi_category
    scope['poi_category']=poi_category
    a_out=out/'model_a'
    scope.update(a_out=a_out,metrics_a=train(args.data,str(scope['SNAPSHOT']),str(a_out),args.limit))
    print('A training complete',flush=True)
    # Execute the published B train/export/parity cells on CPU, without the GPU-only setup.
    for index in (7,9):
        code=''.join(nb['cells'][index]['source']).replace('/kaggle/working/pointer_schema2_out.zip',(out/'pointer_schema2_out.zip').as_posix())
        exec(compile(code,f'notebook-cell-{index}','exec'),scope)
    from BE.app.services import pointer_hint
    for name in ('deploy_a','deploy_b'):
        _,_,meta=pointer_hint._load(str(out/name))
        assert meta['feature_schema']==FEATURE_SCHEMA
    print(json.dumps({'feature_schema':FEATURE_SCHEMA,'train_records':len(train_rows),
          'pointer_off_hint_days_compared':compared,'parity':max(scope['parity']),
          'model_a':scope['metrics_a'],'model_b':scope['metrics']['model_b']},indent=2),flush=True)


if __name__=='__main__':
    main()
