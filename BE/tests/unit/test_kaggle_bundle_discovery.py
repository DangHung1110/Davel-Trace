"""Exercise the actual setup-cell finder without Kaggle or any solver."""
import ast
import os
from pathlib import Path
from unittest.mock import patch

import pytest

from reports.objective_v1.scripts.build_kaggle_bundle import notebook


def finder():
    setup = ''.join(notebook([])['cells'][2]['source'])
    node = next(n for n in ast.parse(setup).body if isinstance(n, ast.FunctionDef) and n.name == 'find_bundle')
    namespace = {'Path': Path, 'os': os}
    exec(compile(ast.Module(body=[node], type_ignores=[]), '<setup-cell>', 'exec'), namespace)
    return namespace['find_bundle']


def test_nested_archive(tmp_path):
    archive = tmp_path / 'datasets' / 'owner' / 'bundle' / 'davel_teacher_bundle.zip'
    archive.parent.mkdir(parents=True)
    archive.touch()
    assert finder()(tmp_path, archive.name) == ('zip', archive.resolve())


def test_auto_extracted_bundle(tmp_path):
    root = tmp_path / 'datasets' / 'owner' / 'bundle'
    for name in ('BE/ml/objective/gen_teacher_data_v4.py', 'BE/ml/patm/model.txt'):
        file = root / name
        file.parent.mkdir(parents=True, exist_ok=True)
        file.touch()
    assert finder()(tmp_path, 'davel_teacher_bundle.zip') == ('directory', root.resolve())


def test_follows_mount_links_and_deduplicates(tmp_path):
    archive = tmp_path / 'davel_teacher_bundle.zip'
    archive.touch()
    def mounted_walk(root, **kwargs):
        assert kwargs.get('followlinks') is True
        yield str(tmp_path), [], [archive.name]
        yield str(tmp_path), [], [archive.name]
    with patch.object(os, 'walk', side_effect=mounted_walk):
        assert finder()(tmp_path, archive.name) == ('zip', archive.resolve())


def test_missing_dataset_explains_add_input(tmp_path):
    with pytest.raises(FileNotFoundError, match='Add Input'):
        finder()(tmp_path, 'davel_teacher_bundle.zip')


def test_ambiguous_datasets_require_explicit_folder(tmp_path):
    for name in ('old', 'new'):
        folder = tmp_path / name
        folder.mkdir()
        (folder / 'davel_teacher_bundle.zip').touch()
    with pytest.raises(FileNotFoundError, match='Found 2 code bundles'):
        finder()(tmp_path, 'davel_teacher_bundle.zip')
