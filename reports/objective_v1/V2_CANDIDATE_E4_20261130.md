# v2 candidate E4 evaluation

E4 is E3 plus opt-in soft rule penalties; missing keys leave v1/E3 unchanged.

## Rest-overlap finding

The overlap in gv2-000798 and gv2-050018 is in the plan report: the solver's rest bonus is soft, so an itinerary can schedule an activity over the derived lunch/rest span. `_template_report` previously exposed that derived span as an actual `rest_block` even when `rest_ok` was false. The fix preserves `rest_ok=false` and omits the misleading block; it does not claim the solver enforced a rest interval.

## Rule encoding

- Repeat cap: per day at most one café, history/museum, viewpoint, or market; requested group allows two; explicit must visits preserve required counts. Market plus matching named food venue counts as a duplicate.
- Time windows: beaches 06:00–18:30; nightlife starts after 16:00; named remote destinations end by 18:00; strenuous nature/viewpoint or named hike starts by 15:00 for fitness <=2. Explicit matching activity and must-visit exemptions apply.
- Riding: pace caps 60/90/120 minutes/day; penalty per minute over; separate per-leg excess over 40 minutes. Edges to/from must-visit are exempt from the objective penalty.
- Meals: existing meal windows remain; if none is usable on a >=4-hour day, E4 requires one 60-minute restaurant block. Vegetarian preference uses existing `mon_chay` tags; unknown coverage stays unknown.
- Early end: hinge starts after 120 minutes (pace 1 unchanged); pace 2/3 weight chosen by calibration.

## Metrics

| Suite | Variant | n | Idle min/day | Ride min/day | Stops/day | End slack min/day | Early-end days | Dinner | Duplicates S/U/M/D | Restaurants/day | Gate pass | Repeat/day | Time-window/day | Days ride cap exceeded | Legs >40/day | Vegetarian coverage | Solve p50/p95 s |
|---|---|---:|---:|---:|---:|---:|---:|---:|---|---:|---:|---:|---:|---:|---:|---|---:|
| heldout | v1 | 259 | 8.0 | 37.1 | 5.48 | 0.0 | 0 | 96.1% (51) | 0.00/0.00/0.00/0.01 | 0.92 | 100.0% | 0.10 | 0.00 | 19 | 0.18 | 66.7% | 21.44/38.73 |
| heldout | e3 | 259 | 0.2 | 33.0 | 5.37 | 22.4 | 7 | 98.0% (51) | 0.01/0.00/0.00/0.01 | 0.92 | 100.0% | 0.14 | 0.00 | 15 | 0.15 | 56.5% | 17.59/42.78 |
| heldout | e4 | 259 | 1.1 | 33.2 | 5.33 | 20.7 | 3 | 94.1% (51) | 0.01/0.00/0.00/0.01 | 1.01 | 100.0% | 0.00 | 0.00 | 13 | 0.17 | 52.2% | 10.93/35.04 |
| gold | v1 | 30 | 5.7 | 33.4 | 5.00 | 0.0 | 0 | n/a | 0.00/0.00/0.00/0.00 | 0.87 | 100.0% | 0.07 | 0.00 | 4 | 0.17 | KHÔNG XÁC ĐỊNH | 12.28/26.22 |
| gold | e3 | 30 | 0.3 | 29.9 | 4.90 | 28.1 | 0 | n/a | 0.00/0.00/0.03/0.00 | 0.93 | 100.0% | 0.13 | 0.00 | 3 | 0.17 | KHÔNG XÁC ĐỊNH | 19.80/37.67 |
| gold | e4 | 30 | 0.3 | 34.5 | 4.87 | 24.8 | 0 | n/a | 0.00/0.00/0.00/0.00 | 1.03 | 100.0% | 0.00 | 0.00 | 4 | 0.23 | KHÔNG XÁC ĐỊNH | 9.82/29.87 |
| savings | v1 | 30 | 37.6 | 35.0 | 6.00 | 0.0 | 0 | 87.5% (8) | 0.00/0.00/0.00/0.00 | 0.93 | 100.0% | 0.07 | 0.00 | 1 | 0.20 | 100.0% | 16.32/26.66 |
| savings | e3 | 30 | 1.0 | 43.0 | 6.10 | 48.6 | 5 | 100.0% (8) | 0.03/0.00/0.00/0.07 | 0.97 | 100.0% | 0.03 | 0.00 | 2 | 0.30 | 100.0% | 32.26/43.45 |
| savings | e4 | 30 | 1.5 | 43.8 | 5.97 | 45.2 | 4 | 100.0% (8) | 0.03/0.00/0.00/0.03 | 1.00 | 100.0% | 0.00 | 0.00 | 2 | 0.20 | 100.0% | 24.14/31.66 |
| experience | v1 | 30 | 8.5 | 50.9 | 5.17 | 0.0 | 0 | 87.5% (8) | 0.00/0.00/0.00/0.00 | 0.97 | 100.0% | 0.17 | 0.00 | 6 | 0.37 | 100.0% | 19.46/27.72 |
| experience | e3 | 30 | 1.2 | 46.9 | 5.13 | 41.6 | 2 | 100.0% (8) | 0.00/0.00/0.00/0.07 | 1.00 | 100.0% | 0.13 | 0.00 | 4 | 0.37 | 100.0% | 33.42/40.33 |
| experience | e4 | 30 | 1.5 | 47.9 | 5.07 | 33.4 | 2 | 100.0% (8) | 0.00/0.00/0.00/0.03 | 1.03 | 100.0% | 0.00 | 0.00 | 4 | 0.27 | 100.0% | 14.94/31.98 |

Missing/null historical solver statuses are classified as `status-unavailable` in this summary only; source eval JSONL remains unchanged.

## Calibration sweep

Selection minimizes mean repeat + time-window + missing-meal + missing-vegetarian violations plus (ride-cap and long-leg excess minutes)/10, among settings within ±10% E3 ride and stop means.

| Setting | Repeat/day | Window/day | Ride-cap excess min/day | Long-leg excess min/day | Meal missing/day | Vegetarian missing/day | Ride min/day (drift) | Stops/day (drift) | Guard |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|
| 50 | 0.03 | 0.00 | 0.0 | 0.5 | 0.05 | 0.00 | 43.4 (-2.4%) | 5.92 (+1.7%) | pass |
| 75 | 0.00 | 0.00 | 0.6 | 0.5 | 0.05 | 0.00 | 47.5 (+6.9%) | 5.92 (+1.7%) | pass |
| 100 | 0.00 | 0.00 | 1.3 | 0.8 | 0.03 | 0.00 | 45.0 (+1.3%) | 5.88 (+0.9%) | pass |

Selected setting: **50**; 10% ride/stops guard met.


## v1-win regression IDs

Consensus v1 wins read from immutable labels: 52. E4 output present for 52/52. Per-ID residual rule diagnostics follow; zero means no listed rule remains.

- gv2-000052: repeat=0, time_window=0, ride_over=0, legs_over40=0, vegetarian_coverage=None, meal_missing=0.0, vegetarian_missing=0.0, end_slack_hinge=0, rest_overlap_reported=None
- gv2-000131: repeat=0, time_window=0, ride_over=0, legs_over40=0, vegetarian_coverage=None, meal_missing=1.0, vegetarian_missing=None, end_slack_hinge=0, rest_overlap_reported=None
- gv2-000139: repeat=0, time_window=0, ride_over=0, legs_over40=0, vegetarian_coverage=None, meal_missing=0.0, vegetarian_missing=0.0, end_slack_hinge=0, rest_overlap_reported=False
- gv2-000143: repeat=0, time_window=0, ride_over=0, legs_over40=0, vegetarian_coverage=None, meal_missing=0.0, vegetarian_missing=0.0, end_slack_hinge=0, rest_overlap_reported=False
- gv2-000150: repeat=0, time_window=0, ride_over=0, legs_over40=0, vegetarian_coverage=None, meal_missing=1.0, vegetarian_missing=0.0, end_slack_hinge=0, rest_overlap_reported=None
- gv2-000161: repeat=0, time_window=0, ride_over=0, legs_over40=0, vegetarian_coverage=None, meal_missing=0.0, vegetarian_missing=0.0, end_slack_hinge=0, rest_overlap_reported=None
- gv2-000178: repeat=0, time_window=0, ride_over=0, legs_over40=0, vegetarian_coverage=None, meal_missing=0.0, vegetarian_missing=0.0, end_slack_hinge=0, rest_overlap_reported=False
- gv2-000204: repeat=0, time_window=0, ride_over=0, legs_over40=0, vegetarian_coverage=None, meal_missing=0.0, vegetarian_missing=0.0, end_slack_hinge=0, rest_overlap_reported=None
- gv2-000230: repeat=0, time_window=0, ride_over=1, legs_over40=2, vegetarian_coverage=None, meal_missing=0.0, vegetarian_missing=0.0, end_slack_hinge=0, rest_overlap_reported=None
- gv2-000272: repeat=0, time_window=0, ride_over=1, legs_over40=1, vegetarian_coverage=1, meal_missing=0.0, vegetarian_missing=0.0, end_slack_hinge=0, rest_overlap_reported=False
- gv2-000348: repeat=0, time_window=0, ride_over=0, legs_over40=0, vegetarian_coverage=0, meal_missing=0.0, vegetarian_missing=1, end_slack_hinge=0, rest_overlap_reported=None
- gv2-000363: repeat=0, time_window=0, ride_over=0, legs_over40=1, vegetarian_coverage=None, meal_missing=0.0, vegetarian_missing=0.0, end_slack_hinge=0, rest_overlap_reported=None
- gv2-000368: repeat=0, time_window=0, ride_over=0, legs_over40=0, vegetarian_coverage=None, meal_missing=1.0, vegetarian_missing=None, end_slack_hinge=0, rest_overlap_reported=None
- gv2-000416: repeat=0, time_window=0, ride_over=1, legs_over40=2, vegetarian_coverage=None, meal_missing=0.0, vegetarian_missing=0.0, end_slack_hinge=0, rest_overlap_reported=False
- gv2-000428: repeat=0, time_window=0, ride_over=0, legs_over40=0, vegetarian_coverage=None, meal_missing=0.0, vegetarian_missing=0.0, end_slack_hinge=0, rest_overlap_reported=False
- gv2-000468: repeat=0, time_window=0, ride_over=0, legs_over40=0, vegetarian_coverage=None, meal_missing=0.0, vegetarian_missing=0.0, end_slack_hinge=0, rest_overlap_reported=None
- gv2-000494: repeat=0, time_window=0, ride_over=0, legs_over40=1, vegetarian_coverage=None, meal_missing=0.0, vegetarian_missing=0.0, end_slack_hinge=0, rest_overlap_reported=False
- gv2-000532: repeat=0, time_window=0, ride_over=0, legs_over40=0, vegetarian_coverage=None, meal_missing=0.0, vegetarian_missing=0.0, end_slack_hinge=0, rest_overlap_reported=False
- gv2-000547: repeat=0, time_window=0, ride_over=0, legs_over40=0, vegetarian_coverage=None, meal_missing=0.0, vegetarian_missing=0.0, end_slack_hinge=22, rest_overlap_reported=False
- gv2-000552: repeat=0, time_window=0, ride_over=0, legs_over40=0, vegetarian_coverage=None, meal_missing=0.0, vegetarian_missing=0.0, end_slack_hinge=0, rest_overlap_reported=None
- gv2-000615: repeat=0, time_window=0, ride_over=0, legs_over40=0, vegetarian_coverage=None, meal_missing=0.0, vegetarian_missing=0.0, end_slack_hinge=0, rest_overlap_reported=False
- gv2-000648: repeat=0, time_window=0, ride_over=0, legs_over40=0, vegetarian_coverage=None, meal_missing=0.0, vegetarian_missing=0.0, end_slack_hinge=0, rest_overlap_reported=False
- gv2-000662: repeat=0, time_window=0, ride_over=0, legs_over40=0, vegetarian_coverage=None, meal_missing=0.0, vegetarian_missing=0.0, end_slack_hinge=0, rest_overlap_reported=None
- gv2-000668: repeat=0, time_window=0, ride_over=0, legs_over40=0, vegetarian_coverage=None, meal_missing=0.0, vegetarian_missing=0.0, end_slack_hinge=0, rest_overlap_reported=False
- gv2-000709: repeat=0, time_window=0, ride_over=0, legs_over40=0, vegetarian_coverage=None, meal_missing=0.0, vegetarian_missing=0.0, end_slack_hinge=0, rest_overlap_reported=False
- gv2-000720: repeat=0, time_window=0, ride_over=0, legs_over40=1, vegetarian_coverage=None, meal_missing=1.0, vegetarian_missing=0.0, end_slack_hinge=0, rest_overlap_reported=False
- gv2-000735: repeat=0, time_window=0, ride_over=0, legs_over40=0, vegetarian_coverage=0, meal_missing=0.0, vegetarian_missing=1, end_slack_hinge=0, rest_overlap_reported=False
- gv2-000748: repeat=0, time_window=0, ride_over=0, legs_over40=0, vegetarian_coverage=None, meal_missing=0.0, vegetarian_missing=0.0, end_slack_hinge=0, rest_overlap_reported=None
- gv2-000790: repeat=0, time_window=0, ride_over=0, legs_over40=0, vegetarian_coverage=None, meal_missing=0.0, vegetarian_missing=0.0, end_slack_hinge=0, rest_overlap_reported=False
- gv2-000798: repeat=0, time_window=0, ride_over=0, legs_over40=0, vegetarian_coverage=None, meal_missing=0.0, vegetarian_missing=0.0, end_slack_hinge=0, rest_overlap_reported=None
- gv2-000803: repeat=0, time_window=0, ride_over=0, legs_over40=0, vegetarian_coverage=None, meal_missing=0.0, vegetarian_missing=0.0, end_slack_hinge=0, rest_overlap_reported=None
- gv2-000823: repeat=0, time_window=0, ride_over=0, legs_over40=1, vegetarian_coverage=None, meal_missing=0.0, vegetarian_missing=0.0, end_slack_hinge=0, rest_overlap_reported=None
- gv2-000828: repeat=0, time_window=0, ride_over=1, legs_over40=1, vegetarian_coverage=None, meal_missing=0.0, vegetarian_missing=0.0, end_slack_hinge=0, rest_overlap_reported=False
- gv2-050018: repeat=0, time_window=0, ride_over=0, legs_over40=0, vegetarian_coverage=None, meal_missing=0.0, vegetarian_missing=0.0, end_slack_hinge=0, rest_overlap_reported=None
- gv2-050070: repeat=0, time_window=0, ride_over=0, legs_over40=0, vegetarian_coverage=None, meal_missing=0.0, vegetarian_missing=0.0, end_slack_hinge=0, rest_overlap_reported=None
- gv2-050134: repeat=0, time_window=0, ride_over=1, legs_over40=3, vegetarian_coverage=None, meal_missing=0.0, vegetarian_missing=0.0, end_slack_hinge=0, rest_overlap_reported=False
- gv2-050193: repeat=0, time_window=0, ride_over=0, legs_over40=0, vegetarian_coverage=None, meal_missing=0.0, vegetarian_missing=0.0, end_slack_hinge=0, rest_overlap_reported=False
- gv2-050194: repeat=0, time_window=0, ride_over=0, legs_over40=0, vegetarian_coverage=None, meal_missing=0.0, vegetarian_missing=0.0, end_slack_hinge=0, rest_overlap_reported=None
- gv2-050204: repeat=0, time_window=0, ride_over=0, legs_over40=1, vegetarian_coverage=None, meal_missing=0.0, vegetarian_missing=0.0, end_slack_hinge=0, rest_overlap_reported=None
- gv2-050230: repeat=0, time_window=0, ride_over=0, legs_over40=0, vegetarian_coverage=None, meal_missing=0.0, vegetarian_missing=0.0, end_slack_hinge=0, rest_overlap_reported=False
- gv2-050232: repeat=0, time_window=0, ride_over=0, legs_over40=0, vegetarian_coverage=None, meal_missing=0.0, vegetarian_missing=None, end_slack_hinge=0, rest_overlap_reported=None
- gv2-050290: repeat=0, time_window=0, ride_over=0, legs_over40=0, vegetarian_coverage=None, meal_missing=0.0, vegetarian_missing=0.0, end_slack_hinge=0, rest_overlap_reported=False
- gv2-050346: repeat=0, time_window=0, ride_over=0, legs_over40=0, vegetarian_coverage=None, meal_missing=0.0, vegetarian_missing=0.0, end_slack_hinge=0, rest_overlap_reported=False
- gv2-050369: repeat=0, time_window=0, ride_over=0, legs_over40=1, vegetarian_coverage=None, meal_missing=0.0, vegetarian_missing=0.0, end_slack_hinge=0, rest_overlap_reported=None
- gv2-050450: repeat=0, time_window=0, ride_over=0, legs_over40=1, vegetarian_coverage=None, meal_missing=0.0, vegetarian_missing=0.0, end_slack_hinge=0, rest_overlap_reported=None
- gv2-050515: repeat=0, time_window=0, ride_over=0, legs_over40=0, vegetarian_coverage=0, meal_missing=0.0, vegetarian_missing=1, end_slack_hinge=0, rest_overlap_reported=False
- gv2-050535: repeat=0, time_window=0, ride_over=0, legs_over40=0, vegetarian_coverage=None, meal_missing=0.0, vegetarian_missing=0.0, end_slack_hinge=0, rest_overlap_reported=None
- gv2-050602: repeat=0, time_window=0, ride_over=0, legs_over40=0, vegetarian_coverage=None, meal_missing=0.0, vegetarian_missing=0.0, end_slack_hinge=0, rest_overlap_reported=False
- q11: repeat=0, time_window=0, ride_over=1, legs_over40=1, vegetarian_coverage=None, meal_missing=0.0, vegetarian_missing=0.0, end_slack_hinge=0, rest_overlap_reported=False
- q16: repeat=0, time_window=0, ride_over=0, legs_over40=0, vegetarian_coverage=None, meal_missing=0.0, vegetarian_missing=0.0, end_slack_hinge=0, rest_overlap_reported=False
- q24: repeat=0, time_window=0, ride_over=0, legs_over40=0, vegetarian_coverage=None, meal_missing=0.0, vegetarian_missing=0.0, end_slack_hinge=0, rest_overlap_reported=None
- q25: repeat=0, time_window=0, ride_over=0, legs_over40=0, vegetarian_coverage=None, meal_missing=0.0, vegetarian_missing=0.0, end_slack_hinge=0, rest_overlap_reported=False
Selected calibration weights: repeat/time/vegetarian=50 U per violation; ride/long-leg=1.0 U per excess minute; end hinge pace 1/2/3=0.005/0.0075/0.0075 U/min.


Calibration IDs: `C:\Users\ADMIN\Documents\code\davel_distill_data\objective_learning\ab_final_20261129\e4_calibration_ids_40.json` (32 sampled v1-win IDs + 8 seeded background IDs).
Blind E4-vs-E3 pairs: 120; sheets: `C:\Users\ADMIN\Documents\code\davel_distill_data\objective_learning\ab_final_20261129\judge_v2_candidate_e4_vs_e3`; not judged.

Solve p50/p95 is end-to-end eval worker time; older missing solver status is treated as status-unavailable in this summary only.
