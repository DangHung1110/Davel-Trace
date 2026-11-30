# E4 dinner and vegetarian diagnosis (2026-11-30)

## Scope and result

Used the frozen JSONL suites under `ab_final_20261129/`; did not re-solve a full suite or edit any pre-existing evaluation output. Re-solved only the 13 affected held-out IDs with two workers into the new `heldout_v2_candidate_e4_fix_subset.jsonl`.

Found an E4 vegetarian-tag adapter bug and an E4-only candidate-cap gap. Fixed both, plus an E4 objective/feature mismatch for tagged restaurants that cannot fit the required meal window. The targeted 122-test run passes. No v1/E2/E3 objective penalty is activated by these changes.

## Dinner regression

The frozen comparison has two IDs where E3 had dinner and E4 did not: `gv2-000497` and `gv2-000720`. Both original E3 and E4 records are `feasible-timeout`. E3 serves lunch and dinner; the original E4 records serve lunch only and report `meal_missing=1`. In the final subset run, both still lack dinner and retain `meal_missing=1`; both are `feasible-timeout`.

For both full-day trips, `required_main_meals` contains separate lunch and dinner windows. The 60-minute `any` meal is only a fallback when no canonical meal window is usable; lunch cannot satisfy dinner. Existing candidate-cap inspection found three dinner-window restaurants in the 40-candidate pool, so lack of a dinner candidate does not explain these misses. The final E4 candidate cap reserves a distinct usable choice for each required meal. The exact term that displaced dinner is **KHÔNG XÁC ĐỊNH**: both saved runs timed out with feasible incumbents, and the non-meal E4 rule diagnostics on the final plans are zero.

## Vegetarian metric and catalog evidence

There are 27 vegetarian-request held-out records. The existing schedule metric counts a record only when it has at least one restaurant starting in 11:00–14:00 or 17:30–20:30, its restaurant tag data is present, and the catalog contains a `mon_chay` tag. Thus it excludes requests with no meal-window restaurant; it is meal-stop coverage, not request-level coverage.

| Variant | Covered / denominator | Coverage |
|---|---:|---:|
| v1 | 16 / 24 | 66.7% |
| E3 | 13 / 23 | 56.5% |
| E4 frozen | 12 / 23 | 52.2% |
| E4 targeted subset applied in memory | 19 / 23 | 82.6% |

The last row is a partial, paired-subset diagnostic only, not a full-suite evaluation. The danang-v2 snapshot has 239 active restaurants; 25 carry an explicit `tags.dishes[].dish == "mon_chay"` label. Using each record's p50 dwell and recorded opening hours, 25 can fit the typical lunch window and 23 can fit the dinner window. These are opening-hours/time-fit counts; they do not claim every venue is routable from every trip. **KHÔNG XÁC ĐỊNH** for inferred vegetarian choices without an explicit tag.

The runtime POI view replaces `tags.dishes` with display-name `dishes` (for example, “món chay”). `stub_keys` only read the raw tag form, so solver stubs did not recognize these tagged venues. As a result, E4's 50-U vegetarian penalty did not steer the solver, and the old feature incorrectly reported zero misses. The adapter now recognizes both forms. Feature and model penalties now count only a tagged restaurant with at least 60 minutes that can fit the required window; the model omits a constant penalty when no such candidate can serve the meal. This keeps the metric aligned with the E4 behavior and avoids penalizing unavailable choices. The original candidate cap also excluded the only eligible tagged restaurant from the solver pool for `gv2-000311`; the E4 cap now keeps a distinct feasible tagged option for each required meal when one exists.

## The 11 frozen E4 vegetarian misses

The targeted rerun changes seven misses to tagged restaurants. Four remain. For all four, the final candidate pool contains a tagged, 60-minute restaurant that fits the required meal window and has matrix links to stops in the resulting itinerary. The exact reason the solver still chose the untagged restaurant is **KHÔNG XÁC ĐỊNH** from these saved records; the three optimal statuses make it a residual selection/constraint question, while `gv2-000348` is a feasible timeout.

| ID | Frozen E4 meal | Targeted E4 meal | Status | Result |
|---|---|---|---|---|
| `gv2-000311` | Hải sản My Hanh Seafood | Hải sản My Hanh Seafood | optimal | Still missing; `vegetarian_missing=1`; eligible Shanti candidate present and linked. Exact selection cause: KHÔNG XÁC ĐỊNH. |
| `gv2-000348` | Hải sản My Hanh Seafood | Hải sản Năm Đảnh | feasible-timeout | Still missing; `vegetarian_missing=1`; eligible Cơm chay Thiện Tâm candidate present and linked. Exact selection cause: KHÔNG XÁC ĐỊNH. |
| `gv2-000735` | Mì Quảng 1A | Cơm chay Thiện Tâm; Hoa Sen Bánh Mì Chay | optimal | Fixed. |
| `gv2-050093` | Mì Quảng 1A | Nhà hàng chay Shanti Vegan Đà Nẵng | optimal | Fixed. |
| `gv2-050184` | Mỳ Quảng Cô Sáu | Nhà hàng chay Shanti Vegan Đà Nẵng | optimal | Fixed. |
| `gv2-050214` | Bé Ni 2 | Bé Ni 2 | optimal | Still missing; `vegetarian_missing=1`; eligible Cơm chay Thiện Tâm candidate present and linked. Exact selection cause: KHÔNG XÁC ĐỊNH. |
| `gv2-050266` | Mì Quảng 1A | Cơm chay Thiện Tâm; Lê Hội Bánh Mí Chay | optimal | Fixed. |
| `gv2-050515` | Mì Quảng 1A | Cơm chay Thiện Tâm; Hoa Sen Bánh Mì Chay | optimal | Fixed. |
| `gv2-050603` | Mango Rooms | Mango Rooms | optimal | Still missing; `vegetarian_missing=1`; eligible Cơm chay Thiện Tâm candidate present and linked. Exact selection cause: KHÔNG XÁC ĐỊNH. |
| `gv2-050618` | Mỳ Quảng Cô Sáu | Cơm chay Thiện Tâm | optimal | Fixed. |
| `gv2-050619` | Mỳ Quảng Cô Sáu | Cơm chay Thiện Tâm | feasible-timeout | Fixed. |

## Changes, tests, and artifacts

- `objective.stub_keys` now recognizes `mon_chay` from raw tags and the runtime display-name form.
- E4 feature and solver calculations now agree on whether a tagged restaurant is feasible for each required meal; an infeasible vegetarian candidate no longer creates a constant objective penalty.
- E4's candidate cap reserves separate meal choices and tagged choices per required meal. This is gated on the E4-only vegetarian penalty key.
- Tests: `python -m pytest BE/tests/unit/test_objective_features.py BE/tests/unit/test_parallel_planning.py BE/tests/unit/test_objective_learning.py BE/tests/unit/test_objective_pool_training.py BE/tests/unit/test_template_wiring.py -q -p no:cacheprovider` — **122 passed**, one existing Starlette deprecation warning.
- New subset output: `C:/Users/ADMIN/Documents/code/davel_distill_data/objective_learning/ab_final_20261129/heldout_v2_candidate_e4_fix_subset.jsonl` (13 IDs; two solver workers).
- No existing eval JSONL, labels, or full-suite summaries were rewritten. No paid API was used.
