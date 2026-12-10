# Predict-and-Search (PaS v2) — Opt-in CP-SAT Trust Region

## What PaS Is

Predict-and-Search (PaS) scores the ~40 candidate POIs for each planning day using an 88-feature schema-2 LightGBM model (`BE/ml/pas/features_v2.py`) and adds a single linear trust-region constraint to CP-SAT:

```text
sum(visit[i] for i in S0) <= delta
```

where `S0` is the set of `m` lowest-probability non-protected (`not in must_visit`) candidate POIs. This shrinks the active CP-SAT search space while still allowing the solver to recover up to `delta` missed POIs.

**Default is OFF:** when `DAVEL_PAS_MODE` is unset or empty, PaS is never loaded or applied and planner output is byte-identical to baseline.

## Environment Variables

| Variable | Default | Description |
|---|---|---|
| `DAVEL_PAS_MODE` | `""` (off) | Set to `model` to enable PaS v2. |
| `DAVEL_PAS_M` | `28` | Number of lowest-probability eligible POIs placed in `S0`. |
| `DAVEL_PAS_DELTA` | `1` | Trust-region budget (`sum(S0) <= delta`). |
| `DAVEL_PAS_MODEL` | `BE/ml/pas/models/v2_lgbm` | Path to a schema-2 LightGBM model directory (`model.txt` + `meta.json`). |

## Recommended Configuration

```bash
DAVEL_PAS_MODE=model
DAVEL_PAS_M=28
DAVEL_PAS_DELTA=1
```

Scope notes:

- The numbers below were measured with the E4 objective weights and `deterministic_time=2.0` (or 1.5), against
  a `det=5.0` reference. The HTTP API still plans with `PLAN_DETERMINISTIC_TIME = 5.0` and the v1 weights; this
  PR does not change either. Lowering the API budget when PaS is on is a separate, later decision.
- **Fail-open:** if the model cannot be loaded or scored (missing file, checksum mismatch, bad scores) or the
  caller set no request context, PaS logs a warning and the day is solved without the trust region. It never
  fails a plan.

## Holdout Evaluation Summary (200 Fresh Held-Out Requests, E4 / HYBRID / cap=40 / 1 worker)

Sequential single-process clean latency vs `reference_det5` (`det=5.0`):

| Configuration | `det` | `J >= 99% vs ref` | `request_complete` | `hard gate` | Clean wall `p50 / p95` (s) |
|---|---:|---:|---:|---:|---:|
| `control_det2p5` (baseline, PaS off) | 2.5 | 68.8% (137/199) | 146/200 | 199/200 | 14.10 / 47.63 |
| `pm_v2_m28` (`m=28, delta=1`) | 1.5 | **79.9%** (159/199) | **149/200** | 199/200 | **7.81 / 21.49** |
| `pm_v2_m28_det2` (`m=28, delta=1`) | 2.0 | **81.4%** (162/199) | 149/200 | 199/200 | 7.39 / 22.66 |

At `det=1.5`, `pm_v2_m28` beats `control_det2p5` by **+11.1 pp** while running **~1.8× faster at p50** and **~2.2× faster at p95** (`~21–23 s` vs `~43–48 s`).

## Replacing the Model for PaS v3

1. Train a new schema-2 LightGBM model using the exact `FEATURES_V2` feature order in `BE/ml/pas/features_v2.py` (or bump the schema version and update `hint_phase1.py`).
2. Save `model.txt` and `meta.json` (with `schema: 2`, `model_kind: "lgbm_binary"`, `features`, `vocab`, and `model_sha256 = sha256(model.txt)`) into `BE/ml/pas/models/v2_lgbm/` (or point `DAVEL_PAS_MODEL` at a new directory).
3. Run `python -m pytest BE/tests/unit/test_pas_v2_runtime.py` to verify checksum and runtime parity.
