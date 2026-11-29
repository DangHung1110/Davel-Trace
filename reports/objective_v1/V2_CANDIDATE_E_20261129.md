# v2_candidate_e: meal rule and ending prior

E starts from v2_candidate_d2. The new `meal_required` key applies only to a request with `meals` and a day window that fully covers the main-meal window. A missing meal costs 100 U; it is a soft penalty so a day with no feasible restaurant remains solvable. Lunch accepts a restaurant in the lunch interval, an overlapping booked meal, or an all-day stop that spans lunch. `w_end=0.5*w_start=0.00767290` penalizes minutes after the last stop plus return ride until trip end. Visit duration remains the POI's fixed allowed duration. Default v1 keeps both additions off.

| Suite | Variant | n | Lunch | Dinner | End slack min/day | >2h early | Stops/day | Ride | Idle | Start slack | Repeat days C/M/Mk/V | Duplicates/day | Gate | Solve median/p95 s | Infeasible/timeout; empty |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|---:|---:|---:|---:|
| heldout | v1 | 259 | 100.0% (103) | 96.1% (51) | 8.6 | 1 | 5.48 | 37.1 | 8.0 | 3.1 | 11/5/0/3 | 0.01 | 100.0% | 21.44/39.44 | 0 empty; timeout not logged |
| heldout | d2 | 259 | 100.0% (103) | 96.1% (51) | 25.9 | 12 | 5.35 | 31.1 | 1.1 | 1.0 | 14/11/2/3 | 0.03 | 100.0% | 13.09/29.31 | 0 empty; timeout not logged |
| heldout | e | 259 | 100.0% (103) | 96.1% (51) | 6.3 | 0 | 5.36 | 38.9 | 1.5 | 2.3 | 17/21/3/5 | 0.02 | 100.0% | 22.81/37.87 | 0/132; 0 empty |
| gold | v1 | 30 | 100.0% (10) | n/a | 15.4 | 1 | 5.00 | 33.4 | 5.7 | 8.6 | 1/0/0/0 | 0.00 | 100.0% | 12.28/29.90 | 1 empty; timeout not logged |
| gold | d2 | 30 | 100.0% (10) | n/a | 26.3 | 2 | 4.83 | 33.8 | 3.5 | 0.0 | 2/0/0/0 | 0.00 | 100.0% | 7.02/24.46 | 1 empty; timeout not logged |
| gold | e | 30 | 100.0% (10) | n/a | 6.3 | 0 | 5.20 | 37.4 | 0.0 | 0.0 | 3/1/0/0 | 0.00 | 100.0% | 23.20/105.81 | 0/12; 1 empty |
| savings | v1 | 30 | 100.0% (14) | 87.5% (8) | 34.1 | 1 | 6.00 | 35.0 | 37.6 | 11.3 | 0/0/0/2 | 0.00 | 100.0% | 16.32/31.40 | 0 empty; timeout not logged |
| savings | d2 | 30 | 100.0% (14) | 62.5% (8) | 69.3 | 9 | 5.97 | 37.4 | 0.0 | 1.3 | 0/0/0/2 | 0.00 | 100.0% | 20.94/27.18 | 0 empty; timeout not logged |
| savings | e | 30 | 100.0% (14) | 100.0% (8) | 8.3 | 0 | 5.67 | 55.5 | 0.0 | 1.9 | 2/2/0/2 | 0.03 | 100.0% | 26.09/40.39 | 0/20; 0 empty |
| experience | v1 | 30 | 100.0% (14) | 87.5% (8) | 34.4 | 2 | 5.17 | 50.9 | 8.5 | 4.5 | 2/0/0/3 | 0.00 | 100.0% | 19.46/28.03 | 0 empty; timeout not logged |
| experience | d2 | 30 | 100.0% (14) | 87.5% (8) | 62.6 | 7 | 5.07 | 39.8 | 0.0 | 2.8 | 3/0/0/2 | 0.03 | 100.0% | 19.88/26.82 | 0 empty; timeout not logged |
| experience | e | 30 | 100.0% (14) | 100.0% (8) | 8.3 | 0 | 5.67 | 55.5 | 0.0 | 1.9 | 2/2/0/2 | 0.03 | 100.0% | 23.69/32.59 | 0/20; 0 empty |

Prior v1/D2 files did not persist solver statuses, so their timeout counts are not logged. Empty-plan counts are still reported. E records infeasible, timeout and empty-plan counts directly.

## Previous blind v1 wins against D2 (46)

Meal column lists any missing covered requested lunch/dinner; early means end_slack > 120 min.

| Request | E missing meal | E >2h early | E end slack min |
|---|---|---:|---:|
| heldout:gv2-000052 | no | no | 0 |
| heldout:gv2-000143 | no | no | 0 |
| heldout:gv2-000075 | no | no | 50 |
| heldout:gv2-000230 | no | no | 0 |
| heldout:gv2-000150 | no | no | 0 |
| heldout:gv2-000272 | no | no | 0 |
| heldout:gv2-000093 | no | no | 0 |
| heldout:gv2-000295 | no | no | 22 |
| heldout:gv2-000322 | no | no | 0 |
| heldout:gv2-000055 | no | no | 6 |
| heldout:gv2-000286 | no | no | 0 |
| heldout:gv2-000381 | no | no | 0 |
| heldout:gv2-000416 | no | no | 0 |
| heldout:gv2-000131 | no | no | 7 |
| heldout:gv2-000041 | no | no | 0 |
| heldout:gv2-000139 | no | no | 22 |
| heldout:gv2-000532 | no | no | 0 |
| heldout:gv2-000798 | no | no | 0 |
| heldout:gv2-000763 | no | no | 0 |
| heldout:gv2-000660 | no | no | 0 |
| heldout:gv2-000709 | no | no | 7 |
| heldout:gv2-000735 | no | no | 0 |
| heldout:gv2-000468 | no | no | 4 |
| heldout:gv2-000547 | no | no | 0 |
| heldout:gv2-000648 | no | no | 19 |
| heldout:gv2-000428 | no | no | 0 |
| heldout:gv2-050018 | no | no | 0 |
| heldout:gv2-000564 | no | no | 0 |
| heldout:gv2-000615 | no | no | 31 |
| heldout:gv2-050369 | no | no | 0 |
| heldout:gv2-050230 | no | no | 0 |
| heldout:gv2-050204 | no | no | 0 |
| heldout:gv2-050134 | no | no | 10 |
| heldout:gv2-050272 | no | no | 0 |
| heldout:gv2-050193 | no | no | 70 |
| gold:q24 | no | no | 4 |
| heldout:gv2-050510 | no | no | 2 |
| heldout:gv2-050464 | no | no | 0 |
| heldout:gv2-050450 | no | no | 100 |
| heldout:gv2-050602 | no | no | 0 |
| heldout:gv2-050555 | no | no | 5 |
| heldout:gv2-050420 | no | no | 0 |
| gold:q11 | no | no | 10 |
| heldout:gv2-050455 | no | no | 0 |
| heldout:gv2-050515 | no | no | 10 |
| heldout:gv2-050569 | no | no | 0 |

## Blind judging

Unjudged held-out + gold sheets: `C:\Users\ADMIN\Documents\code\davel_distill_data\objective_learning\ab_final_20261129\judge_v2_candidate_e_vs_v1` (208 differing pairs). Submit both pass sheets for a fresh blind Sonnet review; no labels were generated.
