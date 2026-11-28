# v2_candidate_b: objective A/B evaluation

Candidate weights use the b1b2 Sonnet Bradley–Terry ablation (b): w_wait=0.022800713704229123 and tau=0.03901595303984805; all other objective coefficients remain at v1. This isolates lower riding and idle costs after the prior blind A/B (16 v1 wins, 13 candidate wins, 10 tie/inconsistent). Rest allowance after lunch and a main meal at its window opening are now excluded from idle; unexpected gaps still cost w_wait per minute.

| Suite | Variant | n | Idle min/day | Ride min/day | Stops/day | Pace-1 break min | Museums/day | Cafés/day | Dinner coverage | Duplicates/day | Gate pass | Median solve s |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| heldout | v1 | 40 | 12.6 | 39.0 | 5.67 | 36.0 (10) | 0.55 | 0.40 | 100.0% (9) | 0.00 | 100.0% | 24.00 |
| heldout | v2_candidate_b | 40 | 0.1 | 31.7 | 5.50 | 36.0 (10) | 0.57 | 0.47 | 88.9% (9) | 0.03 | 100.0% | 15.89 |
| gold | v1 | 30 | 5.7 | 33.4 | 5.00 | 42.0 (10) | 0.70 | 0.30 | n/a | 0.00 | 100.0% | 17.12 |
| gold | v2_candidate_b | 30 | 0.0 | 29.3 | 4.90 | 42.0 (10) | 0.77 | 0.30 | n/a | 0.00 | 100.0% | 11.21 |
| savings | v1 | 30 | 36.5 | 35.0 | 6.00 | 30.0 (6) | 0.30 | 0.23 | 87.5% (8) | 0.00 | 100.0% | 19.74 |
| savings | v2_candidate_b | 30 | 0.6 | 33.4 | 5.90 | 30.0 (6) | 0.33 | 0.27 | 87.5% (8) | 0.00 | 100.0% | 26.35 |
| experience | v1 | 30 | 7.3 | 50.9 | 5.17 | 30.0 (6) | 0.53 | 0.57 | 87.5% (8) | 0.00 | 100.0% | 24.29 |
| experience | v2_candidate_b | 30 | 0.0 | 37.1 | 4.83 | 30.0 (6) | 0.53 | 0.50 | 87.5% (8) | 0.00 | 100.0% | 20.73 |

Batch3 kept 63 of 80 requests; pairs per frozen split: {'train': 35, 'validation': 15, 'test': 13}.

Blind held-out + gold pairs: 39.
Judge folder: `C:\Users\ADMIN\Documents\code\davel_distill_data\objective_learning\ab_v2candb_20261128\judge`. Judging TODO; sheets were not submitted.

Pace-1 break is the mean displayed rest-block duration for pace-1 requests. Elapsed time is retrieval/ranking/planning worker wall time, not solver-only CPU time.
