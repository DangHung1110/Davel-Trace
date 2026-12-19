# Validation and convergence

PaS unit suite: 44 passed, including protected-candidate 37/38 boundaries,
normal versus reduced budgets, explicit override, invalid override fail-open,
and unchanged off behavior. Existing tiny model/budget fixtures explicitly
disable the guard to keep testing their original scoring and budget contracts.
No model, API/DB contract, default-off switch or solver budget implementation changed.

Code scope converged. HTTP recheck and fresh benchmark are external experiment
tasks; their gates, hashes and results live under `E:/davel_pas_v5_20261216/http_r12/`.
The threshold remains 38 regardless of those results. No push or PR authorized.
