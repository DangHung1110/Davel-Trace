# Plan, checklist and tasks

- Add nonnegative meal-keep parsing and reserve eligible restaurant score-tail.
- Keep the pre-reservation guard count and fill S0 from remaining candidates.
- Unit checks: top3 outside S0, same m, zero behavior, <=3 all kept, guard boundary.
- Run required real-snapshot spending integration without editing it.
- Run whole BE unit suite plus PaS tests. Reproduce unrelated failures on origin/main;
  report them separately and do not fix them.
- Commit locally with required attribution; no push or PR.
- Freeze new115 requests, seed20261219, exclude train/val and every previous eval.
- Sequential one-server A-off/V5M-default HTTP, guarded RAM1500/500, no auto restart.
- Count canonical restaurant visits per plan/day and effective full-day window;
  separately disclose missing plans and compare the three named R12 failures.
- Latency is only informational because the user is gaming; quality/count gates matter.

Read-only design check: meal reservation changes S0 membership only; guard38,
objective, target budgets and protected POIs use the existing paths.
