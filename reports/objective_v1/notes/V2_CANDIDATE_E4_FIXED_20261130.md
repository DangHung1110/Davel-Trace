# E4 fixed rerun

Reran held-out (259) and gold (30) with the unchanged `v2_candidate_e4.json` at HEAD after the cc036d2 meal/vegetarian-candidate fixes. Savings/experience were skipped: they are not part of the required rerun and the requested full held-out + gold solver workload was not cheap.

## Rerun outputs

- Held-out: `C:\Users\ADMIN\Documents\code\davel_distill_data\objective_learning\ab_final_20261129\heldout_v2_candidate_e4_fixed.jsonl` — 259 records; statuses: feasible-timeout=60, optimal=199
- Gold: `C:\Users\ADMIN\Documents\code\davel_distill_data\objective_learning\ab_final_20261129\gold_v2_candidate_e4_fixed.jsonl` — 30 records; statuses: feasible-timeout=4, optimal=25, status-unavailable=1

## Metrics

Vegetarian coverage retains the E4 report definition (meal-window restaurant coverage where tag knowledge is available). Request-level coverage is tagged main meal / all vegetarian requests.

| Suite | Variant | n | Idle min/day | Ride min/day | Stops/day | End slack min/day | Early-end days | Dinner | Duplicates S/U/M/D | Restaurants/day | Gate pass | Repeat/day | Time-window/day | Days ride cap exceeded | Legs >40/day | Vegetarian coverage | Request vegetarian coverage | Solve p50/p95 s |
|---|---|---:|---:|---:|---:|---:|---:|---:|---|---:|---:|---:|---:|---:|---:|---|---|---:|
| heldout | v1 | 259 | 8.0 | 37.1 | 5.48 | 0.0 | 0 | 96.1% (51) | 0.00/0.00/0.00/0.01 | 0.92 | 100.0% | 0.10 | 0.00 | 19 | 0.18 | 66.7% | 59.3% (16/27) | 21.44/38.73 |
| heldout | e3 | 259 | 0.2 | 33.0 | 5.37 | 22.4 | 7 | 98.0% (51) | 0.01/0.00/0.00/0.01 | 0.92 | 100.0% | 0.14 | 0.00 | 15 | 0.15 | 56.5% | 48.1% (13/27) | 17.59/42.78 |
| heldout | e4 | 259 | 1.1 | 33.2 | 5.33 | 20.7 | 3 | 94.1% (51) | 0.01/0.00/0.00/0.01 | 1.01 | 100.0% | 0.00 | 0.00 | 13 | 0.17 | 52.2% | 44.4% (12/27) | 10.93/35.04 |
| heldout | e4_fixed | 259 | 1.7 | 33.8 | 5.32 | 21.5 | 3 | 94.1% (51) | 0.01/0.00/0.00/0.01 | 1.02 | 100.0% | 0.00 | 0.00 | 14 | 0.17 | 82.6% | 70.4% (19/27) | 9.34/27.28 |
| gold | v1 | 30 | 5.7 | 33.4 | 5.00 | 0.0 | 0 | n/a | 0.00/0.00/0.00/0.00 | 0.87 | 100.0% | 0.07 | 0.00 | 4 | 0.17 | KHÔNG XÁC ĐỊNH | n/a | 12.28/26.22 |
| gold | e3 | 30 | 0.3 | 29.9 | 4.90 | 28.1 | 0 | n/a | 0.00/0.00/0.03/0.00 | 0.93 | 100.0% | 0.13 | 0.00 | 3 | 0.17 | KHÔNG XÁC ĐỊNH | n/a | 19.80/37.67 |
| gold | e4 | 30 | 0.3 | 34.5 | 4.87 | 24.8 | 0 | n/a | 0.00/0.00/0.00/0.00 | 1.03 | 100.0% | 0.00 | 0.00 | 4 | 0.23 | KHÔNG XÁC ĐỊNH | n/a | 9.82/29.87 |
| gold | e4_fixed | 30 | 0.3 | 34.5 | 4.87 | 24.8 | 0 | n/a | 0.00/0.00/0.00/0.00 | 1.03 | 100.0% | 0.00 | 0.00 | 4 | 0.23 | KHÔNG XÁC ĐỊNH | n/a | 9.18/25.46 |

Null/missing historical solver statuses are reported as `status-unavailable` in this report only; frozen eval JSONLs are unchanged.

## Vegetarian misses with optimal status

6 fixed-output vegetarian requests are missing a tagged main meal with optimal status. Exact objective delta for replacing the restaurant with a tagged venue is **KHÔNG XÁC ĐỊNH**: the saved evaluation has aggregate features, not a same-plan venue substitution with recomputed travel, time, and objective features.

- heldout:gv2-000131: status=optimal; current restaurants: none; swap delta: KHÔNG XÁC ĐỊNH.
- heldout:gv2-000311: status=optimal; current restaurants: Hải sản My Hanh Seafood [ChIJudsANu4XQjERbLKxjXDLHtU] 11:00-12:00; swap delta: KHÔNG XÁC ĐỊNH.
- heldout:gv2-000368: status=optimal; current restaurants: none; swap delta: KHÔNG XÁC ĐỊNH.
- heldout:gv2-050214: status=optimal; current restaurants: Bé Ni 2 [ChIJySI1VxkXQjERUSItJZQgxBE] 11:00-12:00; swap delta: KHÔNG XÁC ĐỊNH.
- heldout:gv2-050232: status=optimal; current restaurants: Quán chay Tỉnh Quán [osm:node/10777150405] 17:00-18:00; swap delta: KHÔNG XÁC ĐỊNH.
- heldout:gv2-050603: status=optimal; current restaurants: Mango Rooms [osm:node/7055486785] 11:00-12:00; swap delta: KHÔNG XÁC ĐỊNH.

## Blind comparison

27 held-out + gold IDs differ between frozen E4 and E4-fixed. Sheets: `C:\Users\ADMIN\Documents\code\davel_distill_data\objective_learning\ab_final_20261129\judge_v2_candidate_e4fixed_vs_e4`; left/base is frozen E4, right/perturbed is E4-fixed; not judged.

| Chunk | Global pair start | Pairs |
|---|---:|---:|
| chunk01 | 1 | 25 |
| chunk02 | 26 | 2 |
