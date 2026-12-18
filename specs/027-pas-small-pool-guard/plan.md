# Plan, checklist and tasks

- Parse a nonnegative `DAVEL_PAS_MIN_ELIGIBLE`, default 38; invalid values fail open.
- After scoring and filtering protected POIs, skip adding a region below the threshold.
- Return an unapplied event; existing API budget logic keeps the normal budget.
- Verify 37/38 boundaries, protected candidates, override, off and whole PaS suite.
- Commit locally with the required attribution; no push or PR.
- Recheck affected R11 requests and frozen unaffected/A parity samples.
- Freeze a disjoint fresh set (40 areas, 25 resume, 25 no_gps, 25 gps), seed 20261218.
- Run sequential HTTP A/V5G with RAM1500/500 guards; report frozen criteria and missing data.

Read-only analysis: adding no CP constraint and returning `applied=False` uses the
existing off/fallback budget path; no budget or model changes are required.
Acceptance: boundary tests and PaS suite pass, parity checks pass before fresh HTTP;
report failures without tuning the threshold or restarting automatically.
