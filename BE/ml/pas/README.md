# Predict-and-Search (PaS) — CP-SAT trust region

On by default with the schema-3 LightGBM v5 model, for `POST /v1/itinerary` and for new
plans made in the app. Replans never use it. `model.txt` SHA256: `f04fc72bd990b098c8f0b80fae74af17c1e723fff2b6646f995323dc5b333f39`.
R13 covers the plain API. R14 covers the app budget and missed two frozen criteria; see
`reports/pas_v5/app_plans_criteria.md`. Older models remain in Git history.
Model files use `.gitattributes -text` for byte-exact checksums.

PaS scores the current daily candidate pool and adds `sum(visit[i] for i in S0) <= delta`,
where S0 contains the m lowest-scoring non-protected POIs. Must-visits and travel-group picks are protected.

| Environment | Default | Meaning |
|---|---|---|
| DAVEL_PAS_MODE | model | `off` or empty turns PaS off everywhere |
| DAVEL_PAS_APP | on | `off` or empty turns PaS off for app plans only |
| DAVEL_PAS_MODEL | BE/ml/pas/models/v5_lgbm | schema-2 or schema-3 model directory |
| DAVEL_PAS_M | 28 | number of eligible low-score POIs in S0 |
| DAVEL_PAS_DELTA | 1 | allowed visits within S0 |
| DAVEL_PAS_MIN_ELIGIBLE | 38 | skip the region for smaller pools |
| DAVEL_PAS_MEAL_KEEP | 3 | best restaurants kept outside S0 |
| DAVEL_PAS_DET | 3 | nominal main POST itinerary search budget, only after successful region application |

Main POST itinerary retains nominal det5 when PaS is off, model/scoring fails or its region is skipped/nonrestrictive.
The objective's existing search scaling still applies (v1 x1.2). Diagnostic, diversity refill and offline budgets stay caller-controlled.
The rolling replan service and lifecycle replan requests do not apply PaS and keep their existing budgets,
including the rolling service's nominal det2. A fresh POST itinerary carrying `trip.resume` is still a main
planning call; it is covered by the separate HTTP resume/GPS experiment, not suppressed by a GPS guard.
No polish is included. Invalid/nonfinite/nonpositive DAVEL_PAS_DET falls back to the normal budget.
The environment is process-local. App plans keep their fast budget; DAVEL_PAS_DET does not apply to them.

Historical v4 result: the fresh 200-ID balanced/v1 experiment measured m28 J99=189/200 and m24=188/200;
both missed the frozen 95% quality criterion despite improved latency. These offline results are not HTTP/GPS guarantees.
The v4 fit/val requests lacked GPS origin/resume/areas; v5 was built with those variants.
There is no GPS-specific runtime guard in this implementation.

Replacement: use the exact feature order of the model schema, its metadata/vocab/model checksum, and preserve model bytes.
Run `python -m pytest BE/tests/unit/test_pas_v2_runtime.py BE/tests/unit/test_pas_http_budget.py -q`,
then the full unit suite. Override DAVEL_PAS_MODEL only for explicit experiments.
