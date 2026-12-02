#!/usr/bin/env python3
"""Build a private Kaggle dataset bundle outside the repository."""
from __future__ import annotations

import argparse
import json
from pathlib import Path
import subprocess
import zipfile

ROOT = Path(__file__).resolve().parents[3]
DATA = ROOT.parent / "davel_distill_data"
OUT = DATA / "kaggle"
SMOKE = DATA / "data" / "smoke_v4_20261201" / "verified_final"
VERSIONS = {"ortools": "9.15.6755", "lightgbm": "4.7.0", "numpy": "2.2.6"}


def repo_revision() -> str:
    result = subprocess.run(["git", "-c", f"safe.directory={ROOT.as_posix()}",
                             "describe", "--always", "--dirty"], cwd=ROOT,
                            capture_output=True, text=True, timeout=10)
    return result.stdout.strip() or "unknown"


def notebook(smoke: list[dict]) -> dict:
    baseline = {row["id"]: {"solver_status": row.get("solver_status"),
                              "objective_j": row.get("objective_j")}
                for row in smoke if row.get("id")}
    cells = [
        {"cell_type": "markdown", "metadata": {}, "source": [
            "# Davel teacher v4 (CPU)\n",
            "CP-SAT is CPU-only. Keep this notebook on the CPU accelerator.\n"]},
        {"cell_type": "code", "execution_count": None, "metadata": {}, "outputs": [],
         "source": ["%pip install ortools==9.15.6755 lightgbm==4.7.0 numpy==2.2.6\n"]},
        {"cell_type": "code", "execution_count": None, "metadata": {}, "outputs": [],
         "source": [
             "from pathlib import Path\nimport json, os, subprocess, sys, time, zipfile\n",
             "BUNDLE_ZIP = Path('/kaggle/input/davel-teacher-bundle/davel_teacher_bundle.zip')\n",
             "WORK = Path('/kaggle/working/davel_teacher_bundle')\n",
             "with zipfile.ZipFile(BUNDLE_ZIP) as zf: zf.extractall(WORK)\n",
             "os.chdir(WORK)\n",
             f"LOCAL_SMOKE = {json.dumps(baseline, ensure_ascii=False)}\n",
             f"REPO_REV = {json.dumps(repo_revision())}\n",
             "N_REQUESTS = 10000\nSHARD_I, SHARD_N = 0, 1\nSEED = 20261123\n",
             "START = 300000\nOUT_DIR = Path('/kaggle/working/teacher_v4')\nOUT_DIR.mkdir(parents=True, exist_ok=True)\n",
             "WORKERS = max(1, os.cpu_count() or 1)\n",
             "print({'cores': os.cpu_count(), 'workers': WORKERS, 'requests': N_REQUESTS, 'shard': f'{SHARD_I}/{SHARD_N}'})\n"]},
        {"cell_type": "code", "execution_count": None, "metadata": {}, "outputs": [],
         "source": [
             "# 50-request reproducibility smoke; first 40 IDs compare to local smoke records.\n",
             "smoke_dir = Path('/kaggle/working/smoke_v4_check'); smoke_dir.mkdir(exist_ok=True)\n",
             "smoke_cmd = [sys.executable, 'BE/ml/objective/gen_teacher_data_v4.py', '--repo', str(WORK), '--repo-rev', REPO_REV, '--out', str(smoke_dir), '--start', str(START), '--count', '50', '--workers', str(WORKERS), '--seed', str(SEED), '--tag', 'kaggle-smoke']\n",
             "subprocess.run(smoke_cmd, check=True)\n",
             "smoke_rows = [json.loads(line) for p in smoke_dir.glob('teacher_*.jsonl') for line in p.read_text(encoding='utf-8').splitlines() if line.strip()]\n",
             "current = {r['id']: r for r in smoke_rows}\n",
             "paired = sorted(set(current) & set(LOCAL_SMOKE))\n",
             "drift = [{'id': rid, 'local': LOCAL_SMOKE[rid], 'kaggle': {k: current[rid].get(k) for k in ('solver_status','objective_j')}} for rid in paired if current[rid].get('solver_status') != LOCAL_SMOKE[rid].get('solver_status') or (current[rid].get('objective_j') is not None and LOCAL_SMOKE[rid].get('objective_j') is not None and abs(current[rid]['objective_j']-LOCAL_SMOKE[rid]['objective_j']) > 1e-6)]\n",
             "print({'requests': len(current), 'matched_local_ids': len(paired), 'drift_count': len(drift), 'drift': drift})\n",
             "assert len(current) == 50 and len(paired) == min(40, len(LOCAL_SMOKE)), 'smoke output or local reference IDs are incomplete'\n"]},
        {"cell_type": "code", "execution_count": None, "metadata": {}, "outputs": [],
         "source": [
             "cmd = [sys.executable, 'BE/ml/objective/gen_teacher_data_v4.py', '--repo', str(WORK), '--repo-rev', REPO_REV, '--out', str(OUT_DIR), '--start', str(START), '--count', str(N_REQUESTS), '--workers', str(WORKERS), '--seed', str(SEED), '--shard', f'{SHARD_I}/{SHARD_N}']\n",
             "proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, bufsize=1)\n",
             "last = time.monotonic()\n",
             "while proc.poll() is None:\n    line = proc.stdout.readline()\n    if line: print(line.rstrip())\n    if time.monotonic() - last >= 60:\n        progress = sorted(OUT_DIR.glob('progress_*.json'), key=lambda p: p.stat().st_mtime)\n        print('progress:', progress[-1].read_text(encoding='utf-8') if progress else 'starting')\n        last = time.monotonic()\n",
             "if proc.wait() != 0: raise RuntimeError('generator failed')\n",
             "summary = subprocess.check_output([sys.executable, 'BE/ml/objective/gen_teacher_data_v4.py', '--repo', str(WORK), '--out', str(OUT_DIR), '--report'], text=True)\n",
             "(OUT_DIR / 'summary.json').write_text(summary, encoding='utf-8')\nprint(summary)\n",
             "archive = shutil.make_archive('/kaggle/working/teacher_v4_output', 'zip', OUT_DIR)\nprint('download:', archive)\n"]},
    ]
    # `shutil` is intentionally imported in the run cell, keeping the notebook self-contained.
    cells[-1]["source"].insert(0, "import shutil\n")
    return {"cells": cells, "metadata": {"kernelspec": {"display_name": "Python 3", "language": "python", "name": "python3"},
            "language_info": {"name": "python", "version": "3.11.0"}}, "nbformat": 4, "nbformat_minor": 5}


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--data-root", type=Path, default=DATA)
    parser.add_argument("--out", type=Path, default=OUT)
    parser.add_argument("--replace", action="store_true",
                        help="replace artifacts previously created by this builder")
    args = parser.parse_args()
    repo = ROOT
    data = args.data_root
    smoke_dir = data / "data" / "smoke_v4_20261201" / "verified_final"
    smoke_paths = sorted(smoke_dir.glob("teacher_*.jsonl"))
    smoke = [json.loads(line) for path in smoke_paths for line in path.read_text(encoding="utf-8").splitlines()
             if line.strip() and "error" not in json.loads(line)]
    if len({row.get("id") for row in smoke}) < 40:
        raise SystemExit(f"Need at least 40 successful smoke_v4 rows at {smoke_dir}")
    out = args.out
    out.mkdir(parents=True, exist_ok=True)
    names = ["davel_teacher_bundle.zip", "dataset-metadata.json", "davel_teacher_v4.ipynb", "KAGGLE_README.md"]
    if any((out / name).exists() for name in names) and not args.replace:
        raise SystemExit("Refusing to overwrite an existing Kaggle bundle artifact")
    requirements = "\n".join(f"{name}=={version}" for name, version in VERSIONS.items()) + "\n"
    stage = out / ".bundle_stage"
    stage.mkdir(exist_ok=False)
    files = [repo / "BE" / "common.py",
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
    metadata = {"title": "davel-teacher-bundle", "id": "YOUR_KAGGLE_USERNAME/davel-teacher-bundle",
                "licenses": [{"name": "CC0-1.0"}], "isPrivate": True}
    (out / names[1]).write_text(json.dumps(metadata, indent=2) + "\n", encoding="utf-8")
    (out / names[2]).write_text(json.dumps(notebook(smoke), ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    readme = """# Davel teacher v4 trên Kaggle (CPU)\n\n1. Sửa `id` trong `dataset-metadata.json` thành `username/davel-teacher-bundle`.\n2. Upload thư mục này bằng `kaggle datasets create -p <folder>` (hoặc tạo Dataset riêng tư trên web rồi tải `davel_teacher_bundle.zip` lên). Đặt slug dataset là `davel-teacher-bundle`.\n3. Tạo Notebook, Add Data dataset này, chọn CPU accelerator và bật Internet để pip cài đúng phiên bản trong notebook. CP-SAT chỉ chạy CPU; Kaggle session có giới hạn 12 giờ.\n4. Mở `davel_teacher_v4.ipynb`. Smoke 50 request chạy trước; 40 ID đầu đối chiếu status/objective với smoke cục bộ đã nhúng. Sau đó chỉnh `N_REQUESTS`, `SHARD_I`, `SHARD_N`, `START`, `SEED` rồi chạy generation.\n\n## Chia 10k request thành shard\n\nĐặt `N_REQUESTS = 10000`, giữ nguyên `START = 300000` và `SEED`, rồi chạy các phiên lần lượt với `SHARD_N = 5` và `SHARD_I = 0,1,2,3,4`. Mỗi phiên xử lý `idx % 5 == SHARD_I`; tải riêng từng `teacher_v4_output.zip`. Resume cùng shard/session bằng cách chạy lại cùng tham số và output; generator bỏ qua ID đã có.\n\n## Gộp và train\n\nGiải nén từng kết quả vào cùng thư mục `davel_distill_data/data/teacher_v4_<date>/` (giữ các file JSONL; không ghi đè file cùng tên). Nếu tên file trùng, đổi tên trước khi ghép. Sau đó từ repo chạy:\n\n```powershell\npython -m BE.ml.filter.train --data ..\\davel_distill_data\\data\\teacher_v4_<date> --out ..\\davel_distill_data\\models\\filter_v4_<date> --gen v4\n```\n\nNotebook tạo `summary.json` và ZIP output để tải về. Notebook không tải lên Kaggle hoặc train model tự động.\n"""
    (out / names[3]).write_text(readme, encoding="utf-8")
    with zipfile.ZipFile(zip_path) as zf:
        print(f"bundle={zip_path} size={zip_path.stat().st_size} bytes")
        print("files:")
        for name in zf.namelist():
            print(name)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
