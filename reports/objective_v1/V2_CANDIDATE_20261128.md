# v2-candidate A/B evaluation

## Bradley–Terry evidence

Batch 1 + batch 2 yielded 313 consistent Sonnet pairs; frozen split 188/65/60 (train/validation/test; 27 test request IDs). Variant (b), with additive wait, used lambda=1.0 and scored 71.7% test accuracy vs v1 51.7% (+20.0 points, request-bootstrap 95% CI [+3.5, +36.4]); log loss 0.571 vs 0.684.

Learned coefficients: w_wait=0.0228007, tau=0.039016, w_state=0.236149, repeat_scale=0.350050, pace_scale=0.728364, zeta=0.106393, gamma=0.156520. Only these seven keys differ from v1; default remains v1.

Idle encoding: for each selected inter-stop arc, idle=max(0, next_start - previous_end - ride - 12 minutes); after lunch, the allowed gap is raised to rest_minutes when larger. The model minimizes this exact slack only when w_wait > 0. No first-stop or last-stop idle is charged.

Judging result: TODO (blind sheets rendered, not judged).

| Suite | n | Variant | Idle min/day | Ride min/day | Stops/day | Dinner | Duplicates S/U/M/D | Restaurants/day | Gate pass | Elapsed median/p95 s |
|---|---:|---|---:|---:|---:|---:|---|---:|---:|---:|
| heldout | 40 | v1 | 12.6 | 39.0 | 5.67 | 100.0% (9) | 0.00/0.00/0.00/0.00 | 0.93 | 100.0% | 19.50/28.57 |
| heldout | 40 | v2_candidate | 0.0 | 30.6 | 5.80 | 88.9% (9) | 0.03/0.00/0.00/0.00 | 0.93 | 100.0% | 16.55/36.72 |
| gold | 30 | v1 | 5.7 | 33.4 | 5.00 | n/a | 0.00/0.00/0.00/0.00 | 0.87 | 100.0% | 12.77/32.01 |
| gold | 30 | v2_candidate | 3.5 | 31.7 | 5.20 | n/a | 0.00/0.00/0.00/0.00 | 0.90 | 100.0% | 10.87/28.99 |
| savings | 30 | v1 | 40.0 | 35.0 | 6.00 | 87.5% (8) | 0.00/0.00/0.00/0.00 | 0.93 | 100.0% | 17.05/32.54 |
| savings | 30 | v2_candidate | 0.0 | 34.2 | 5.93 | 75.0% (8) | 0.00/0.00/0.00/0.00 | 0.93 | 100.0% | 22.14/29.43 |
| experience | 30 | v1 | 10.9 | 50.9 | 5.17 | 87.5% (8) | 0.00/0.00/0.00/0.00 | 0.97 | 100.0% | 19.96/29.68 |
| experience | 30 | v2_candidate | 0.0 | 36.8 | 4.87 | 87.5% (8) | 0.00/0.00/0.00/0.00 | 0.90 | 100.0% | 15.99/30.46 |

## Three largest plan differences per suite

- **heldout:** gv2-000272 (stops 10, timing delta 485 min), gv2-000028 (stops 8, timing delta 48 min), gv2-000075 (stops 8, timing delta 0 min)
- **gold:** q11 (stops 9, timing delta 80 min), q28 (stops 9, timing delta 0 min), q22 (stops 8, timing delta 0 min)
- **savings:** gv2-000055 (stops 10, timing delta 648 min), gv2-000120 (stops 10, timing delta 0 min), gv2-000181 (stops 9, timing delta 1544 min)
- **experience:** gv2-000093 (stops 12, timing delta 553 min), gv2-000028 (stops 9, timing delta 0 min), gv2-000091 (stops 7, timing delta 1435 min)

Blind judge pairs: 39 (heldout + gold requests with differing plans).
Judge folder: `C:\Users\ADMIN\Documents\code\davel_distill_data\objective_learning\ab_v2cand_20261128\judge`.
Elapsed time is eval worker wall time for retrieval/ranking/planning, not solver-only CPU time.
