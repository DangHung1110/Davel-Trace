# v2_candidate_b: objective A/B evaluation

Candidate weights use the b1b2 Sonnet Bradley–Terry ablation (b): w_wait=0.022800713704229123 and tau=0.03901595303984805; all other objective coefficients remain at v1. This isolates lower riding and idle costs after the prior blind A/B (16 v1 wins, 13 candidate wins, 10 tie/inconsistent). The post-lunch rest allowance remains unchanged; a non-booked lunch or dinner starting at its window opening waives at most 30 minutes of idle. Longer gaps still cost w_wait per minute.

| Suite | Variant | n | Idle min/day | Gaps >60/day | Ride min/day | Stops/day | Pace-1 break min | Museums/day | Cafés/day | Dinner coverage | Duplicates/day | Gate pass | Median solve s |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| heldout | v1 | 40 | 12.6 | 0.07 | 39.0 | 5.67 | 36.0 (10) | 0.55 | 0.40 | 100.0% (9) | 0.00 | 100.0% | 18.53 |
| heldout | v2_candidate_b | 40 | 0.5 | 0.00 | 30.2 | 5.55 | 36.0 (10) | 0.60 | 0.45 | 88.9% (9) | 0.03 | 100.0% | 9.20 |
| gold | v1 | 30 | 5.7 | 0.00 | 33.4 | 5.00 | 42.0 (10) | 0.70 | 0.30 | n/a | 0.00 | 100.0% | 12.28 |
| gold | v2_candidate_b | 30 | 0.5 | 0.00 | 31.3 | 4.93 | 42.0 (10) | 0.70 | 0.33 | n/a | 0.03 | 100.0% | 8.48 |
| savings | v1 | 30 | 37.6 | 0.20 | 35.0 | 6.00 | 30.0 (6) | 0.30 | 0.23 | 87.5% (8) | 0.00 | 100.0% | 16.32 |
| savings | v2_candidate_b | 30 | 0.0 | 0.00 | 34.3 | 5.93 | 30.0 (6) | 0.30 | 0.30 | 87.5% (8) | 0.00 | 100.0% | 20.86 |
| experience | v1 | 30 | 8.5 | 0.07 | 50.9 | 5.17 | 30.0 (6) | 0.53 | 0.57 | 87.5% (8) | 0.00 | 100.0% | 19.46 |
| experience | v2_candidate_b | 30 | 0.0 | 0.00 | 36.8 | 4.83 | 30.0 (6) | 0.57 | 0.50 | 87.5% (8) | 0.00 | 100.0% | 15.38 |

Pace-1 break is the mean displayed rest-block duration for pace-1 requests. Elapsed time is retrieval/ranking/planning worker wall time, not solver-only CPU time.

Batch3 kept 63 of 80 requests; pairs per frozen split: {'train': 35, 'validation': 15, 'test': 13}.

Blind held-out + gold pairs: 38.
Judge folder: `C:\Users\ADMIN\Documents\code\davel_distill_data\objective_learning\ab_v2candb_cap_20261128\judge`. Judging TODO; sheets were not submitted.
