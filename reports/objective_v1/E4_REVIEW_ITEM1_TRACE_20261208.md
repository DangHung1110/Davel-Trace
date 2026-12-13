# PR62 item 1 — real drop/override trace

Base for this addendum: `61f93eb9fc4c3981cf36d4bdf52262e8718302c9` on
`fix/e4-review-followups`. Real HTTP evidence is new and separate from the
historical objective evaluations. No labels or old eval outputs were changed.

## Observed policy, before changing code

`REQUEST_FIRST_POLICY_20261203.md` predates commit
`4e00b4d76a77cf8227e87be00707fdb373cd0893` (05/12), which explicitly made
profile/template/unverified/unknown mandatory drops warnings instead of gate
failures. On current main, `prepare()` records only solver-retained IDs in
`requested_must_visit`; the old `requested_trip()` docstring incorrectly described
it as original intent before pruning. The addendum's claim that this list still
contains profile/template drops does not match the checked-out source.

Before this addendum, real Uvicorn q01 with `must_avoid=['beach']`, no override,
returned one nonempty plan: `passed=true`, HCS=1, `scores.gate=true`, drop warning,
beach absent, beach activity `no_verified_poi`. There was no `request_complete`
response field. With a real builder through both HTTP routes and an isolated
lifecycle DB, profile and template cases already returned one alternative on
PR62's HEAD; they failed the new regression test only because that field was
missing. No zero-options failure was reproduced on that HEAD.

## Scoped fix

Keep HCS/score-gate/acceptance behavior intact. `resolved_constraints.must_visit`
now explicitly comes from the solver-retained `trip.must_visit`, minus the
builder's unreachable `_dropped_must`, independently of the audit list. The
lifecycle continues to validate against those canonical retained IDs.

Track canonical original mandatory intent separately for coverage. Add
`request_complete`: the plan must pass, cover every reported activity and visit
every original mandatory place. A profile/template/verification/unreachable
drop retains its warning and makes this flag false. Original aliases resolve to
their canonical place; override fulfillment can therefore be complete. This
does not turn a missing dropped place into a new HCS failure or bypass any gate.

## Real HTTP after the fix

Actual Uvicorn on loopback, danang-v2 snapshot/PATM, E4 weights SHA
`5024eeeda634`, filter/pointer off, fixed offline weather. q01 gold, beach avoided
by profile, then explicitly overridden by its source name/merged alias. Direct
route requests balanced; lifecycle uses its production planner adapter and
profile enumeration, target_count=1. No mock builder, no modified solver budgets.
Persistence uses isolated SQLite; only the authenticated principal dependency is
supplied by the harness. This is not a PostgreSQL/authentication benchmark.

| HTTP path | Override | Returned | HCS | Plan / score gate | Product gate | request_complete | Warnings / POI |
|---|---|---:|---:|---|---|---|---|
| `/v1/itinerary` | no | 1 | 1 | pass / pass | n/a | false | drop warning, beach absent |
| lifecycle planning request | no | 1 | 1 | pass / pass | pass | false | drop warning, beach absent |
| `/v1/itinerary` | yes | 1 | 1 | pass / pass | n/a | true | insist warning, canonical beach present |
| lifecycle planning request | yes | 1 | 1 | pass / pass | pass | true | insist warning, canonical beach present |

Both dropped-by-profile and dropped-by-template integration cases also traverse
the actual ASGI HTTP routes, production lifecycle adapter, DB and real solver
using a small catalog fixture. Each returns one valid partial with its warning;
the tests do not replace the builder.

## Checks and provenance

- Regression first: two real-solver HTTP cases failed with missing
  `request_complete` before the fix, then passed.
- Affected pipeline/request-first/lifecycle plus real HTTP integration tests:
  **42 passed, 2 skipped**, one existing dependency warning.
- Related template/profile/pool/objective regression tests: **65 passed**,
  **7 subtests passed**, one existing dependency warning.
- The earlier full BE unit run on `61f93eb` was **1740 passed, 4 skipped,
  48 subtests passed**; it is not represented as a full-suite rerun after this
  addendum. All four new real HTTP requests passed; server stopped cleanly.
- `git diff --check` passed. No HCS/gate implementation or lifecycle acceptance
  rule was changed by this addendum.

New external evidence: `DATA/eval/e4_review_followups_20261208/`:
`addendum_before.py`, `addendum_before_q01_False.json`,
`addendum_real_http.py`, `addendum_real_http.log`, `addendum_http/` responses and
`summary.json`. `DATA=C:/Users/ADMIN/Documents/code/davel_distill_data`.
Summary SHA256 `e898725d90081a3c63b30a215d3e8f386a0d7437158d3d5bcc6cf5130ee32759`.
Tested working-tree `BE/app/services/plan_pipeline.py` byte SHA256
`4eeee949c892d4ae70d51751c3781b2cd6ccc40dab4c4d6b79b5bce7998be638`.
This is a file hash, not the teacher bundle fingerprint; the latter cannot be
computed on this main-based branch because the generator ships in a later PR.
