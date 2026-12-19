# Small candidate pool guard

R12 source: `.claude_tasks/CODEX_TASK_PAS_V5_R12_SMALL_POOL_20261218.md`.
Opt-in PaS must keep the plain search region and normal budget when fewer
than 38 non-protected candidates are eligible. The default comes from the
training distribution (5th percentile 38), and is frozen before evaluation.
An environment override is supported; default PaS remains off.
The event exposes `reason=small_pool`, eligible count and threshold.
Models, API/DB contracts and all old experiment outputs stay unchanged.
