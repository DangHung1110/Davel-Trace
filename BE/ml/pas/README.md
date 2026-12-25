# Predict-and-Search (PaS) — opt-in CP-SAT trust region

Default OFF: unset/empty `DAVEL_PAS_MODE` loads no PaS model and preserves baseline output.
The shipped model is schema-2 LightGBM v4 (88 features), trained on v1 balanced soft labels.
`model.txt` SHA256: `9019c9ad931a8e74b968aa6068a3e15373a1925611af4eace4dcaaf2c37ec205`.
The previous v3 artifact remains in Git history. Model files use `.gitattributes -text` for byte-exact checksums.

PaS scores the current daily candidate pool and adds `sum(visit[i] for i in S0) <= delta`,
where S0 contains the m lowest-scoring non-protected POIs. Must-visits are protected.

| Environment | Default | Meaning |
|---|---|---|
| DAVEL_PAS_MODE | empty/off | `model` enables experimental PaS |
| DAVEL_PAS_MODEL | BE/ml/pas/models/v4_lgbm | schema-2 model directory |
| DAVEL_PAS_M | 28 | number of eligible low-score POIs in S0 |
| DAVEL_PAS_DELTA | 1 | allowed visits within S0 |
| DAVEL_PAS_DET | 3 | nominal main POST itinerary search budget, only after successful region application |

Main POST itinerary retains nominal det5 when PaS is off, model/scoring fails or its region is skipped/nonrestrictive.
The objective's existing search scaling still applies (v1 x1.2). Diagnostic, diversity refill and offline budgets stay caller-controlled.
The rolling replan service and lifecycle replan requests do not apply PaS and keep their existing budgets,
including the rolling service's nominal det2. A fresh POST itinerary carrying `trip.resume` is still a main
planning call; it is covered by the separate HTTP resume/GPS experiment, not suppressed by a GPS guard.
No polish is included. Invalid/nonfinite/nonpositive DAVEL_PAS_DET falls back to the normal budget.
The environment is process-local; this change does not enable PaS by default.

The fresh 200-ID balanced/v1 experiment measured m28 J99=189/200 and m24=188/200;
both missed the frozen 95% quality criterion despite improved latency. These offline results are not HTTP/GPS guarantees.
All fit/val and earlier test requests lacked GPS origin/resume/areas. GPS evaluation is required before any default enablement;
there is no GPS-specific runtime guard in this implementation.

Replacement: use the exact FEATURES_V2 order, schema2 metadata/vocab/model checksum, and preserve model bytes.
Run `python -m pytest BE/tests/unit/test_pas_v2_runtime.py BE/tests/unit/test_pas_http_budget.py -q`,
then the full unit suite. Override DAVEL_PAS_MODEL only for explicit experiments.
