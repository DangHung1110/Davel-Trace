# v2_candidate_c: Bradley–Terry and A/B evaluation

## Training evidence

Sonnet labels from batch1_20261127_pool, batch2_20261129_pool and batch3_ab_20261128; 351 consistent pairs and frozen train/validation/test split 208/74/69. Wait was recomputed in memory with the current objective before fitting. Selected lambda=0.3. Request bootstrap: 500 train-request draws, seed 42, for coefficient intervals; 2,000 test-request draws, seed 42, for accuracy intervals.

| Metric | v1 | Candidate C | Difference / 95% request-bootstrap CI |
|---|---:|---:|---:|
| Frozen test accuracy | 47.8% | 75.4% | +27.5% [8.0%, 42.3%] |
| Frozen test log-loss | 0.688 | 0.553 | lower is better |

| Coefficient | v1 | BT estimate | 95% train-request CI | Decision |
|---|---:|---:|---:|---|
| w_state | 0.5 | 0 | [0, 0.496351] | learned |
| repeat_scale | 1 | 0 | [0, 1.29913] | kept at v1 |
| gamma | 0.15 | 0.1698 | [0.00553226, 0.349136] | kept at v1 |
| meal_scale | 1 | 1 | [1, 1] | kept at v1 |
| meal_crowd | 1 | 1 | [1, 1] | kept at v1 |
| rest_scale | 1 | 1 | [1, 1] | kept at v1 |
| pace_scale | 1 | 1.07443 | [0, 2.99264] | kept at v1 |
| tau | 0.014 | 0.0519979 | [0.0295672, 0.0783738] | learned |
| tau_long | 0.008333 | 0.00431937 | [0, 0.0103995] | kept at v1 |
| zeta | 0.08 | 0.139962 | [0.0288623, 0.243545] | kept at v1 |
| w_edge | 1 | 1.03354 | [0.779547, 1.30028] | kept at v1 |
| dup_same_site | 2 | 2 | [2, 2] | kept at v1 |
| dup_umbrella | 2 | 2 | [2, 2] | kept at v1 |
| dup_market | 1.5 | 1.5 | [1.5, 1.5] | kept at v1 |
| dup_dish | 0.5 | 0.5 | [0.5, 0.5] | kept at v1 |
| w_wait | 0 | 0.0230444 | [0.0124279, 0.0412896] | learned |

Only `w_state`, `tau` and `w_wait` have intervals excluding their v1 values; all other coefficients in `v2_candidate_c.json` remain at v1. Default objective remains v1.

| Comparator | Accuracy | Log-loss | Candidate C minus comparator, 95% CI |
|---|---:|---:|---:|
| Ablation (b), b1+b2 test weights on this test split | 72.5% | 0.562 | [-2.9%, 10.8%] |
| Ablation (b), b1+b2+b3 weights | 76.8% | 0.541 | [-4.6%, 0.0%] |

## Start/end slack diagnostic

BT ablation with additive schedule diagnostics, trained on the same three batches and frozen splits. Diagnostic terms were excluded from candidate weights.

| Feature | Estimate | 95% train-request CI |
|---|---:|---:|
| start_slack (minutes) | -0.02065 | [-0.03978, -0.00706] |
| end_slack (minutes) | -0.01135 | [-0.02858, 0.02420] |

The negative start-slack interval indicates a preference for earlier starts; the end-slack interval crosses zero and is inconclusive.

## Candidate C A/B

| Suite | Variant | n | Idle min/day | Gaps >60/day | Ride min/day | Stops/day | Dinner coverage | Gate pass | Median solve s |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|
| heldout | v1 | 40 | 12.6 | 0.07 | 39.0 | 5.67 | 100.0% (9) | 100.0% | 17.84 |
| heldout | v2_candidate_c | 40 | 0.1 | 0.00 | 26.6 | 5.58 | 88.9% (9) | 100.0% | 10.76 |
| gold | v1 | 30 | 5.7 | 0.00 | 33.4 | 5.00 | n/a | 100.0% | 12.39 |
| gold | v2_candidate_c | 30 | 4.7 | 0.03 | 31.4 | 4.83 | n/a | 100.0% | 6.97 |
| savings | v1 | 30 | 37.6 | 0.20 | 35.0 | 6.00 | 87.5% (8) | 100.0% | 16.33 |
| savings | v2_candidate_c | 30 | 0.0 | 0.00 | 34.3 | 5.93 | 87.5% (8) | 100.0% | 20.34 |
| experience | v1 | 30 | 8.5 | 0.07 | 50.9 | 5.17 | 87.5% (8) | 100.0% | 19.34 |
| experience | v2_candidate_c | 30 | 0.0 | 0.00 | 29.4 | 4.57 | 87.5% (8) | 100.0% | 11.21 |

## Blind judge context

The capped candidate B judge (38 pairs) returned candidate B 12 wins, v1 8, 8 ties and 10 inconsistent pairs. Remaining v1 wins were mostly candidate late starts (gv2-000003, gv2-000139, gv2-000027; starts around 10–11 and push the beach to about 19:00) and dropped dinner (gv2-000075). This is prior candidate B evidence, not a judgment of candidate C.

Candidate C differing held-out + gold pairs: 44. Judge folder: `C:\Users\ADMIN\Documents\code\davel_distill_data\objective_learning\ab_v2candc_20261129\judge`. Sheets are unjudged.
