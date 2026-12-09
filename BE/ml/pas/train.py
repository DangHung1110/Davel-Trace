"""CPU PaS marginals: unique planned teacher requests, frozen request split."""
import argparse
from collections import Counter
import hashlib
import json
from pathlib import Path
import numpy as np

from BE.common import load_pois,load_matrix_cells
from BE.ml.filter.train import split_ids,VALID_STATUSES
from BE.ml.pas import features as F


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def records(folder):
    seen={}
    for path in sorted(Path(folder).rglob('teacher_*.jsonl')):
        with path.open(encoding='utf-8') as stream:
            for line in stream:
                row=json.loads(line);rid=row.get('id')
                digest=hashlib.sha256(json.dumps(row,sort_keys=True).encode()).hexdigest()
                if rid in seen:
                    if seen[rid]!=digest:raise ValueError('Conflicting duplicate teacher id: '+str(rid))
                    continue
                seen[rid]=digest
                yield row


def metrics(groups,scores):
    from sklearn.metrics import roc_auc_score
    y=np.concatenate([g['labels'] for g in groups])
    result={'auc':float(roc_auc_score(y,scores)),'requests':len(groups),'candidate_rows':len(y),'positive_rows':int(y.sum()),'bottom_m':{}}
    for m in (12,16,20):
        positives=misses=0;hist=Counter()
        for g in groups:
            pred=scores[g['offset']:g['offset']+len(g['ids'])]
            eligible=[i for i,pid in enumerate(g['ids']) if pid not in g['must']]
            bottom=sorted(eligible,key=lambda i:(pred[i],i))[:m]
            fn=int(g['labels'][bottom].sum());hist[fn]+=1
            misses+=fn;positives+=int(g['labels'].sum())
        result['bottom_m'][str(m)]={'bottom_visited_recall':misses/positives if positives else None,
            'retained_visited_recall':1-misses/positives if positives else None,
            'false_negatives':misses,'fn_per_request_histogram':dict(sorted(hist.items())),
            'teacher_within_delta1_fraction':sum(v for k,v in hist.items() if k<=1)/len(groups)}
    return result


def train(args):
    import lightgbm as lgb
    test=set(json.loads(Path(args.test_ids).read_text(encoding='utf-8')))
    assert len(test)==1320 and test==split_ids(args.data,seed=20261201,gen='v4'),'Request split mismatch'
    pois=load_pois(args.snapshot);by={p['poi_id']:p for p in pois};cells=load_matrix_cells(args.snapshot);vocab=F.base.build_vocab(pois)
    chunks=[];groups=[];offset=0;unique=eligible=0
    target_total=target_covered=0
    for row in records(args.data):
        unique+=1
        if row.get('gen')!='v4' or row.get('solver_status') not in VALID_STATUSES or 'error' in row or not row.get('solution') or not row.get('pool') or not row.get('ranked'):continue
        eligible+=1
        trip=F.normalized_trip(row['trip'],by)
        selected=list(dict.fromkeys(row['pool']))[:40]
        ids,x=F.rows(trip,row.get('profile') or {},row['ranked'],selected,by,cells,vocab)
        if not ids:raise ValueError('No known stored candidates: '+row['id'])
        truth={s[0] for s in row['solution']}
        target_total+=len(truth);target_covered+=len(truth & set(ids))
        labels=np.asarray([int(pid in truth) for pid in ids],dtype=np.int8)
        chunks.append(np.asarray(x,dtype=np.float32))
        groups.append({'id':row['id'],'ids':ids,'must':set(trip['must_visit']),'labels':labels,'offset':offset})
        offset+=len(ids)
    assert unique==10000
    all_ids={g['id'] for g in groups};assert test<=all_ids
    train_ids=all_ids-test
    val_ids={rid for rid in train_ids if int(hashlib.sha256(('pas-val-20261201:'+rid).encode()).hexdigest(),16)%5==0}
    assert train_ids.isdisjoint(test) and val_ids.isdisjoint(test)
    x=np.concatenate(chunks);y=np.concatenate([g['labels'] for g in groups])
    def subset(wanted):
        selected=[];indices=[];off=0
        for g in groups:
            if g['id'] in wanted:
                indices.extend(range(g['offset'],g['offset']+len(g['ids'])))
                selected.append({**g,'offset':off});off+=len(g['ids'])
        return selected,np.asarray(indices,dtype=np.int64)
    _,fit=subset(train_ids-val_ids);vg,vi=subset(val_ids);tg,ti=subset(test);_,all_train=subset(train_ids)
    parameters=dict(objective='binary',n_estimators=250,learning_rate=.05,num_leaves=31,
                    random_state=20261201,verbosity=-1,n_jobs=1,deterministic=True,force_col_wise=True)
    categorical=[F.FEATURES.index(name) for name in F.CATEGORICAL]
    model=lgb.LGBMClassifier(**parameters)
    model.fit(x[fit],y[fit],feature_name=F.FEATURES,categorical_feature=categorical)
    validation=metrics(vg,model.predict_proba(x[vi])[:,1])
    selected_m=max((12,16,20),key=lambda m:(validation['bottom_m'][str(m)]['retained_visited_recall'],m))
    model=lgb.LGBMClassifier(**parameters)
    model.fit(x[all_train],y[all_train],feature_name=F.FEATURES,categorical_feature=categorical)
    evaluation=metrics(tg,model.predict_proba(x[ti])[:,1])
    out=Path(args.out);out.mkdir(parents=True,exist_ok=True)
    assert not (out/'meta.json').exists(),'Never overwrite an existing trained model'
    model.booster_.save_model(str(out/'model.txt'))
    for name,ids in (('train_ids',train_ids),('validation_ids',val_ids),('test_ids',test)):
        (out/f'{name}.json').write_text(json.dumps(sorted(ids),indent=2),encoding='utf-8')
    meta={'schema':1,'features':F.FEATURES,'vocab':vocab,'selected_m':selected_m,'delta':1,
        'selection':'highest validation recall retained OUTSIDE S0; ties prefer larger m; test never selects m',
        'unique_teacher_requests':unique,'eligible_planned_requests':eligible,'train_requests':len(train_ids),
        'validation_requests':len(val_ids),'test_requests':len(test),'seed':20261201,'train_test_overlap':0,
        'labels':'POI membership in whole teacher plan, within stored input pool[:40]; unknown/unplanned records excluded',
        'features_input_only':True,'teacher_stops_pool_coverage':target_covered/target_total,
        'model_sha256':sha(out/'model.txt'),'feature_code_sha256':sha(F.__file__),
        'train_code_sha256':sha(__file__),'split_sha256':{n:sha(out/f'{n}.json') for n in ('train_ids','validation_ids','test_ids')},
        'teacher_file_sha256':{str(p):sha(p) for p in sorted(Path(args.data).rglob('teacher_*.jsonl'))},
        'validation':validation,'test':evaluation,'parameters':parameters}
    (out/'meta.json').write_text(json.dumps(meta,indent=2),encoding='utf-8')
    print(json.dumps({'model':str(out),'m':selected_m,'auc':evaluation['auc'],'train':len(train_ids),'test':len(test)}),flush=True)
    return meta


if __name__=='__main__':
    parser=argparse.ArgumentParser();parser.add_argument('--data',required=True);parser.add_argument('--test-ids',required=True)
    parser.add_argument('--snapshot',default='BE/data/snapshots/danang-v2');parser.add_argument('--out',required=True)
    train(parser.parse_args())
