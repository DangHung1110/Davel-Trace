# v2_candidate_e3: short-day meals and early-end hinge

E3 is based on frozen v2_candidate_e2. It adds a soft 100 U missing-meal penalty when a requested lunch/dinner window overlaps the trip by at least 60 minutes and there is a 60-minute meal block available. E2's full-window behavior remains; v1 has neither new key. The end term is a hinge: `w_end_hinge=0.005` U/min after 120 minutes of end slack (180 minutes for pace 1); `w_end=0`. Visit durations are fixed to the POI's allowed visit duration.

## Metric table

Dinner/lunch denominators count only requests that have the corresponding full window. Short-day meal coverage counts requested partial meal windows with at least 60 minutes of overlap, excluding fully covered windows.

| Suite | Variant | n | Lunch | Dinner | Short-day meals | End slack min/day | >2h early | Stops/day | Ride | Idle | Start slack | Repeat days C/M/Mk/V | Duplicates/day | Gate | Solve median/p95 s | Infeasible/timeout; empty |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---|---:|---:|---:|---:|
| heldout | v1 | 259 | 100.0% (103) | 96.1% (51) | 77.1% (54/70) | 8.6 | 1 | 5.48 | 37.1 | 8.0 | 3.1 | 11/5/0/3 | 0.01 | 100.0% | 21.44/39.44 | 0/0; 0 empty
| heldout | e2 | 259 | 100.0% (103) | 98.0% (51) | 68.6% (48/70) | 27.3 | 11 | 5.34 | 31.8 | 0.4 | 0.7 | 15/11/3/3 | 0.03 | 100.0% | 13.51/26.24 | 0/95; 0 empty
| heldout | e3 | 259 | 100.0% (103) | 98.0% (51) | 84.3% (59/70) | 22.4 | 7 | 5.37 | 33.0 | 0.2 | 1.1 | 11/15/0/2 | 0.02 | 100.0% | 17.59/43.11 | 0/75; 0 empty
| gold | v1 | 30 | 100.0% (10) | n/a | 63.6% (7/11) | 15.4 | 1 | 5.00 | 33.4 | 5.7 | 8.6 | 1/0/0/0 | 0.00 | 100.0% | 12.28/29.90 | 0/0; 1 empty
| gold | e2 | 30 | 100.0% (10) | n/a | 72.7% (8/11) | 26.3 | 2 | 4.83 | 33.8 | 3.5 | 0.0 | 2/0/0/0 | 0.00 | 100.0% | 10.80/28.54 | 0/9; 1 empty
| gold | e3 | 30 | 100.0% (10) | n/a | 81.8% (9/11) | 28.1 | 2 | 4.90 | 29.9 | 0.3 | 0.0 | 1/0/1/0 | 0.03 | 100.0% | 19.80/60.91 | 0/7; 1 empty
| savings | v1 | 30 | 100.0% (14) | 87.5% (8) | 37.5% (3/8) | 34.1 | 1 | 6.00 | 35.0 | 37.6 | 11.3 | 0/0/0/2 | 0.00 | 100.0% | 16.32/31.40 | 0/0; 0 empty
| savings | e2 | 30 | 100.0% (14) | 100.0% (8) | 37.5% (3/8) | 61.9 | 9 | 6.03 | 40.7 | 2.5 | 5.3 | 0/1/0/2 | 0.00 | 100.0% | 19.77/32.20 | 0/17; 0 empty
| savings | e3 | 30 | 100.0% (14) | 100.0% (8) | 50.0% (4/8) | 48.6 | 7 | 6.10 | 43.0 | 1.0 | 0.8 | 0/0/0/1 | 0.10 | 100.0% | 32.26/43.51 | 0/19; 0 empty
| experience | v1 | 30 | 100.0% (14) | 87.5% (8) | 62.5% (5/8) | 34.4 | 2 | 5.17 | 50.9 | 8.5 | 4.5 | 2/0/0/3 | 0.00 | 100.0% | 19.46/28.03 | 0/0; 0 empty
| experience | e2 | 30 | 100.0% (14) | 100.0% (8) | 37.5% (3/8) | 52.0 | 5 | 5.07 | 45.9 | 1.5 | 2.2 | 2/0/0/2 | 0.03 | 100.0% | 21.65/26.58 | 0/15; 0 empty
| experience | e3 | 30 | 100.0% (14) | 100.0% (8) | 62.5% (5/8) | 41.6 | 3 | 5.13 | 46.9 | 1.2 | 3.0 | 1/0/0/2 | 0.07 | 100.0% | 33.42/41.40 | 0/13; 0 empty

Raw E3 q21 has a null `solver_status`; summaries classify that row as `status-unavailable` without rewriting eval outputs. E3 unavailable counts: heldout=0, gold=1, savings=0, experience=0.

## Hinge calibration

Fixed sample: all 11 E2 held-out rows with >120 min end slack, plus 29 IDs sampled from the remaining held-out set using seed 20261129. Selection guard: repeat days no higher than E2 and mean ride increase <=10%.

| w_end_hinge | >2h early | Repeat days | Ride min/day | Ride vs E2 | End slack min/day | Infeasible/timeout |
|---:|---:|---:|---:|---:|---:|---:|
| E2 | 11 | 5 | 34.65 | — | 64.40 | 0/17 |
| 0.0025 | 7 | 5 | 34.90 | +0.7% | 47.75 | 0/14 |
| 0.005 | 5 | 5 | 36.40 | +5.1% | 38.98 | 0/15 |
| 0.01 | 2 | 5 | 41.83 | +20.7% | 26.52 | 0/19 |

Chosen `0.005`: it reduced early endings from 11 to 5 with repeat days unchanged (5) and ride +5.1%. `0.0025` reduced early endings only to 7; `0.01` reduced them to 2 but increased ride by 20.7%, outside the guard.

Calibration IDs (early 11 first, then seeded sample):

`gv2-000041`, `gv2-000178`, `gv2-000272`, `gv2-000547`, `gv2-000720`, `gv2-000831`, `gv2-050134`, `gv2-050204`, `gv2-050286`, `gv2-050533`, `gv2-050595`, `gv2-000030`, `gv2-000052`, `gv2-000075`, `gv2-000091`, `gv2-000139`, `gv2-000150`, `gv2-000285`, `gv2-000295`, `gv2-000330`, `gv2-000393`, `gv2-000468`, `gv2-000489`, `gv2-000605`, `gv2-000651`, `gv2-000682`, `gv2-000773`, `gv2-000807`, `gv2-000823`, `gv2-050125`, `gv2-050146`, `gv2-050167`, `gv2-050197`, `gv2-050272`, `gv2-050328`, `gv2-050372`, `gv2-050413`, `gv2-050470`, `gv2-050620`, `gv2-050636`

## E3 vs E2 blind sheets

Unjudged held-out + gold pairs that differ: `101` in `C:\Users\ADMIN\Documents\code\davel_distill_data\objective_learning\ab_final_20261129\judge_v2_candidate_e3_vs_e2`. A/base is E2; B/perturbed is E3. Chunks contain at most 25 pairs; no labels were generated.
