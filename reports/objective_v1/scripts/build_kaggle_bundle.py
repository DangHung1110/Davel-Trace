#!/usr/bin/env python3
"""Build a private Kaggle dataset bundle outside the repository."""
from __future__ import annotations

import argparse
import json
from pathlib import Path
import subprocess
import sys
import zipfile

ROOT = Path(__file__).resolve().parents[3]
DATA = ROOT.parent / "davel_distill_data"
OUT = DATA / "kaggle"
SMOKE = DATA / "data" / "smoke_v4_20261201" / "verified_final"
VERSIONS = {"ortools": "9.15.6755", "lightgbm": "4.7.0", "pydantic": "2.14.3"}


def repo_revision() -> str:
    result = subprocess.run(["git", "-c", f"safe.directory={ROOT.as_posix()}",
                             "describe", "--always", "--dirty"], cwd=ROOT,
                            capture_output=True, text=True, timeout=10)
    return result.stdout.strip() or "unknown"


def notebook(smoke: list[dict]) -> dict:
    baseline = {r["id"]: {k: r.get(k) for k in ("solver_status", "objective_j")} for r in smoke}
    def code(source):
        return {"cell_type": "code", "execution_count": None, "metadata": {}, "outputs": [], "source": source.splitlines(True)}
    setup = """from pathlib import Path
import json, os, subprocess, sys, zipfile, shutil
DATASET_FOLDER = '/kaggle/input'  # may point directly to your nested dataset folder
BUNDLE_NAME = 'davel_teacher_bundle.zip'
DRY_RUN = True
N_REQUESTS = 10000
START = 300000
SEED = 20261123
SHARD_I, SHARD_N = 0, 3
WORKERS = 2
WORK = Path('/kaggle/working/davel_shared_pipeline')
OUT_DIR = Path('/kaggle/working/teacher_shared_pipeline')
def find_bundle(folder, bundle_name):
    root = Path(folder)
    archives, extracted = {}, {}
    visited = set()
    for base, dirs, files in os.walk(root, followlinks=True):
        actual = Path(base).resolve()
        if actual in visited:
            dirs[:] = []
            continue
        visited.add(actual)
        if bundle_name in files:
            path = (Path(base) / bundle_name).resolve()
            archives[str(path)] = path
        if 'gen_teacher_data_v4.py' in files:
            path = Path(base) / 'gen_teacher_data_v4.py'
            if path.as_posix().endswith('/BE/ml/objective/gen_teacher_data_v4.py'):
                code_root = path.parents[3].resolve()
                if (code_root / 'BE/ml/patm/model.txt').is_file():
                    extracted[str(code_root)] = code_root
    # Kaggle may expose both the archive and its extracted files in the same dataset.
    candidates = list(extracted.values()) or list(archives.values())
    kind = 'directory' if extracted else 'zip'
    if len(candidates) != 1:
        mounted = sorted(p.name for p in root.iterdir())[:20] if root.is_dir() else []
        raise FileNotFoundError(f'Found {len(candidates)} code bundles under {root}. '
            f'Mounted entries: {mounted}. Add Input -> davel-teacher-shared-bundle; '
            'importing the ipynb alone does not attach its dataset. If multiple bundles '
            'are attached, set DATASET_FOLDER to the new dataset folder. '
            f'Candidates: {[str(p) for p in candidates]}')
    return kind, candidates[0]

kind, bundle_path = find_bundle(DATASET_FOLDER, BUNDLE_NAME)
WORK.mkdir(parents=True, exist_ok=True)
if kind == 'directory':
    shutil.copytree(bundle_path, WORK, dirs_exist_ok=True)
else:
    with zipfile.ZipFile(bundle_path) as zf: zf.extractall(WORK)
assert (WORK / 'BE/ml/patm/model.txt').is_file(), 'Wrong/old bundle: PATM model is missing'
print({'bundle_kind': kind, 'bundle_path': str(bundle_path)})
os.chdir(WORK)
print({'CPU': os.cpu_count(), 'GPU': os.environ.get('CUDA_VISIBLE_DEVICES'), 'workers': WORKERS, 'dry_run': DRY_RUN})
"""
    setup += 'LOCAL_SMOKE = json.loads(' + repr(json.dumps(baseline, ensure_ascii=False)) + ')\n'
    setup += 'REPO_REV = ' + repr(repo_revision()) + '\n'
    smoke_code = """smoke_dir = Path('/kaggle/working/shared_pipeline_smoke')
for rid in LOCAL_SMOKE:
    idx = int(rid.rsplit('-', 1)[1])
    subprocess.run([sys.executable, 'BE/ml/objective/gen_teacher_data_v4.py', '--repo', str(WORK), '--repo-rev', REPO_REV, '--out', str(smoke_dir), '--start', str(idx), '--count', '1', '--workers', str(WORKERS), '--seed', str(SEED), '--profile', 'mixed', '--tag', 'smoke'], check=True)
rows = [json.loads(line) for path in smoke_dir.glob('teacher_*.jsonl') for line in path.read_text().splitlines() if line.strip()]
assert len({r['id'] for r in rows}) == len(LOCAL_SMOKE)
assert all('error' not in r for r in rows), 'Smoke errors; stop before full generation'
assert all((r.get('planner') or {}).get('transition_backend') == 'model' for r in rows), 'PATM model must load'
drift = [{'id': r['id'], 'local': LOCAL_SMOKE[r['id']], 'kaggle_status': r.get('solver_status'), 'kaggle_j': r.get('objective_j')} for r in rows if r.get('solver_status') != LOCAL_SMOKE[r['id']].get('solver_status') or (r.get('objective_j') is not None and LOCAL_SMOKE[r['id']].get('objective_j') is not None and abs(r['objective_j']-LOCAL_SMOKE[r['id']]['objective_j']) > 1e-6)]
print({'smoke_count': len(rows), 'planned': sum(bool(r.get('solution')) for r in rows), 'drift': drift})
"""
    run = """if not DRY_RUN:
    subprocess.run([sys.executable, 'BE/ml/objective/gen_teacher_data_v4.py', '--repo', str(WORK), '--repo-rev', REPO_REV, '--out', str(OUT_DIR), '--start', str(START), '--count', str(N_REQUESTS), '--workers', str(WORKERS), '--seed', str(SEED), '--profile', 'mixed', '--shard', f'{SHARD_I}/{SHARD_N}', '--max-seconds', '39600'], check=True)
    result = subprocess.check_output([sys.executable, 'BE/ml/objective/gen_teacher_data_v4.py', '--out', str(OUT_DIR), '--report'], text=True)
    (OUT_DIR / 'summary.json').write_text(result, encoding='utf-8')
    print(result)
    print(shutil.make_archive(f'/kaggle/working/teacher_shared_shard{SHARD_I}of{SHARD_N}', 'zip', OUT_DIR))
else:
    print('DRY_RUN complete. Set False after reviewing smoke, then save one version per shard.')
"""
    return {"cells": [{"cell_type": "markdown", "metadata": {}, "source": ["# Teacher shared pipeline (CPU)\nUse a new dataset version/folder; do not mix with teacher_v4_20261201.\n"]},
                      code('%pip install ortools==9.15.6755 lightgbm==4.7.0 pydantic==2.14.3\nimport ortools, lightgbm, pydantic\nfrom ortools.sat.python import cp_model\nprint({"ortools": ortools.__version__, "lightgbm": lightgbm.__version__, "pydantic": pydantic.__version__})\n'), code(setup), code(smoke_code), code(run)],
            "metadata": {"kernelspec": {"display_name": "Python 3", "language": "python", "name": "python3"}},
            "nbformat": 4, "nbformat_minor": 5}


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--data-root", type=Path, default=DATA)
    parser.add_argument("--out", type=Path, default=OUT)
    parser.add_argument("--replace", action="store_true",
                        help="replace artifacts previously created by this builder")
    parser.add_argument("--smoke-data", type=Path, required=True, help="fresh shared-pipeline teacher smoke folder")
    args = parser.parse_args()
    repo = ROOT
    data = args.data_root
    smoke_dir = args.smoke_data
    smoke_paths = sorted(smoke_dir.glob("teacher_*.jsonl"))
    smoke = [json.loads(line) for path in smoke_paths for line in path.read_text(encoding="utf-8").splitlines()
             if line.strip() and "error" not in json.loads(line)]
    if len({row.get("coverage_bucket") for row in smoke}) < 4 or any((row.get("planner") or {}).get("pipeline_version") != "shared_prepare_v1" for row in smoke):
        raise SystemExit(f"Need four coverage buckets of fresh shared-pipeline smoke rows at {smoke_dir}")
    sys.path.insert(0, str(ROOT))
    from BE.app.services.plan_pipeline import source_fingerprint
    source_sha = source_fingerprint(ROOT)
    if any((r.get("planner") or {}).get("pipeline_sha256") != source_sha for r in smoke):
        raise SystemExit("Smoke source fingerprint differs from current bundle; regenerate into a new folder")
    out = args.out
    out.mkdir(parents=True, exist_ok=True)
    names = ["davel_teacher_bundle.zip", "dataset-metadata.json", "davel_teacher_v4.ipynb", "KAGGLE_README.md",
             "davel_filter_v4_train.ipynb", "davel_pointer_v1.ipynb"]
    if any((out / name).exists() for name in names) and not args.replace:
        raise SystemExit("Refusing to overwrite an existing Kaggle bundle artifact")
    for name in names[4:]:
        (out / name).write_text((repo / "BE/ml/notebooks" / name).read_text(encoding="utf-8"), encoding="utf-8")
    requirements = "\n".join(f"{name}=={version}" for name, version in VERSIONS.items()) + "\n"
    stage = out / ".bundle_stage"
    stage.mkdir(exist_ok=False)
    files = [repo / "BE" / "common.py",
             repo / "BE" / "app" / "schemas" / "__init__.py",
             repo / "BE" / "app" / "schemas" / "trip.py",
             repo / "BE" / "app" / "__init__.py", repo / "BE" / "app" / "services" / "__init__.py",
             repo / "BE" / "ml" / "objective" / "gen_teacher_data_v4.py",
             repo / "BE" / "ml" / "filter" / "__init__.py",
             repo / "BE" / "ml" / "filter" / "features.py",
             repo / "BE" / "ml" / "filter" / "train.py",
             repo / "BE" / "ml" / "pointer" / "__init__.py",
             repo / "BE" / "ml" / "pointer" / "features.py",
             repo / "BE" / "ml" / "pointer" / "train.py",
             repo / "BE" / "app" / "services" / "pointer_hint.py",
             repo / "reports" / "objective_v1" / "scripts" / "eval_filter_v4_e2e.py",
             repo / "reports" / "objective_v1" / "scripts" / "eval_pointer_v1_e2e.py",
             repo / "BE" / "ml" / "patm" / "model.txt",
             repo / "BE" / "ml" / "patm" / "features.py",
             repo / "BE" / "ml" / "patm" / "estimate_duration.py",
             repo / "BE" / "ml" / "patm" / "prior.py",
             repo / "BE" / "ml" / "patm" / "transition_prior.json",
             repo / "BE" / "ml" / "weather_label" / "labeler.py",
             repo / "BE" / "ml" / "data" / "v2_rules.py",  # objective.dwell_kind (lazy import)
             repo / "BE" / "eval" / "gold" / "t051_scoped_suite.json",
             repo / "BE" / "app" / "services" / "objective_weights" / "v2_candidate_e4.json"]
    files += sorted((repo / "BE" / "app" / "services").glob("*.py"))
    snapshot = repo / "BE" / "data" / "snapshots" / "danang-v2"
    files += [snapshot / name for name in ("pois.json", "matrix.json", "transfers.json", "quarantine_google.json")]
    missing = [p for p in files if not p.is_file()]
    if missing:
        raise SystemExit("Missing bundle inputs:\n" + "\n".join(str(p) for p in missing))
    (stage / "requirements.txt").write_text(requirements, encoding="utf-8")
    zip_path = out / names[0]
    with zipfile.ZipFile(zip_path, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=6) as zf:
        zf.write(stage / "requirements.txt", "requirements.txt")
        for path in sorted(set(files)):
            zf.write(path, path.relative_to(repo).as_posix())
    (stage / "requirements.txt").unlink()
    stage.rmdir()
    metadata = {"title": "davel-teacher-shared-bundle", "id": "YOUR_KAGGLE_USERNAME/davel-teacher-shared-bundle",
                "licenses": [{"name": "CC0-1.0"}], "isPrivate": True}
    (out / names[1]).write_text(json.dumps(metadata, indent=2) + "\n", encoding="utf-8")
    (out / names[2]).write_text(json.dumps(notebook(smoke), ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    readme = """# Teacher shared pipeline: Kaggle regeneration

Upload davel_teacher_bundle.zip as a NEW private dataset (suggested slug davel-teacher-shared-bundle).
Keep old notebooks and data archives unchanged. Use the three notebooks in this folder.

1. Teacher: CPU, Internet On for existing pip dependencies; DRY_RUN=True first.
   Point DATASET_FOLDER to the new dataset mount if more than one code bundle is attached.
   After smoke succeeds set DRY_RUN=False; keep START=300000, SEED=20261123,
   N_REQUESTS=10000, SHARD_N=3; run SHARD_I=0,1,2 as separate saved versions.
   WORKERS=2. Download teacher_shared_shard0of3.zip, shard1of3.zip, shard2of3.zip.
2. Extract into a NEW data/teacher_shared_pipeline_<date>/shard{0,1,2} folder.
   Check 10000 unique IDs, no errors, same pipeline_sha256/objective/order/weather
   provenance and disjoint shards. Keep request-level split seed 20261201 for both models.
3. Upload the new data as davel-teacher-shared-data; update DATA_FOLDER/slug parameters
   in filter and pointer notebooks. Filter uses CPU; pointer uses T4, DRY_RUN=True first.
   Training notebooks must reject old/mixed pipeline data; do not combine old teacher_v4.
4. Filter/pointer remain OFF pending recall, E2E and blind-judge gates in the handoff.

The old teacher dataset is an archive until the new 10k passes all checks. No deletion
is performed by these notebooks. Request IDs are retained to preserve split identity.
"""
    (out / names[3]).write_text(readme, encoding="utf-8")
    with zipfile.ZipFile(zip_path) as zf:
        print(f"bundle={zip_path} size={zip_path.stat().st_size} bytes")
        print("files:")
        for name in zf.namelist():
            print(name)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
