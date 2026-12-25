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
| savings | e (fixed profile) | 30 | 100.0% (14) | 87.5% (8) | 36.4 | 4 | 6.07 | 53.5 | 0.8 | 3.8 | 0/1/0/4 | 0.00 | 100.0% | 21.62/30.09 | 0/24; 0 empty |
| experience | v1 | 30 | 100.0% (14) | 87.5% (8) | 34.4 | 2 | 5.17 | 50.9 | 8.5 | 4.5 | 2/0/0/3 | 0.00 | 100.0% | 19.46/28.03 | 0 empty; timeout not logged |
| experience | d2 | 30 | 100.0% (14) | 87.5% (8) | 62.6 | 7 | 5.07 | 39.8 | 0.0 | 2.8 | 3/0/0/2 | 0.03 | 100.0% | 19.88/26.82 | 0 empty; timeout not logged |
| experience | e (fixed profile) | 30 | 100.0% (14) | 100.0% (8) | 15.8 | 1 | 5.37 | 61.4 | 1.0 | 4.1 | 4/1/0/3 | 0.03 | 100.0% | 18.87/25.57 | 0/19; 0 empty |

Prior v1/D2 files did not persist solver statuses, so their timeout counts are not logged. Empty-plan counts are still reported. E records infeasible, timeout and empty-plan counts directly. The original E savings/experience rows above were replaced after finding that the file-path parser dropped `:profile` and ran both suites as balanced. Corrected outputs are `savings_v2_candidate_e_fixed.jsonl` and `experience_v2_candidate_e_fixed.jsonl`; v1 and D2 rows were configured with `v1:savings` / `v1:experience` and `v2_candidate_d2:savings` / `v2_candidate_d2:experience`, respectively. Both suites use the same 30 IDs and identical trip payloads between savings and experience; plans differ because their profile objectives differ.

## Profile parsing fix

`eval_objective.py` now splits a profile suffix after an existing weights file, including Windows paths such as `C:/.../v2_candidate_e.json:savings`. The plain file path still defaults to balanced, while named objective strings retain the `name:profile` form. Regression tests cover both profile forms and the no-suffix default.

## Repeat investigation

The held-out E repeat counts (café/museum/market/viewpoint: 17/21/3/5) are from the balanced run, not the profile suites. Five examples from that held-out run:

| Request | Repeated POIs |
|---|---|
| gv2-000003 | Bảo tàng Điêu khắc Chăm Đà Nẵng; Bảo Tàng Đà Nẵng |
| gv2-000091 | Lapin Bakery & Dessert Cafe; XLIII Specialty Coffee |
| gv2-000113 | Đỉnh Bà Nà; Cầu Vàng |
| gv2-000272 | Hoi An Roastery; Cargo Club Cafe & Restaurant; Nghé Coffee Hội An |
| gv2-000295 | Chợ Hàn; Chợ Đêm Sơn Trà |

The objective groups separate POIs by dwell kind (both museums map to `history`), and the per-group repeat term is soft: the next high-scoring stop can still outweigh its repeat cost. `w_end` can increase the value of filling otherwise unused time, making such a stop competitive; the meal penalty has no direct repeat-group term. With the correct savings/experience profiles, the same repeats are lower: savings 0/1/0/4 and experience 4/1/0/3, versus v1 0/0/0/2 and 2/0/0/3, and D2 0/0/0/2 and 3/0/0/2. No weights were changed. A candidate fix is to raise E's per-day same-group penalty for history, café, and viewpoint (by increasing only those `beta` values or a separate E-only repeat scale); this should trade some same-group repeats for other groups or fewer stops, while potentially increasing slack/ride. A 20-request ablation was not run because each corrected 30-request profile suite took several minutes on this low-RAM runner, so that additional solver experiment was not cheap.

## Solver timeout meaning

The eval call gives CP-SAT a 60 s wall-clock guard and `det_time=5.0`; with deterministic mode enabled, ordinary search stops at that 5.0 deterministic-time budget. `feasible-timeout` means a feasible incumbent was returned without proving optimality inside that search budget; it is not infeasibility. On the first 20 held-out IDs, v1 returned `feasible-timeout` for 10/20 and `optimal` for 10/20 (median elapsed 12.18 s, p95 20.57 s). E's full held-out run recorded 132/259 `feasible-timeout`; both variants hit the deterministic search budget, while the 60 s wall guard is a separate cap.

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

## Candidate E2: D2 + main-meal penalty, no end-slack term

E2 copies D2, sets `meal_required=true` with the same 100 U soft missing-meal penalty, and sets `w_end=0`. This isolates the meal change after the E blind review showed that `w_end` was associated with overfilled days, extra riding/repeats, and many v1 wins. Outputs are `heldout_v2_candidate_e2.jsonl`, `gold_v2_candidate_e2.jsonl`, `savings_v2_candidate_e2.jsonl`, and `experience_v2_candidate_e2.jsonl`; each has a status field except gold q21, whose raw `solver_status` remains null and is counted as `status-unavailable` here. Savings and experience use the corrected profile parser. Existing eval files and E judge labels were left unchanged.

| Suite | Variant | n | Lunch | Dinner | End slack min/day | >2h early | Stops/day | Ride | Idle | Start slack | Repeat days C/M/Mk/V | Duplicates/day | Gate | Solve median/p95 s | Infeasible/timeout; empty |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|---:|---:|---:|---:|
| heldout | v1 | 259 | 100.0% (103) | 96.1% (51) | 8.6 | 1 | 5.48 | 37.1 | 8.0 | 3.1 | 11/5/0/3 | 0.01 | 100.0% | 21.44/39.44 | status unlogged; 0 empty |
| heldout | d2 | 259 | 100.0% (103) | 96.1% (51) | 25.9 | 12 | 5.35 | 31.1 | 1.1 | 1.0 | 14/11/2/3 | 0.03 | 100.0% | 13.09/29.31 | status unlogged; 0 empty |
| heldout | e | 259 | 100.0% (103) | 96.1% (51) | 6.3 | 0 | 5.36 | 38.9 | 1.5 | 2.3 | 17/21/3/5 | 0.02 | 100.0% | 22.81/37.87 | 0/132; 0 empty |
| heldout | e2 | 259 | 100.0% (103) | 98.0% (51) | 27.3 | 11 | 5.34 | 31.8 | 0.4 | 0.7 | 15/11/3/3 | 0.03 | 100.0% | 13.51/26.24 | 0/95; 0 empty |
| gold | v1 | 30 | 100.0% (10) | n/a | 15.4 | 1 | 5.00 | 33.4 | 5.7 | 8.6 | 1/0/0/0 | 0.00 | 100.0% | 12.28/29.90 | status unlogged; 1 empty |
| gold | d2 | 30 | 100.0% (10) | n/a | 26.3 | 2 | 4.83 | 33.8 | 3.5 | 0.0 | 2/0/0/0 | 0.00 | 100.0% | 7.02/24.46 | status unlogged; 1 empty |
| gold | e | 30 | 100.0% (10) | n/a | 6.3 | 0 | 5.20 | 37.4 | 0.0 | 0.0 | 3/1/0/0 | 0.00 | 100.0% | 23.20/105.81 | 0/12; 1 empty |
| gold | e2 | 30 | 100.0% (10) | n/a | 26.3 | 2 | 4.83 | 33.8 | 3.5 | 0.0 | 2/0/0/0 | 0.00 | 100.0% | 10.81/28.54 | 0/9; 1 empty; 1 status unavailable |
| savings | v1 | 30 | 100.0% (14) | 87.5% (8) | 34.1 | 1 | 6.00 | 35.0 | 37.6 | 11.3 | 0/0/0/2 | 0.00 | 100.0% | 16.32/31.40 | status unlogged; 0 empty |
| savings | d2 | 30 | 100.0% (14) | 62.5% (8) | 69.3 | 9 | 5.97 | 37.4 | 0.0 | 1.3 | 0/0/0/2 | 0.00 | 100.0% | 20.94/27.18 | status unlogged; 0 empty |
| savings | e | 30 | 100.0% (14) | 87.5% (8) | 36.4 | 4 | 6.07 | 53.5 | 0.8 | 3.8 | 0/1/0/4 | 0.00 | 100.0% | 21.62/30.09 | 0/24; 0 empty |
| savings | e2 | 30 | 100.0% (14) | 100.0% (8) | 61.9 | 9 | 6.03 | 40.7 | 2.5 | 5.3 | 0/1/0/2 | 0.00 | 100.0% | 19.77/32.20 | 0/17; 0 empty |
| experience | v1 | 30 | 100.0% (14) | 87.5% (8) | 34.4 | 2 | 5.17 | 50.9 | 8.5 | 4.5 | 2/0/0/3 | 0.00 | 100.0% | 19.46/28.03 | status unlogged; 0 empty |
| experience | d2 | 30 | 100.0% (14) | 87.5% (8) | 62.6 | 7 | 5.07 | 39.8 | 0.0 | 2.8 | 3/0/0/2 | 0.03 | 100.0% | 19.88/26.82 | status unlogged; 0 empty |
| experience | e | 30 | 100.0% (14) | 100.0% (8) | 15.8 | 1 | 5.37 | 61.4 | 1.0 | 4.1 | 4/1/0/3 | 0.03 | 100.0% | 18.87/25.57 | 0/19; 0 empty |
| experience | e2 | 30 | 100.0% (14) | 100.0% (8) | 52.0 | 5 | 5.07 | 45.9 | 1.5 | 2.2 | 2/0/0/2 | 0.03 | 100.0% | 21.65/26.58 | 0/15; 0 empty |

E2 brings held-out ride and repeat rates close to D2 and slightly improves dinner coverage (98.0% vs 96.1%); it does not remove D2's early-ending pattern (11 days >2 h early vs 12 for D2). In savings, E2 lifts dinner coverage to 100% from D2's 62.5%. Experience stays at 100% dinner coverage. E2's full output records `feasible-timeout`/`optimal` on 95/164 held-out rows, 9/20 available gold statuses (one unavailable), 17/13 savings rows, and 15/15 experience rows.

## E2 blind sheets

Fresh unjudged E2-v1 sheets: `C:\Users\ADMIN\Documents\code\davel_distill_data\objective_learning\ab_final_20261129\judge_v2_candidate_e2_vs_v1` (**194 differing held-out + gold pairs**, chunks of 50). The keys record `base` as v1. No judging was run.
