# Objective release follow-up — 03/12/2026

User approved implementing the follow-up to the fresh v1/E4 decision report.
Keep v1 default, existing E4 coefficients, optional models off and the running
Kaggle bundle/data unchanged. Never merge main on the user's behalf.

## Scope and approach

1. Use the canonical validator `passed` verdict in the shared plan scorer.
   This fixes profile plans, repairs and multiday aggregation together. Old
   score-only records lacking `passed` retain the fail-closed status fallback.
   Recomputing hardness from status names would duplicate request-dependent
   strict-rule policy, so the scorer must not own that policy.
2. Diagnose q06/savings wish loss, q25 and gv2-000295 route/meal regressions,
   and slow savings pool enumeration on q01/q02. Instrument only the standalone
   diagnostic process; retain raw outputs and source/weights/input provenance.
3. Make a runtime performance/search correction only if a measured cause supports
   it. Do not silently shorten search budgets or retune weights against these
   test cases. If a correction changes plans, use new comparison outputs and
   report the effect rather than replacing prior evidence.
4. Sonnet judging resumes only after subscription quota is available; preserve
   all attempts, use the fixed model and the existing 219-pair blind protocol.

## Acceptance

- Actual validator -> response -> scorer regression covers soft failure versus
  explicitly strict failure; an explicit false verdict cannot be overridden by
  passing statuses. Related profile, repair and multiday tests pass.
- Replay the 78 stored HTTP plans read-only: scores agree with their canonical
  hard verdict, including the 38 previously inconsistent plans.
- Trace root optimizer calls, nested pool calls and solver work/elapsed time;
  distinguish UNKNOWN from proven infeasibility and identify which wishes survive.
- At most two solver processes; latency decomposition uses sequential cases to
  avoid interpreting CPU contention as an algorithm change. No new dependency.
- Old labels, evaluation files, bundles, models and datasets remain intact.
- Record the result and unresolved release criteria in the report/PR. Objective
  promotion remains a separate evidence-based decision.

## Implementation evidence

- Canonical scoring: commit6e80e83; all78 stored HTTP plans replay consistently.
- Search: commit9866058; distinguish departure time from earliest visit time in
  hints; prune a pool only after a proven optimal remainder below its quality band.
- 237 related tests passed. The14 focused cases per version use the same budgets;
  q01 E4 savings/pool8 improves191.06→52.88s with no J decrease in this sample.
- Full follow-up: reports/objective_v1/notes/E4_FOLLOWUP_FIXES_20261203.md. WSL cache was
  reclaimed without closing Chrome/user apps. Focused HTTP pilot is8/8 complete;
  all24 plans pass hard gate/schema/score-consistency checks. E4q01diverse improves
  192.49→53.77s; q02 remains109.57s. Sonnet quota still blocks blind judging.
  No objective/default promotion.
