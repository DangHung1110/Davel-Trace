# Spec delta: request-first planner options — V1

Status: implemented and verified; objective activation remains separate.
Inherits the shared-pipeline spec and objective-followup constraints.

## Objective and approved behavior

The user approved prioritizing explicitly requested activities over the savings,
balanced and experience objectives. Each profile optimizes within the same requested
goals. Protect usable candidates before the cap, seek complete schedules first,
and disclose partial outcomes when complete schedules cannot be found. A full
option must not be sacrificed merely to reach three different options.

## Scope

1. Reserve wish candidates that can fit the actual trip horizon, visit duration
   and optional requested start window. Prefer normal sensible hours, retain
   opening-hour-only alternatives when needed. Keep hard safety/budget/opening
   constraints; a cheap but unusable wish candidate must not displace a usable one.
2. Standard and diverse API selection prefer full, gate-passing request coverage.
   When full options exist, do not return partial ones or use them in diversity
   replacements. Return fewer options if only fewer valid distinct choices exist.
   When all options are partial, retain explicit activity_match/warnings and do
   not claim their unmet goals were proved impossible after UNKNOWN searches.
3. The shared pipeline must not certify a whole trip as passing when a requested
   mandatory place was filtered/waived and is still absent. Preserve existing
   place alias resolution and hard filters; audit the final whole-trip schedule,
   including pool members, so multiday fulfillment on another day remains valid.

## Acceptance and verification

- A fixture with cheap seafood candidates that cannot fit the horizon and a usable
  lower-ranked seafood choice preserves the latter under the cap. Original source
  hours and caller-owned group dictionaries are unchanged.
- Real q06, 13:00–18:00 /5M VND /beach+seafood: savings, balanced and experience
  all meet both goals with v1 and E4, using unchanged weights and existing budgets.
- Selection fixtures cover standard/diverse/refill paths: a full option cannot be
  replaced by a partial one; genuinely unavailable wishes remain explicit. Strict
  mandatory failures and UNKNOWN search outcomes are reported honestly.
- Focused regressions and related activity, pool, hard-filter, multiday, pipeline,
  objective/order and repair tests pass. Measure API latency and option counts.

## Plan / tasks

- [x] T1: usable wish reservations (profiles.py + fixture tests).
- [x] T2: full-coverage option selection and truthful partial/pool warnings
  (profiles.py, itinerary.py, pool.py as needed + tests).
- [x] T3: final mandatory audit in shared pipeline + tests, preserving aliases and
  final multiday validation.
- [x] Checkpoint: related tests, real q06 on all profiles/arms, focused HTTP pilot.
- [x] Record provenance, measured trade-offs and any remaining limitations; update PR.

Evidence: `reports/objective_v1/notes/REQUEST_FIRST_POLICY_20261203.md`: 264 related
tests passed; six real HTTP requests returned 18 gate-passing, request-complete
plans. Both arms retain all three profiles on q06 standard and diverse. This
focused regression check does not decide the objective default or a general SLA.

Commands: focused `python -m pytest BE/tests/unit/test_activity_requirements.py
BE/tests/unit/test_pool_diverse.py BE/tests/unit/test_plan_pipeline.py -q`; extend
to related suites after changes. Use new diagnostic/API output directories.

## Boundaries and deferred work

No E4 coefficient/default change, new dependency, paid API, Kaggle artifact/data
overwrite, learned-model activation or automatic merge. Keep at most two solver
processes and enough RAM; preserve Chrome when reclaiming WSL cache. Standalone
teacher/evaluation uses the same shared source; source fingerprints must reject
mixing this version into old generated data.

This change does not promise global feasibility from a finite candidate pool or
search budget. Broad objective comparison, new blind sheets, independent request
validation, q25 weight trade-offs and gv2-000295 seed improvements remain separate
from this request-first implementation.
