# E4 follow-up: score semantics and focused search diagnosis

Runtime default remains v1; E4 weight files and the frozen Kaggle bundle/data are unchanged. No learned model is enabled. This report follows the historical full comparison in E4_V1_SHARED_DECISION_20261202.md; it does not overwrite that evidence.

**HTTP follow-up completed:** 8/8 requests passed HTTP/schema checks; all24 returned plans passed the hard gate and had consistent score gate/exclusion fields. The earlier RAM block below was resolved by reclaiming WSL cache, with Chrome and other user apps left running.

## Implemented and verified

- `6e80e83`: score_plan uses the validator passed verdict, preserving fail-closed fallback only for old records without that field. Real validator → response → scorer tests cover soft/strict failures and explicit false. Replaying all 78 saved HTTP plans gives 0 score-gate inconsistencies; the raw 38 inconsistent historical records remain unchanged.
- `9866058`: hint placement applies meal/wish/late-window lower bounds AFTER travel, instead of delaying departure until the window and then adding the leg. On real q01/savings the fixed seed changes from INFEASIBLE to feasible (the fixed-model audit solves OPTIMAL); seafood is 11:00–12:00. No weight, model constraint, candidate cap or configured work budget was changed.
- Pool enumeration stops only when an OPTIMAL remaining solve is strictly below the original quality floor. Later nogoods only shrink the feasible region, proving no later in-band set can exist. FEASIBLE/UNKNOWN or an optimum at the boundary cannot trigger this stop. Tests cover positive/negative scores and the existing numerical tolerance.
- 237 distinct related tests passed (129 optimizer/pool/windows/transfer/scorer/repair/multiday; 90 objective/features/pipeline; 18 order-mode/timing), with 43 subtests in the first suite. Helpers compile. No new dependency.

## Focused sequential measurement

One fresh solver worker per case, arms sequential, hash seed 0, fixed weather, cap40, det5 (existing search scale and pool-step budgets), optional models off. Same 7 case/profile/pool combinations per arm before and after. This is a targeted diagnosis, not a replacement for the 289-request paired comparison. Source/HEAD/weight hashes and all traces are retained.

| Arm | Request | Profile | Pool | Before s | After s | Same plan | J delta within arm |
|---|---|---|---:|---:|---:|---|---:|
| v1 | q06 | savings | 1 | 26.03 | 27.87 | True | 0.000000 |
| v1 | q25 | balanced | 1 | 28.86 | 31.27 | True | 0.000000 |
| v1 | gv2-000295 | balanced | 1 | 27.32 | 29.32 | True | 0.000000 |
| v1 | q01 | savings | 8 | 50.99 | 52.21 | True | 0.000000 |
| v1 | q01 | balanced | 1 | 5.34 | 5.74 | True | 0.000000 |
| v1 | q01 | experience | 1 | 3.10 | 3.29 | True | 0.000000 |
| v1 | q02 | savings | 8 | 68.86 | 79.78 | False | 0.000000 |
| e4 | q06 | savings | 1 | 25.87 | 27.99 | True | 0.000000 |
| e4 | q25 | balanced | 1 | 37.25 | 37.61 | True | 0.000000 |
| e4 | gv2-000295 | balanced | 1 | 31.02 | 29.78 | True | 0.000000 |
| e4 | q01 | savings | 8 | 191.06 | 52.88 | False | 0.157435 |
| e4 | q01 | balanced | 1 | 3.94 | 3.58 | True | 0.000000 |
| e4 | q01 | experience | 1 | 3.23 | 2.92 | True | 0.000000 |
| e4 | q02 | savings | 8 | 108.87 | 104.42 | True | 0.000000 |

All 14 before/after plans pass the rechecked hard gate. Native J is compared ONLY within the same arm/profile/pool; never compare v1 J with E4 J. Root-plan J in pool mode is not the complete API/MMR selection. On these cases, none of those J values decreased. This is not a general guarantee about a search heuristic on unseen requests.

E4 q01/savings/pool8: 191.06 → 52.88 s (about 72% lower), CP calls 19 → 10, observed deterministic work 28.915 → 10.700, UNKNOWN calls 5 → 0. The same configured per-call budgets are retained; the reduction comes from avoiding rejected hints/rescues and redundant solves. q02 remains slow: 108.87 → 104.42 s, 16 CP calls both times, work 20.024 → 20.049. V1 wall times in this sequential run are slightly higher despite some eliminated work; do not claim a universal speed-up from this small sample.

## Quality regression diagnosis

- q06/savings: both arms reach rung2 without either wish enforced. In the original capped, normal-hour model, beach alone is feasible and seafood alone is proven infeasible. Seafood candidates have 60-minute visits and service windows 11:00–13:30 / 17:30–20:30; the request is 13:00–18:00. The ladder also tries the combined wishes with relaxed sensible-hour stubs, then drops the wish groups together. V1 happens to pick a beach afterward; E4 does not. The hint fix leaves these outputs unchanged. Individual/subset wish preservation is a separate relaxation-policy decision; do not widen sourced opening hours or call this fixed.
- q25: scoring both saved schedules with the same actual E4 pool/spec gives J(v1 plan)=2.305708 versus J(E4 plan)=3.710623. E4 prefers its detour: less wait contributes +2.166 and value +0.98, versus extra ride -1.677, plus other smaller terms. This is an objective trade-off, including the existing must-visit leg exemption, not evidence of a solver feasibility bug. The fix leaves 105 ride minutes unchanged.
- gv2-000295: the same E4 cross-score gives -43.283426 for the v1 schedule versus -96.895737 for the E4 schedule. The missing dinner costs -100, partly offset by eliminating repeat-cap excess (+50). The E4 solver returns FEASIBLE at its work limit without a completed greedy seed; this is a search-quality gap, not an objective preference for skipping dinner. The implemented hint-window fix does not change this case. A better feasible seed/search strategy still needs its own measured experiment.

## HTTP pilot and remaining release criteria

Focused pilot requests: standard q01/q06, diverse q01/q02, each arm. First readiness attempt returned503 because Docker was off; Docker Desktop and the project PostgreSQL were then started without volume deletion. Two v1 standard requests completed before Windows free memory fell below0.5GB; the test server was stopped and the interrupted request was not written as a result. Both environmental-failure summaries remain intact.

The user then authorized freeing memory while preserving Chrome. A Linux `sync` and page-cache reclaim in docker-desktop reduced guest buff/cache from2640MB to442MB; WSL working set fell from about3838MB to1714MB and host free RAM rose from442MB to2387MB. No Chrome or other user application was closed; no WSL distribution was terminated and no persistent resource settings or volumes were changed. Resuming the helper skipped the2 saved records and completed the remaining6. Host free RAM was about2097MB afterward; the test Uvicorn processes exited normally.

| Arm | Mode | ID | Pre-fix HTTP s | Post-fix HTTP s |
|---|---|---|---:|---:|
| v1 | standard | q01 | 30.39 | 31.58 |
| v1 | standard | q06 | 29.68 | 31.63 |
| v1 | diverse | q01 | 60.74 | 56.55 |
| v1 | diverse | q02 | 83.30 | 83.37 |
| E4 | standard | q01 | 80.72 | 23.36 |
| E4 | standard | q06 | 36.62 | 37.15 |
| E4 | diverse | q01 | 192.49 | 53.77 |
| E4 | diverse | q02 | 114.99 | 109.57 |

All8 requests returned HTTP200 and matching schemas, all24 plans passed the canonical gate, and there were0 score-gate/exclusion inconsistencies (`completed_audit.json`). These are single-case wall measurements, with resource conditions varying across runs; not an SLA or full-distribution latency benchmark. The separate sequential CP traces establish the avoided work at q01. q02 remains slow.

Keep E4 promotion on hold. q25 and gv2-000295 remain, q06 wish loss remains, q02 remains slow, and Sonnet judging is still blocked by weekly subscription quota (reported reset Dec4 19:00 Asia/Ho_Chi_Minh). No new judge calls or substitute labels. The old219-pair blind set measures the old source: because hints can change plans, a release verdict for this new source requires fresh paired outputs and appropriately rendered blind sheets after the code is frozen, rather than silently attributing old labels to new plans.

Kaggle keeps running its original frozen ZIP; these local source changes do not modify it. New local generator runs have a new source fingerprint and must not resume/mix into the old dataset by bypassing provenance checks. Preserve current E4 data; validate its generation version and quality before official filter/pointer training. Existing pointer train/runtime parity limitations are unchanged.

Raw folders under DATA/eval: `e4_followup_profile_20261203`, `e4_followup_profile_fixed_20261203`, `e4_followup_api_fixed_20261203`. Baseline HEAD6e80e83; fixed HEAD9866058. `comparison.json` records the paired measurements; per-case JSONL traces and hint/cross-score/wish probes retain the evidence.

Command used to complete the focused HTTP pilot (all8 records are now saved; no rerun needed). The helper checks source/case provenance, preserves summaries/logs and exits nonzero on readiness/request failures:

```powershell
python reports/objective_v1/scripts/eval_objective_api_decision.py --out C:/Users/ADMIN/Documents/code/davel_distill_data/eval/e4_followup_api_fixed_20261203 --standard-ids q01 q06 --diverse-ids q01 q02
```

If planner source changes again, use a new output folder. Re-check Docker/PostgreSQL readiness and memory headroom before another heavy experiment. No full289-request rerun or judge calls were made during this completion.
