import json
from subprocess import CompletedProcess

from BE.ml.objective import judge_pairs


def test_judge_cli_defaults_to_sonnet_and_records_provenance(tmp_path, monkeypatch):
    sheet = tmp_path / 'chunk01.md'
    output = tmp_path / 'labels' / 'chunk01.labels.jsonl'
    output.parent.mkdir()
    for attempt in (1, 2):
        sheet.with_suffix(f'.pass{attempt}.md').write_text(f'## P1-{attempt}\n', encoding='utf-8')
    calls = []
    monkeypatch.setattr('sys.argv', ['judge_pairs.py', str(sheet), str(output)])
    monkeypatch.setattr(judge_pairs.shutil, 'which', lambda _: 'claude')
    monkeypatch.setattr(judge_pairs, 'subscription_login', lambda _: {'auth_method': 'claude.ai'})

    def run(command, **kwargs):
        calls.append(command)
        attempt = int(next(arg for arg in kwargs['input'].splitlines() if arg.startswith('## P1-'))[-1])
        result = [{'pair': 1, 'pass': attempt, 'winner': 'left', 'reason': 'evidence'}]
        return CompletedProcess(command, 0, json.dumps({'result': json.dumps(result),
                               'session_id': f's{attempt}', 'modelUsage': {}}), '')

    monkeypatch.setattr(judge_pairs.subprocess, 'run', run)
    judge_pairs.main()

    assert all(command[command.index('--model') + 1] == 'sonnet' for command in calls)
    provenance = json.loads((output.parent / 'chunk01.labels.jsonl.provenance.json').read_text())
    assert provenance['model_requested'] == 'sonnet'
