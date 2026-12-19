# Plan

1. Freeze 150 HTTP requests (60 G1 + same 60 G2 + 15 areas + 15 resume).
2. Copy original b0c94b2 label source, collector v2 and fixture to new data root.
3. Generate type/variant tasks inheriting the original base split and day mix.
4. Share schema-3 feature builder between export/runtime; carry structural type
   and effective day context explicitly, preserve schema-2 behavior.
5. Test fail-open and optional-context features, run BE/tests/unit, run one
   BelowNormal local solver smoke with 1500MB wait / 500MB hard guard.
6. Re-export existing labels without changing them; package immutable source
   hashes, split/leakage audit, private CPU notebook with clean resume support.
7. Private Kaggle DRY_RUN only; size shards to <=7h using measured throughput.

Source clarification: REPORT_POOL_PROBE.md explicitly samples 30 TRAIN (fit)
requests to measure collection cost, not held-out model performance. Retain all
v4 labels, report benchmark/test overlap zero and disclose the 30 training
diagnostic IDs separately. No user waiver is claimed. Claude reviews this audit
along with the prepared pool before authorizing any full label shard.
