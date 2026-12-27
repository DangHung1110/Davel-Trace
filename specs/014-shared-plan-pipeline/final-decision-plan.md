# Proposed final v1/E4 decision plan

Status: request-first policy approved in conversation; objective activation and
another bulk comparison remain pending. See request-first-policy.md for this delta.
Source: objective-followup.md and reports/objective_v1/notes/E4_FOLLOWUP_FIXES_20261203.md.
The user asked how to handle the remaining three parts. Keep the current E4 weight
files and frozen Kaggle artifacts unchanged during mechanical/search corrections.
Use the project's spec directory; unrelated tasks/ work must remain untouched.

## Decisions recorded 05/12/2026 (user)

**Latency gates.** Measure on one fixed set (30 gold + 10 held-out), through the
real API, sequential, on the same machine. p95 is over requests, not solver calls.

| Gate | standard p95 | diverse p95 | slowest request |
|---|---|---|---|
| Release (required before E4 becomes the default) | ≤ 40 s | ≤ 90 s | ≤ 120 s |
| After pointer | ≤ 20 s | ≤ 45 s | ≤ 60 s, aim ≤ 30 s |

**Must-visit policy.** A must-visit dropped by the profile (allergy, must_avoid,
accessibility) or by the day template, an unverified place, or an unknown name is
a warning; the plan stays valid. A traveller who insists sends the place in
`must_visit_override`: it is planned despite the profile warning, and the plan
repeats the warning. A must-visit that was handed to the solver and is missing
from the plan still fails the gate (request-first).

**Teacher data.** The Kaggle run on the shared_prepare_v1 bundle is stopped. The
teacher data is regenerated once, after the candidate in Part 1 is frozen.

**PRs.** PR #58 is split into three stacked PRs into `main`: planner runtime,
evaluation evidence, ML training. `dev` follows later.

## Part 1: Freeze a reviewable candidate

- [x] q06: preserve usable wish candidates so all three profiles meet the feasible
  beach+seafood request; preserve feasible wishes when another wish cannot fit.
  Check actual capped POI windows/durations before diagnosing unavailability;
  distinguish UNKNOWN from proven infeasibility. Use bounded subset/partial-wish
  trials only as needed, with deterministic handling and explicit warnings.
  Acceptance: beach survives the q06 seafood conflict, strict constraints and
  sourced opening hours remain unchanged, added solve cost is measured.
  Completed in request-first-policy.md; all three profiles fulfill both activities
  on v1 and E4. See REQUEST_FIRST_POLICY_20261203.md for the six-request API pilot.
- [ ] gv2-000295: build/repair a feasible initial route serving applicable main
  meals and mandatory visits before adding optional stops. Do not blindly increase
  the solver budget or turn all meal preferences into hard constraints.
  Acceptance: a model-feasible seed is demonstrated on the recorded case, resulting
  schedule/meal coverage/J and runtime are compared with the current candidate;
  focused scorer, optimizer, profile, pool, repair and order tests pass.
- [ ] q02 diverse: profile remaining pool calls and avoid redundant computation.
  Acceptance: report pool cardinality, quality band, work budget and wall latency;
  a reduced budget/pool must be a separately disclosed trade-off, not labelled a
  quality-preserving speed-up. No unproven early stop.
- [ ] q25: keep it as an explicit objective trade-off for blind assessment.
  It is not a feasibility bug. Do not retune weights merely to force this case
  through; a weight revision, if supported by labels, becomes a separately versioned
  candidate and requires fresh evaluation rather than replacing old results.

Dependencies: q06/search corrections precede the final candidate freeze. Each
correction needs a focused regression test and before/after trace. Checkpoint:
review the diff and effects, record accepted limitations, then freeze source,
weights, dependencies, solver settings and the latency acceptance rule.

## Part 2: Full paired evaluation on the frozen candidate

- [ ] Keep the historical 259 held-out +30 gold as regression evidence; report
  calibration/diagnostic IDs separately. The main quality claim must use requests
  not selected to tune the candidate. Freeze any additional validation IDs before
  observing candidate outcomes; do not claim reused historical data is untouched.
- [ ] Run v1 and E4 with identical prepared requests, weather, candidate caps and
  search limits; at most2 solver processes, append-only new output directories.
- [ ] Compare all-request feasibility and hard gates first, then paired meal,
  repetition, ride and user-wish coverage, plus API standard/diverse latency.
  Preserve failures/no-plans and inspect every material regression.

Acceptance: source/input hashes verified, complete paired output with named
regressions, correct denominators and latency under the predeclared product budget.
Do not select an objective from its own native J or a favourable small pilot.

## Part 3: Fresh blind judging and the release decision

- [ ] Render the differing plans of this exact frozen version, two swapped
  independent passes, separate keys, no objective/model identifiers or native J.
- [ ] Use the fixed Sonnet subscription judge when quota permits; retain actual
  model provenance and every attempt, report ties/inconsistency and missing labels.
  Old219-pair sheets remain old-source evidence, not certification of new plans.
- [ ] Combine rule measurements, latency and blind judgments into one decision:
  promote E4 only if the predeclared conditions are met; otherwise retain v1 and
  state the unmet conditions. Record the exact release/configuration version.

Dependency: final frozen outputs from Part2. No Kaggle data deletion, relabelling,
official learned-model activation or runtime-default switch is implicit in this
discussion plan. Teacher provenance must remain explicit for whichever target is
eventually selected.
