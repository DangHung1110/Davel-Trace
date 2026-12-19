# Tasks and gates

- [x] Fresh test freeze and zero benchmark/test overlap audit.
- [x] New typed/variant task pool and inherited base splits.
- [x] Schema 3 + schema 2 runtime, fail-open unit coverage.
- [x] Original solver hash audit, 12-task smoke, exact feature parity.
- [x] Existing-label schema-3 re-export and exclusion/status accounting.
- [x] Private dataset + Kaggle DRY_RUN, throughput and shard estimates.
- [x] Prepare PAS V5 POOL READY report; wait for Claude before shard execution.
- [ ] Claude OK received; full label shards remain forbidden before this gate.

Read-only analysis: source documentation classifies the 30 overlapping probe
IDs as TRAIN collection-cost diagnostics; these are disclosed separately from
held-out eval/test sets. See validation.md. A-D implementation converged; Part E
is intentionally not started. Cross-platform J/stops differences are retained
for Claude review, without inventing a cause or adjusting solver budgets.
