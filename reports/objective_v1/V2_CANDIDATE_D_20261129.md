# v2_candidate_d: final objective A/B

## Bradley–Terry training

Sonnet labels from batch1_20261127_pool, batch2_20261129_pool and batch3_ab_20261128; 351 consistent pairs; frozen train/validation/test=208/74/69. Wait and start_slack were recomputed from shown plans. Only tau, w_wait and w_start were learnable; all other coefficients were frozen at v1. Lambda=0.3.

| Model | Accuracy | Log-loss | Accuracy difference vs v1, 95% request-bootstrap CI |
|---|---:|---:|---:|
| v1 | 47.8% | 0.688 | — |
| Candidate D | 88.4% | 0.486 | +40.6% [22.2%, 52.9%] |

| Learned coefficient | Estimate | Train-request bootstrap 95% CI |
|---|---:|---:|
| tau | 0.0602296 | [0.0356901, 0.0874662] |
| w_wait | 0.0266773 | [0.0134044, 0.0474350] |
| w_start | 0.0153458 | [0.0000000, 0.0366160] |

Candidate B comparison uses the capped `v2_candidate_b.json` weights on the same frozen test pairs:

- Candidate B: 69.6% accuracy, 0.573 log-loss.
- D minus B accuracy difference 95% request-bootstrap CI: [7.2%, 32.4%].

Candidate D2 uses capped B tau=0.039, w_wait=0.0228, and learned w_start=0.0153458.

The separate b1+b2+b3 slack diagnostic estimated start_slack at −0.0207 score units/minute (request-bootstrap 95% CI [−0.0398, −0.0071]); this is represented as the positive objective cost `w_start`. The end_slack diagnostic CI crosses zero, so no end-slack coefficient was added.

## A/B suites

| Suite | Variant | n | Idle min/day | Gaps >60/day | Start slack min/day | Ride min/day | Stops/day | Dinner coverage | Gate pass | Median solve s |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| heldout | v1 | 259 | 8.0 | 0.03 | 3.1 | 37.1 | 5.48 | 96.1% (51) | 100.0% | 21.44 |
| heldout | v2_candidate_b | 259 | 0.6 | 0.00 | 20.5 | 27.8 | 5.32 | 96.1% (51) | 100.0% | 15.51 |
| heldout | v2_candidate_d | 259 | 0.5 | 0.00 | 1.2 | 27.9 | 5.24 | 92.2% (51) | 100.0% | 10.23 |
| heldout | v2_candidate_d2 | 259 | 1.1 | 0.00 | 1.0 | 31.1 | 5.35 | 96.1% (51) | 100.0% | 13.09 |
| gold | v1 | 30 | 5.7 | 0.00 | 8.6 | 33.4 | 5.00 | n/a | 100.0% | 12.28 |
| gold | v2_candidate_b | 30 | 0.5 | 0.00 | 19.7 | 31.3 | 4.93 | n/a | 100.0% | 8.48 |
| gold | v2_candidate_d | 30 | 4.2 | 0.03 | 2.6 | 30.5 | 4.87 | n/a | 100.0% | 6.20 |
| gold | v2_candidate_d2 | 30 | 3.5 | 0.03 | 0.0 | 33.8 | 4.83 | n/a | 100.0% | 7.02 |
| savings | v1 | 30 | 37.6 | 0.20 | 11.3 | 35.0 | 6.00 | 87.5% (8) | 100.0% | 16.32 |
| savings | v2_candidate_b | 30 | 0.0 | 0.00 | 37.6 | 34.3 | 5.93 | 87.5% (8) | 100.0% | 20.86 |
| savings | v2_candidate_d | 30 | 0.6 | 0.00 | 0.0 | 40.0 | 6.10 | 75.0% (8) | 100.0% | 20.91 |
| savings | v2_candidate_d2 | 30 | 0.0 | 0.00 | 1.3 | 37.4 | 5.97 | 62.5% (8) | 100.0% | 20.94 |
| experience | v1 | 30 | 8.5 | 0.07 | 4.5 | 50.9 | 5.17 | 87.5% (8) | 100.0% | 19.46 |
| experience | v2_candidate_b | 30 | 0.0 | 0.00 | 31.5 | 36.8 | 4.83 | 87.5% (8) | 100.0% | 15.38 |
| experience | v2_candidate_d | 30 | 0.1 | 0.00 | 3.1 | 27.5 | 4.47 | 62.5% (8) | 100.0% | 10.94 |
| experience | v2_candidate_d2 | 30 | 0.0 | 0.00 | 2.8 | 39.8 | 5.07 | 87.5% (8) | 100.0% | 19.88 |

## Dinner drop finding

`gv2-000075` is a 14:00–22:00 trip, so the dinner window is inside the trip. V1 includes a restaurant at 17:33; B/C instead choose sightseeing and attractions through 19:22 and have no meal feature. The restaurant reward is a soft bonus, not a hard dinner requirement; the changed trade-off values other stops more. This is not a dinner-window/end-time mismatch or a meal-cap bug, so no dinner rule was changed. Other held-out evening requests without dinner are: v1 `gv2-000497`, `gv2-000831`; B `gv2-000075`, `gv2-000831`; D `gv2-000075`, `gv2-000139`, `gv2-000497`, `gv2-000831`; D2 `gv2-000075`, `gv2-000831`. In the savings/experience suites, D additionally misses dinner on `gv2-000054` and experience `gv2-000055`; D2 additionally misses `gv2-000027` in savings. The pattern is a soft meal reward losing to sightseeing/other stops, not a schedule feasibility bug.

## Remaining v1 wins from prior blind review

Prior Sonnet comparisons identify late starts as a repeated issue: gv2-000003, gv2-000139 and gv2-000027 start around 09:17–11:00 and push the beach to about 19:00; gv2-000041 ends after 90 minutes. Dinner is dropped for gv2-000075. These prior labels do not judge D/D2.

## Blind judging

- `C:\Users\ADMIN\Documents\code\davel_distill_data\objective_learning\ab_final_20261129\judge_v2_candidate_b_vs_v1`: 186 differing held-out/gold pairs; TODO, unjudged.
- `C:\Users\ADMIN\Documents\code\davel_distill_data\objective_learning\ab_final_20261129\judge_v2_candidate_d_vs_v1`: 204 differing held-out/gold pairs; TODO, unjudged.
- `C:\Users\ADMIN\Documents\code\davel_distill_data\objective_learning\ab_final_20261129\judge_v2_candidate_d2_vs_v1`: 197 differing held-out/gold pairs; TODO, unjudged.
