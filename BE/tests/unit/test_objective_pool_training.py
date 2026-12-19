import json
from pathlib import Path
import sys

import pytest

from BE.app.services import objective
from BE.ml.objective import train_bt
from BE.ml.objective.gen_pairs import COEFS
from BE.ml.objective.render_pairs import pair_hash


def _pair(request_id, split, ride):
    a = dict.fromkeys(objective.FEATURES, 0.)
    b = dict.fromkeys(objective.FEATURES, 0.)
    a['ride'] = ride
    return {'id': request_id, 'split': split, 'trip': {}, 'fA': a, 'fB': b}


def _chunk(folder, name, start, pairs):
    key, labels = {}, []
    for local, pair in enumerate(pairs, 1):
        for attempt, side in ((1, 'base'), (2, 'perturbed')):
            key[f'P{local}-{attempt}'] = {
                'id': pair['id'], 'pair_sha256': pair_hash(pair), 'left': side}
            labels.append({'pair': local, 'pass': attempt,
                           'winner': 'left' if side == 'base' else 'right'})
    (folder / 'keys').mkdir(exist_ok=True)
    (folder / 'labels').mkdir(exist_ok=True)
    (folder / 'keys' / f'{name}.md.key.json').write_text(json.dumps(key), encoding='utf-8')
    (folder / 'labels' / f'{name}.labels.jsonl').write_text(
        ''.join(json.dumps(row) + '\n' for row in labels), encoding='utf-8')
    (folder / 'labels' / f'{name}.labels.jsonl.provenance.json').write_text(
        json.dumps({'model_requested': 'opus',
                    'sessions': [{'model_usage': {'claude-sonnet-5-5': {}}}]}), encoding='utf-8')
    return {'name': name, 'global_pair_start': start, 'pairs': len(pairs)}


def test_pool_chunk_offsets_and_pair_hashes(tmp_path):
    pairs = [_pair('r1', 'train', 1.), _pair('r2', 'test', 2.)]
    chunks = [_chunk(tmp_path, 'chunk01', 1, pairs[:1]),
              _chunk(tmp_path, 'chunk02', 2, pairs[1:])]
    (tmp_path / 'chunks.json').write_text(json.dumps(chunks), encoding='utf-8')

    kept, votes = train_bt.load_pool_labels(tmp_path, pairs)
    assert [(pair['id'], winner) for pair, winner in kept] == [('r1', 'base'), ('r2', 'base')]
    assert set(votes) == {0, 1}  # chunk02's local P1 maps to global pair 2.
    assert votes[1][1]['vote'] == votes[1][2]['vote'] == 'base'
    report = train_bt.consistency_report(pairs, votes, kept)
    assert report['overall']['kept'] == 2
    assert report['by_split']['train']['kept'] == 1
    assert report['by_split']['test']['kept'] == 1

    (tmp_path / 'labels' / 'chunk02.labels.jsonl').unlink()
    with pytest.raises(ValueError, match='Missing chunk labels'):
        train_bt.load_pool_labels(tmp_path, pairs)
    partial, _ = train_bt.load_pool_labels(tmp_path, pairs, allow_partial=True)
    assert [pair['id'] for pair, _ in partial] == ['r1']


def test_pool_loader_accepts_rechunked_chunk03_chunk04_offsets(tmp_path):
    pairs = [_pair(f'r{i:02}', 'train', float(i)) for i in range(63)]
    layouts = [('chunk01', 1, 50), ('chunk03', 51, 7), ('chunk04', 58, 6)]
    chunks = []
    (tmp_path / 'keys').mkdir()
    for name, start, count in layouts:
        key = {}
        for local, pair in enumerate(pairs[start - 1:start - 1 + count], 1):
            for attempt, side in ((1, 'base'), (2, 'perturbed')):
                key[f'P{local}-{attempt}'] = {
                    'id': pair['id'], 'pair_sha256': pair_hash(pair), 'left': side}
        (tmp_path / 'keys' / f'{name}.md.key.json').write_text(json.dumps(key), encoding='utf-8')
        chunks.append({'name': name, 'global_pair_start': start, 'pairs': count})
    (tmp_path / 'chunks.json').write_text(json.dumps(chunks), encoding='utf-8')
    kept, votes = train_bt.load_pool_labels(tmp_path, pairs, allow_partial=True)
    assert kept == []
    assert votes == {}


def test_pool_freezing_uses_train_signal_and_explicit_freeze():
    base = objective.weights('v1')
    pairs = [_pair(f'r{i}', 'train', float(i)) for i in range(20)]
    shares = train_bt.coefficient_signal(pairs, base)
    assert shares['w_state'] == 0
    frozen = train_bt.freeze_coefficients(shares, ('tau',))
    assert 'w_state' in frozen and 'tau' in frozen
    assert all(name in COEFS for name in frozen)


def test_pool_fit_uses_train_only_and_validation_for_lambda(monkeypatch):
    base = objective.weights('v1')
    pairs = [_pair('train-id', 'train', 1.), _pair('validation-id', 'validation', 2.),
             _pair('test-id', 'test', 900.)]
    winners = ['base', 'base', 'perturbed']
    expected_train = [train_bt.design(pairs[0], 'base', base)]
    seen = []

    def fake_fit(examples, weights, regularization, frozen=()):
        seen.append((examples, regularization))
        return dict(weights)

    monkeypatch.setattr(train_bt, 'fit', fake_fit)
    learned, selected, scores = train_bt.fit_pool(pairs, winners, base, frozen=('tau',))
    assert len(seen) == len(train_bt.POOL_LAMBDAS) + 1
    assert all(examples == expected_train for examples, _ in seen)
    assert set(scores) == {str(value) for value in train_bt.POOL_LAMBDAS}
    assert selected == train_bt.POOL_LAMBDAS[0]  # Equal validation loss: stable first choice.
    assert learned == base


def test_zero_baseline_wait_coefficient_uses_additive_nonnegative_fit():
    base={'w_wait':0.0}
    learned=train_bt.fit_augmented([(-2.0,[10.0])]*8,base,('w_wait',),regularization=.1)
    assert learned['weights']['w_wait']>0


def test_request_bootstrap_accuracy_interval_is_deterministic():
    base = objective.weights('v1')
    pairs = [_pair('r1', 'test', 1.), _pair('r1', 'test', 2.),
             _pair('r2', 'test', 3.), _pair('r3', 'test', 4.)]
    winners = ['base', 'perturbed', 'base', 'perturbed']
    first = train_bt.bootstrap_accuracy_difference(pairs, winners, base, base, draws=200, seed=42)
    second = train_bt.bootstrap_accuracy_difference(pairs, winners, base, base, draws=200, seed=42)
    assert first == second
    assert first['request_ids'] == 3
    assert first['low'] == first['high'] == 0


def test_pool_test_metrics_compare_predictions_with_actual_winner(monkeypatch):
    base = objective.weights('v1')
    pairs = [_pair('train-1', 'train', 5.), _pair('train-2', 'train', 8.),
             _pair('validation-1', 'validation', 10.),
             _pair('test-1', 'test', 12.), _pair('test-2', 'test', 15.)]
    kept = [(pair, 'perturbed') for pair in pairs]
    monkeypatch.setattr(train_bt, 'fit_pool', lambda *args, **kwargs: (dict(base), 1., {'1.0': 0.}))

    _, report = train_bt.train_pool(kept, base)
    assert report['test']['v1']['accuracy'] == 1
    assert report['test']['learned']['accuracy'] == 1
    assert report['test']['accuracy_difference_learned_minus_v1'] == 0


def test_multi_batch_loader_concatenates_and_rejects_repeated_requests(tmp_path, monkeypatch):
    batch_dirs=[]
    all_pairs=[]
    for number, request_id in enumerate(('r1','r2'),1):
        folder=tmp_path/f'batch{number}'
        folder.mkdir()
        pair=_pair(request_id,'train' if number==1 else 'test',float(number))
        (folder/'pairs.jsonl').write_text(json.dumps(pair)+'\n',encoding='utf-8')
        chunk=train_bt_test_chunk(folder,pair)
        (folder/'chunks.json').write_text(json.dumps([chunk]),encoding='utf-8')
        batch_dirs.append(folder)
        all_pairs.append(pair)
    ids={str(folder): [pair['id']] for folder,pair in zip(batch_dirs,all_pairs)}
    monkeypatch.setattr(train_bt,'validate_dataset',
                        lambda path, pairs, base: {'mode':'ab' if Path(path).parent.name == 'batch2' else 'pool',
                            'request_ids':ids[str(Path(path).parent)],
                            'dataset_sha256':'synthetic'})

    pairs, kept, votes, manifests, label_models=train_bt.load_pool_batches(
        batch_dirs,['labels','labels'],False,objective.weights('v1'))
    assert [p['id'] for p in pairs]==['r1','r2']
    assert len(kept)==2 and set(votes)=={0,1}
    assert len(manifests)==2
    assert [row['models'] for row in label_models]==[['claude-sonnet-5-5']]*2

    ids[str(batch_dirs[1])]=['r1']
    with pytest.raises(ValueError,match='repeat across pool batches'):
        train_bt.load_pool_batches(batch_dirs,['labels','labels'],False,objective.weights('v1'))


def train_bt_test_chunk(folder,pair,model='sonnet'):
    from BE.ml.objective.render_pairs import pair_hash
    key={}
    labels=[]
    for attempt, side in ((1,'base'),(2,'perturbed')):
        key[f'P1-{attempt}']={'id':pair['id'],'pair_sha256':pair_hash(pair),'left':side}
        labels.append({'pair':1,'pass':attempt,'winner':'left' if side=='base' else 'right'})
    (folder/'keys').mkdir()
    (folder/'labels').mkdir()
    (folder/'keys'/'chunk01.md.key.json').write_text(json.dumps(key),encoding='utf-8')
    (folder/'labels'/'chunk01.labels.jsonl').write_text(
        ''.join(json.dumps(label)+'\n' for label in labels),encoding='utf-8')
    (folder/'labels'/'chunk01.labels.jsonl.provenance.json').write_text(
        json.dumps({'sessions':[{'model_usage':{f'claude-{model}-5-5':{}}}]}),encoding='utf-8')
    return {'name':'chunk01','global_pair_start':1,'pairs':1}


def test_pool_batches_refuse_mixed_label_models_before_loading_votes(tmp_path, monkeypatch):
    folders=[]
    for i,model in enumerate(('sonnet','opus'),1):
        folder=tmp_path/f'batch{i}'
        folder.mkdir()
        pair=_pair(f'r{i}','train',float(i))
        (folder/'pairs.jsonl').write_text(json.dumps(pair)+'\n',encoding='utf-8')
        chunk=train_bt_test_chunk(folder,pair,model)
        (folder/'chunks.json').write_text(json.dumps([chunk]),encoding='utf-8')
        folders.append(folder)
    monkeypatch.setattr(train_bt,'validate_dataset',lambda _path,pairs,_base:{
        'mode':'pool','request_ids':[p['id'] for p in pairs],'dataset_sha256':'synthetic'})
    with pytest.raises(ValueError,match='mix judge models'):
        train_bt.load_pool_batches(folders,['labels','labels'],False,objective.weights('v1'))
    loaded=train_bt.load_pool_batches(folders,['labels','labels'],False,objective.weights('v1'),
                                      allow_mixed_judges=True)
    assert [row['models'] for row in loaded[4]]==[['claude-sonnet-5-5'],['claude-opus-5-5']]


def test_diagnostic_coefficients_are_excluded_from_weights_file(tmp_path):
    base=objective.weights('v1')
    model=train_bt.fit_augmented([(0.0,[3.0])],base,(),free_coefs=('fee',),
                                 scales={'fee':3.0})
    out=train_bt._ablation_weight_file(tmp_path/'weights.json',base,model,(),())
    saved=json.loads((tmp_path/'weights.json').read_text(encoding='utf-8'))
    assert model['free']['fee']!=0
    assert 'fee' not in out and 'fee' not in saved


def test_start_and_end_slack_diagnostic_uses_shown_schedule_edges():
    pair = {
        'trip': {'start_time': '08:00', 'end_time': '20:00'},
        'A': {'totals': {'fee_per_person': 0, 'meals': 1, 'stops': 2},
              'stops': [{'start': '09:15', 'end': '10:00'},
                        {'start': '18:30', 'end': '19:00'}]},
        'B': {'totals': {'fee_per_person': 0, 'meals': 1, 'stops': 2},
              'stops': [{'start': '08:30', 'end': '09:00'},
                        {'start': '19:30', 'end': '19:45'}]},
    }
    a = train_bt.diagnostic_values(pair, 'A')
    b = train_bt.diagnostic_values(pair, 'B')
    assert a['start_slack'] == 75 and a['end_slack'] == 60
    assert b['start_slack'] == 30 and b['end_slack'] == 15
    assert train_bt.diagnostic_design(pair, 'base') == [0, 45, 45, 0, 0]


def test_label_model_uses_requested_alias_only_when_usage_missing(tmp_path):
    folder=tmp_path/'batch'
    label_dir=folder/'labels'
    label_dir.mkdir(parents=True)
    label=(label_dir/'chunk01.labels.jsonl')
    label.write_text('',encoding='utf-8')
    sidecar=Path(str(label)+'.provenance.json')
    sidecar.write_text(json.dumps({'model_requested':'sonnet'}),encoding='utf-8')
    models,_=train_bt.label_model_provenance(folder,'labels',[{'name':'chunk01'}])
    assert models==['sonnet']


def test_pool_batches_cli_forwards_multiple_batch_directories(monkeypatch):
    seen={}
    monkeypatch.setattr(sys,'argv',['train_bt.py','--pool-batches','batch1','batch2',
                                   '--out','weights.json','--labels-dirs','labels','labels_opus',
                                   '--allow-mixed-judges','--extra-coefs','w_wait,w_start'])
    monkeypatch.setattr(train_bt,'pool_batches_main',
                        lambda batches, out, partial, frozen, dirs, mixed, extra, ablation, recompute:
                        seen.update(batches=batches,out=out,partial=partial,frozen=frozen,dirs=dirs,
                                    mixed=mixed,extra=extra,ablation=ablation,recompute=recompute))
    train_bt.main()
    assert seen=={'batches':['batch1','batch2'],'out':'weights.json','partial':False,
                  'frozen':[],'dirs':['labels','labels_opus'],'mixed':True,
                  'extra':['w_wait','w_start'],'ablation':None,'recompute':None}
