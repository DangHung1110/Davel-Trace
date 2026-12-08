# Request-first planner policy — 03/12/2026

The q06 regression is fixed on both objectives: savings, balanced and experience
now fulfill the requested beach and seafood activities. The API prefers complete
options before optimizing profile preference or diversity. This completes the
approved request-first delta, not the final v1/E4 release decision.

## Cause and changes

q06 requests 13:00–18:00 and beach + seafood. The old savings cap kept six seafood
restaurants whose 60-minute visits could not fit their service windows inside
that horizon. A usable lower-ranked restaurant was excluded. Failure of the
combined wishes then relaxed both goals; E4 also dropped the beach.

- `2397b96`: reserve candidates whose full visit fits the actual trip/start window
  and source opening hours. Prefer sensible hours, with the existing opening-hour
  fallback when needed. No opening-hour or hard-safety constraint was widened.
- `a6faadd`: standard/diverse selection and diversity replacement preserve complete
  request coverage. If complete distinct choices are scarce, return fewer with a
  warning. This fewer-options policy is scoped to explicit activities/must-visits;
  existing no-goal behavior remains covered by regression tests. When all options
  are partial, prefer the largest fulfilled activity count and disclose omissions.
- UNKNOWN search results are described as unproven within the search budget.
  Root and pool plans receive truthful activity warnings.
- Shared preparation retains original mandatory intent for the final whole-trip
  audit, including pool members and places removed by safety/availability pruning.
  Missing mandatory places fail HCS and the score gate. Alias resolution and
  fulfillment on a later day remain valid; unsafe places stay out of the solver.
- Teacher/evaluator rechecks use that same original intent. Teacher rows record
  `activity_match` and `request_complete`. Pipeline version is now
  `shared_prepare_v2_request_first`.

The reservation is a necessary temporal check, not a proof that all candidates can
be jointly scheduled. Finite pools/search budgets can still miss feasible plans.

## Verification

**264 related unit tests passed**, plus 43 subtests, with one existing deprecation
warning. Coverage includes real API selection with mocked builders, diversity
replacement/refill, partial/UNKNOWN warnings, mandatory aliases/pruning/multiday,
teacher/evaluator auditing, candidate windows, optimizer, pool, repair, objectives,
order handling and learned-filter regressions. No solver-backed E2E was run in
parallel with the HTTP pilot.

A preliminary sequential q06 savings diagnostic with only the cap fix also met
both activities on v1 (24.34 s) and E4 (29.11 s), gate passing, rung 0. It is not a
paired latency benchmark of the final source.

Final pilot: real Uvicorn + existing PostgreSQL, fixed 30°C/zero rain, HYBRID,
40 candidates, learned filter/pointer off, unchanged objective weights and work
budgets. v1 then E4, one server at a time. Runtime HEAD `a6faadd`; manifest source
fingerprint `3641a8226ee00ddbd1c2e4827757c1192c8b8dbe68ba50c0d4bd1d4781456ade`.

| Request | v1 seconds | E4 seconds | Plans per arm | Activity coverage |
|---|---:|---:|---:|---|
| q01 standard | 30.3840 | 22.8297 | 3 | All requested activities met |
| q06 standard | 25.8136 | 31.0873 | 3 | Beach + seafood on all profiles |
| q06 diverse | 92.0184 | 101.4132 | 3 | Beach + seafood on every choice |

All **6/6 requests HTTP 200**, response-schema comparison passed, **18/18 plans**
passed the hard gate and matched recomputed canonical scores. Every plan has two
activity matches and both are `met`. Standard responses retain savings, balanced
and experience; diverse q06 returns savings, experience and balanced. All six
responses satisfy the configured pairwise diversity check (maximum similarity
0.5 on q01 and 0.3333 on q06). No padding with partial plans was needed here.
q01 also exercises the canonicalized mandatory-place path. Synthetic tests cover
missing/unresolved mandatory places and cases returning fewer complete choices.

Compared with the earlier post-hint-fix q06 standard pilot, observed v1 latency
is 31.63→25.81 s and E4 is 37.15→31.09 s. These are small sequential observations,
not evidence of a general speed gain. No prior q06 diverse baseline was measured;
92–101 s remains a material latency limitation. Do not extrapolate six requests
to all requests or cross-machine determinism.

## Artifacts and release boundaries

Raw outputs are external and append-only under
`C:/Users/ADMIN/Documents/code/davel_distill_data/eval/`:

- `request_first_cap_q06_20261203/`: preliminary cap-only diagnostics.
- `request_first_api_20261203/`: manifest, frozen helper, six JSONL HTTP responses,
  sanitized server logs, completion summary and post-run audit. No output rows
  were rewritten. Both temporary Uvicorn processes exited normally.

PR #58 remains draft, with **v1 default and learned models off**. q25's objective
trade-off, gv2-000295's dinner/search gap and q02 diverse latency remain separate.
No new bulk comparison or judge call was started. Final E4 activation still needs
a frozen candidate, fresh paired outputs and appropriate independent blind
judging. The old 219-pair blind set describes an older source.

The existing Kaggle ZIP/teacher data were preserved. The local generator source
and pipeline version have changed: never bypass the fingerprint guard to append
this source into the old dataset. No relabeling, retraining or model activation is
implied. No new dependency, API/DB schema, default objective or E4 coefficient
change was introduced.
