# PaS v5 input coverage

Train an opt-in candidate scorer on savings, balanced and experience requests,
including GPS, resume and areas. Freeze a fresh HTTP test set before collecting
labels; never choose model parameters on this set. Preserve API defaults,
objective and constraints. Schema 2 models remain supported; schema 3 adds
structural plan type and removes ranks of absent optional context.

Acceptance: 12 local tasks spanning 3 types × 4 variants, multi-day coverage,
export/runtime difference exactly zero, unit suite passes, private Kaggle
DRY_RUN succeeds. Report truthful overlap counts and missing/infeasible tasks.
Do not launch label shards until Claude explicitly approves the prepared pool.
