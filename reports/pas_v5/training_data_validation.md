# A-D validation

Data root: `C:/Users/ADMIN/Documents/code/davel_distill_data/kaggle/pas_v5_20261216`.
Report: `REPORT_PAS_V5_POOL_READY.md`; metrics: `METRICS_PAS_V5_POOL_READY.json`.

- Freeze: 150 requests / 90 new bases, seed 2026121605; no test solves.
- Pool: 10,600 new typed/variant tasks / 4,557 bases, inherited fit/val splits.
- Retain all 7,481 v4 labels. Independent benchmark/test overlap zero; explicitly
  disclose 30 TRAIN cost-probe IDs, supported by original REPORT_POOL_PROBE.md.
- Source audit: 157 Python files match v4 archive except parity hint adapter;
  seven solver/pipeline files, API router and v1 weights match Git b0c94b2 after
  CRLF normalization. Source-code changes in this worktree only carry inputs.
- Full BE unit suite: 1774 passed, 4 skipped, 48 subtests passed (1217.83 s).
  Final schema/runtime/budget checks: 36 passed. `git diff --check` passes.
- Local smoke: 12/12, errors=0, no-plan=0, feature max_abs_diff=0.0; 1/2 days;
  all 3 types × 4 variants. One BelowNormal solver, hard500/wait1500 guard.
- Authoritative v4 export: v4_schema3_day_context_r2, 8669 groups / 351281 rows;
  labels/context weights/offsets/splits equal v4. 2387 groups use corrected day
  context; initial append-only export is superseded and kept for audit.
- Kaggle private CPU dry version2: 12/12, errors=0, 199 input SHA checks,
  512.355 s / 12 = 42.696 s/task. Version1 failed input discovery before solving;
  version2 supports Kaggle's unpacked dataset and verifies every input file.
- Cross-platform differences: 9/36 seed J, 7/12 seed0 timed-stop outputs,
  one selected model signature. No wall-before-det among 84 recorded search
  calls per platform. Cause unknown; keep raw pairs and do not change budgets.
- Measured plan: 19 shards, <=558 tasks each, conservative <=6.618 h/shard;
  MAX_HOURS=11, at most 5 concurrent sessions, four waves ~26.47 h.
- Ready notebook retains DRY_RUN=True and CLAUDE_OK_FOR_SHARDS=False. Zero full
  shards launched; no model training or new HTTP solves; no push/PR.

Convergence: A-D complete for review. Part E is blocked on explicit Claude OK.
