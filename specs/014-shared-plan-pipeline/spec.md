# Shared planner preparation and teacher regeneration

Status: local implementation and validation complete (2026-12-02); full Kaggle generation/training pending user upload.

User approved HYBRID, shared API/eval/generator preparation, unchanged E4 coefficients,
and a fresh full teacher dataset after parity checks. Existing teacher data is an
archive for comparison, not the new training input; remove it only after the new
dataset is complete and validated. No direct pushes to main/dev, API/DB contract changes, new dependencies,
or local torch. Keep at most two solver processes.

## Requirements

- Share profile filtering, must-visit cleanup, origin handling, retrieval with matrix,
  profile-aware ranking, template selection and context construction across API,
  evaluation and generation. Preserve API warnings, omitted-profile behavior and GPS.
- API keeps live weather. Offline evaluation/generation explicitly uses the existing
  fixed 30 C / zero-rain planning prior, without network; record that policy.
- HYBRID is the default order policy; explicit HARD/SOFT overrides remain available.
  The fallback occurs after the complete rung ladder and always reports a warning.
- Keep E4 coefficients unchanged; do not enable learned filter/pointer automatically.
- New data must record pipeline/weather/order/source provenance and reject incompatible
  resume. Preserve request-level split IDs and support folder-parameterized notebooks.

## Alternatives and decision

Retaining independent preparation leaves train/runtime drift. Calling the HTTP API
from Kaggle introduces server/DB/network dependencies. Use a shared service preparation
function and shared per-profile solve seam; the router retains multi-profile diversity.

## Acceptance

- API and offline preparation have equal cleaned trip, pool, rank and context for
  equal weather/profile inputs; solve parity checked on representative requests.
- Existing profile, order, GPS, multiday, gate and pointer/filter unit checks pass.
- New bundle is extracted and used to generate at least one request per bucket;
  tiny filter training succeeds. Notebook code compiles, no numpy pin or Python null,
  dataset discovery works with nested Kaggle folders and DRY_RUN is available.
- All old data/models/labels/eval outputs remain intact; generated artifacts are in DATA.

## Plan / checklist

- [x] Extract preparation preserving router behavior and test its boundary.
- [x] Connect baseline/eval/generator; use fixed offline weather and provenance.
- [x] Make HYBRID default; test fallback and explicit overrides.
- [x] Run focused and broader planner tests, then deterministic parity smoke.
- [x] Build fresh Kaggle artifacts, extract and smoke each bucket, train tiny filter.
- [x] Write runbook and handoff identifying the new training folder and old archive.

Kaggle full generation/training is performed by the user after upload. The user later
authorized pushing the task branch and creating a PR into main; merging remains the user's action.
Diverse latency optimization and E4 weight ablations
are deferred until separate evidence warrants them.

Implementation evidence and external steps: reports/objective_v1/notes/SHARED_PIPELINE_RETRAIN_20261202.md. Bundle smoke has equal inputs in 4/4, equal outputs in 3/4 with one feasible-timeout/optimal drift; no claim of cross-process bitwise reproducibility.
