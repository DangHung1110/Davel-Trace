# Predict-and-Search (PaS) — Opt-in CP-SAT Trust Region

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
| `DAVEL_PAS_MODE` | `""` (off) | Set to `model` to enable PaS. |
| `DAVEL_PAS_M` | `28` | Number of lowest-probability eligible POIs placed in `S0`. |
| `DAVEL_PAS_DELTA` | `1` | Trust-region budget (`sum(S0) <= delta`). |
| `DAVEL_PAS_MODEL` | `BE/ml/pas/models/v3_lgbm` | Path to a schema-2 LightGBM model directory (`model.txt` + `meta.json`). |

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

## Shipped Model: PaS v3 (`BE/ml/pas/models/v3_lgbm`)

Same schema-2 feature set and runtime as v2 (no code change); retrained with LightGBM `xentropy` on **soft labels**
(fraction of near-optimal visit sets, within 1% of the best J, across CP-SAT seeds 0/101/202) and context sample
weights (must/wish POIs, near-certain POIs, rare categories). The v2 model was removed.

Interleaved A/B (each request runs v2 and v3 back to back, order alternating), E4 / HYBRID / cap=40 / 1 worker,
m=28, delta=1, det=2.0, against a det=5.0 reference. 200 holdout + 200 eval200 requests (398 with a valid J):

| Model | `J >= 99% vs ref` | p50 / p95 wall (s) |
|---|---:|---:|
| v2 (removed) | 81.4% (324/398) | 10.66 / 33.06 |
| **v3 (shipped)** | **84.4% (336/398)** | 10.66 / 32.29 |

- Better on both splits (holdout 84.9% vs 81.4%, eval200 83.9% vs 81.4%); discordant pairs 27 v3-only / 15 v2-only,
  exact sign test p = 0.088, so the gain is consistent but not significant at 0.05.
- Paired latency ratio v3/v2: median 0.993, 90% CI [0.983, 1.002] (no latency cost). Scoring adds ~15 ms per request.
- On the holdout, misses caused by the model dropping 2+ needed POIs fell from 25 to 15.
- Reference without PaS on the same holdout: `control_det2p5` 68.8% J>=99%, p50/p95 14.1 / 42.7 s (clean, sequential).
- Absolute seconds above were measured while the machine was under other load; compare arms, not to other tables.

## Replacing the Model

1. Train a new schema-2 LightGBM model using the exact `FEATURES_V2` feature order in `BE/ml/pas/features_v2.py` (or bump the schema version and update `hint_phase1.py`).
2. Save `model.txt` and `meta.json` (with `schema: 2`, `model_kind: "lgbm_binary"`, `features`, `vocab`, and `model_sha256 = sha256(model.txt)`) into `BE/ml/pas/models/v3_lgbm/` (or point `DAVEL_PAS_MODEL` at a new directory).
3. Run `python -m pytest BE/tests/unit/test_pas_v2_runtime.py` to verify checksum and runtime parity.
