#!/usr/bin/env python3
"""Build a private Kaggle dataset bundle outside the repository."""
from __future__ import annotations

import argparse
import hashlib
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


def bundle_contract() -> dict:
    sys.path.insert(0, str(ROOT))
    from BE.app.services.plan_pipeline import PIPELINE_VERSION, source_fingerprint
    weights = ROOT / "BE/app/services/objective_weights/v2_candidate_e4.json"
    return {"pipeline_sha256": source_fingerprint(ROOT), "pipeline_version": PIPELINE_VERSION,
            "objective_version": json.loads(weights.read_bytes())["version"],
            "objective_sha256": hashlib.sha256(weights.read_bytes()).hexdigest(),
            "pool_wall_cap_s": 0.0, "repo_rev": repo_revision()}


def contract_check(contract: dict) -> str:
    return ("# This notebook is tied to the newly published E4 bundle.\n"
            "EXPECTED_BUNDLE = " + repr(contract) + "\n"
            "assert json.loads((bundle_repo / 'bundle_manifest.json').read_text()) == EXPECTED_BUNDLE, 'Wrong code bundle version'\n"
            "assert expected_source == EXPECTED_BUNDLE['pipeline_sha256'], 'Bundle source was modified'\n"
            "assert expected_objective == EXPECTED_BUNDLE['objective_sha256'], 'Bundle objective was modified'\n")


def notebook(smoke: list[dict], contract: dict | None = None) -> dict:
    contract = contract or bundle_contract()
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
    setup += 'LOCAL_SMOKE = None  # optional local reference; timeout solutions may differ\n'
    setup += 'OBJECTIVE = \"BE/app/services/objective_weights/v2_candidate_e4.json\"\n'
    setup += 'bundle_repo = WORK\nsys.path.insert(0, str(WORK))\nimport hashlib\nfrom BE.app.services.plan_pipeline import source_fingerprint\nexpected_source = source_fingerprint(WORK)\nexpected_objective = hashlib.sha256((WORK / OBJECTIVE).read_bytes()).hexdigest()\n'
    setup += contract_check(contract)
    setup += 'REPO_REV = ' + repr(repo_revision()) + '\n'
    smoke_code = """smoke_dir = Path('/kaggle/working/shared_pipeline_smoke')
smoke_ids = LOCAL_SMOKE or dict.fromkeys(['gv4-300000', 'gv4-300035', 'gv4-300060', 'gv4-300075', 'gv4-300076'])
for rid in smoke_ids:
    idx = int(rid.rsplit('-', 1)[1])
    subprocess.run([sys.executable, 'BE/ml/objective/gen_teacher_data_v4.py', '--repo', str(WORK), '--repo-rev', REPO_REV, '--objective', OBJECTIVE, '--out', str(smoke_dir), '--start', str(idx), '--count', '1', '--workers', str(WORKERS), '--seed', str(SEED), '--profile', 'mixed', '--tag', 'smoke'], check=True)
rows = [json.loads(line) for path in smoke_dir.glob('teacher_*.jsonl') for line in path.read_text().splitlines() if line.strip()]
assert len({r['id'] for r in rows}) == len(smoke_ids)
assert all('error' not in r for r in rows), 'Smoke errors; stop before full generation'
assert all((r.get('planner') or {}).get('transition_backend') == 'model' for r in rows), 'PATM model must load'
drift = [{'id': r['id'], 'local': LOCAL_SMOKE[r['id']], 'kaggle_status': r.get('solver_status'), 'kaggle_j': r.get('objective_j')} for r in rows if LOCAL_SMOKE and (r.get('solver_status') != LOCAL_SMOKE[r['id']].get('solver_status') or (r.get('objective_j') is not None and LOCAL_SMOKE[r['id']].get('objective_j') is not None and abs(r['objective_j']-LOCAL_SMOKE[r['id']]['objective_j']) > 1e-6))]
for row in rows:
    assert row['objective_version'] == EXPECTED_BUNDLE['objective_version']
    assert row['objective_sha256'] == expected_objective
    assert row['planner']['pipeline_sha256'] == expected_source
    assert row['planner']['pool_wall_cap_s'] == 0.0
print({'smoke_count': len(rows), 'planned': sum(bool(r.get('solution')) for r in rows), 'drift': drift})
"""
    run = """if not DRY_RUN:
    subprocess.run([sys.executable, 'BE/ml/objective/gen_teacher_data_v4.py', '--repo', str(WORK), '--repo-rev', REPO_REV, '--objective', OBJECTIVE, '--out', str(OUT_DIR), '--start', str(START), '--count', str(N_REQUESTS), '--workers', str(WORKERS), '--seed', str(SEED), '--profile', 'mixed', '--shard', f'{SHARD_I}/{SHARD_N}', '--max-seconds', '39600'], check=True)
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
    parser.add_argument("--pointer-only", action="store_true",
                        help="schema-2 pointer retraining against the frozen E4 data")
    parser.add_argument("--smoke-data", type=Path, help="fresh shared-pipeline teacher smoke folder")
    args = parser.parse_args()
    repo = ROOT
    data = args.data_root
    smoke_dir = args.smoke_data
    smoke_paths = sorted(smoke_dir.glob("teacher_*.jsonl")) if smoke_dir else []
    smoke = [json.loads(line) for path in smoke_paths for line in path.read_text(encoding="utf-8").splitlines()
             if line.strip() and "error" not in json.loads(line)]
    if smoke_dir and len({row.get("coverage_bucket") for row in smoke}) < 4:
        raise SystemExit(f"Need four coverage buckets of fresh shared-pipeline smoke rows at {smoke_dir}")
    sys.path.insert(0, str(ROOT))
    from BE.app.services.plan_pipeline import source_fingerprint
    source_sha = source_fingerprint(ROOT)
    contract = bundle_contract()
    if args.pointer_only:
        from BE.ml.pointer.features import FEATURE_SCHEMA, CANDIDATE_POLICY
        contract["feature_schema"] = FEATURE_SCHEMA
        contract["candidate_policy"] = CANDIDATE_POLICY
        contract["pointer_files"] = {name: hashlib.sha256((ROOT / name).read_bytes()).hexdigest()
            for name in ("BE/ml/pointer/features.py", "BE/ml/pointer/train.py", "BE/ml/pointer/provenance.py")}
    if any((r.get("planner") or {}).get("pipeline_sha256") != source_sha for r in smoke):
        raise SystemExit("Smoke source fingerprint differs from current bundle; regenerate into a new folder")
    out = args.out
    out.mkdir(parents=True, exist_ok=True)
    names = ["davel_teacher_bundle.zip", "dataset-metadata.json", "davel_teacher_v4.ipynb", "KAGGLE_README.md",
             "davel_filter_v4_train.ipynb", "davel_pointer_v1.ipynb"]
    output_names = [names[i] for i in (0, 1, 3, 5)] if args.pointer_only else names
    if any((out / name).exists() for name in output_names) and not args.replace:
        raise SystemExit("Refusing to overwrite an existing Kaggle bundle artifact")
    for name in (names[5:] if args.pointer_only else names[4:]):
        training = json.loads((repo / "BE/ml/notebooks" / name).read_text(encoding="utf-8"))
        validation = training["cells"][3]
        code = "".join(validation["source"])
        code = code.replace("seen = set()", contract_check(contract) + "seen = set()")
        if args.pointer_only:
            code += "\nassert FEATURE_SCHEMA == EXPECTED_BUNDLE['feature_schema']\n"
            code += "assert CANDIDATE_POLICY == EXPECTED_BUNDLE['candidate_policy']\n"
            code += "for name, digest in EXPECTED_BUNDLE['pointer_files'].items():\n"
            code += "    assert hashlib.sha256((bundle_repo / name).read_bytes()).hexdigest() == digest, 'Pointer code was modified'\n"
        validation["source"] = code.splitlines(True)
        (out / name).write_text(json.dumps(training, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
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
             repo / "BE" / "ml" / "pointer" / "provenance.py",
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
    files += sorted((repo / "BE/app/services/objective_weights").glob("*.json"))
    snapshot = repo / "BE" / "data" / "snapshots" / "danang-v2"
    files += [snapshot / name for name in ("pois.json", "matrix.json", "transfers.json", "quarantine_google.json")]
    missing = [p for p in files if not p.is_file()]
    if missing:
        raise SystemExit("Missing bundle inputs:\n" + "\n".join(str(p) for p in missing))
    (stage / "requirements.txt").write_text(requirements, encoding="utf-8")
    zip_path = out / names[0]
    with zipfile.ZipFile(zip_path, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=6) as zf:
        zf.write(stage / "requirements.txt", "requirements.txt")
        zf.writestr("bundle_manifest.json", json.dumps(contract, indent=2) + "\n")
        for path in sorted(set(files)):
            zf.write(path, path.relative_to(repo).as_posix())
    (stage / "requirements.txt").unlink()
    stage.rmdir()
    metadata = {"title": "davel-teacher-shared-bundle", "id": "YOUR_KAGGLE_USERNAME/davel-teacher-shared-bundle",
                "licenses": [{"name": "CC0-1.0"}], "isPrivate": True}
    if args.pointer_only:
        metadata.update(title="davel-pointer-align-bundle", id="YOUR_KAGGLE_USERNAME/davel-pointer-align-bundle")
    (out / names[1]).write_text(json.dumps(metadata, indent=2) + "\n", encoding="utf-8")
    if not args.pointer_only:
        (out / names[2]).write_text(json.dumps(notebook(smoke, contract), ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    readme = """# Sinh teacher E4 và train trên Kaggle

Teacher dùng **v2_candidate_e4**, runtime vẫn mặc định v1. Không trộn dữ liệu teacher cũ.
Giữ nguyên ZIP/notebook cũ; dùng dataset mới, private. Không cần GPU cho teacher/filter.

1. Tạo Kaggle Dataset private mới, upload `davel_teacher_bundle.zip` trong thư mục này.
   Giữ nguyên tên ZIP; Kaggle tự giải nén cũng được. Không upload notebook thay cho dataset.
2. Import `davel_teacher_v4.ipynb`, Add Input dataset vừa tạo, Internet On, accelerator None (CPU).
   `DATASET_FOLDER='/kaggle/input'`; nếu gắn nhiều bundle thì chỉ định đúng thư mục dataset mới.
   Giữ `DRY_RUN=True`, `LOCAL_SMOKE=None`, chạy tất cả cell. Smoke kiểm tra 5 ca và provenance;
   nghiệm feasible-timeout có thể khác giữa máy. Kiểm tra không có error trước khi chạy đầy đủ.
3. Tạo **ba bản notebook riêng**, lần lượt `SHARD_I=0`, `1`, `2`, cùng `SHARD_N=3`.
   Cả ba giữ `N_REQUESTS=10000`, `START=300000`, `SEED=20261123`, `WORKERS=2`.
   Đặt `DRY_RUN=False`, Save Version → Save & Run All cho từng bản CPU.
   Tổng 10.000 request chia ba shard, không phải 10.000 mỗi shard.
   Giữ objective E4, HYBRID, thời tiết cố định, det=5, wall=60 mỗi solve; pool wall cap=0.
   Bucket: gold 35%, conflict 25%, nhiều ngày 15%, ngẫu nhiên 25%.
   Tải `teacher_shared_shard0of3.zip`, `teacher_shared_shard1of3.zip`, `teacher_shared_shard2of3.zip`.
   Nếu bị giới hạn phiên: gắn output cũ, giải nén vào OUT_DIR trước khi chạy tiếp cùng cấu hình;
   generator append và bỏ qua ID đã có, từ chối provenance khác. Tải output mỗi phiên.
4. Tạo dataset dữ liệu private mới, upload cả ba ZIP shard. Đừng upload output smoke.
   Dataset code bundle và dataset teacher là hai input riêng. Đợi đủ ba shard mới train.
5. Import `davel_filter_v4_train.ipynb`, CPU, Internet On; Add Input cả bundle mới và data mới.
   Sửa `BUNDLE_DATASET_HINT`, `DATA_DATASET_HINT` theo tên dataset, hoặc `DATA_FOLDER` theo mount.
   Chạy `DRY_RUN=True` trước, sau đó phiên mới `DRY_RUN=False` và Save & Run All.
   Notebook kiểm tra đủ đúng 10.000 ID, không trùng, không error, source/objective đúng bundle,
   PATM model và policy offline trước khi train. Tải `filter_v4_out.zip`.
6. Import `davel_pointer_v1.ipynb`, bật GPU (T4), Internet On; Add Input cả bundle và data mới.
   Đặt `DATASET_SLUG`, `BUNDLE_SLUG`, hoặc `DATA_FOLDER` theo mount; `DRY_RUN=True` chạy 1 epoch trước.
   Sau khi kiểm tra metrics/parity, tạo phiên mới `DRY_RUN=False` (8 epoch), Save & Run All.
   Không dùng lại checkpoint dry-run cho full run. Tải `pointer_v1_out.zip`.
7. Cả hai notebook giữ split request seed **20261201**. `RUN_E2E=False` mặc định;
   training không tự bật model production. Filter/pointer chỉ được bật sau gate recall/E2E/blind judge.

Không pin numpy. LOCAL_SMOKE=None bỏ so sánh điểm với máy local, vẫn chạy kiểm tra smoke.
Fingerprint, tên objective và SHA weights phải khớp; gặp lỗi provenance thì chọn đúng bundle/data,
không bỏ assert. Manifest trong ZIP ghi revision và fingerprint của mã nguồn đóng gói.
"""
    if args.pointer_only:
        readme = (ROOT / "BE/ml/pointer/KAGGLE_README.md").read_text(encoding="utf-8")
    (out / names[3]).write_text(readme, encoding="utf-8")
    with zipfile.ZipFile(zip_path) as zf:
        print(f"bundle={zip_path} size={zip_path.stat().st_size} bytes")
        print("files:")
        for name in zf.namelist():
            print(name)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
