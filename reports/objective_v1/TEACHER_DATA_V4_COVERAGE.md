# Teacher data v4 coverage

Generator: `BE/ml/objective/gen_teacher_data_v4.py`. IDs use `gv4-300000` and
increase deterministically. Each index maps to one fixed bucket (`idx % 100`):

| Bucket | Share | Coverage |
|---|---:|---|
| 0–34 | 35% | Gold query variants |
| 35–59 | 25% | Seven deliberate conflicts, evenly cycled |
| 60–74 | 15% | Two- or three-day trips; each day is stored separately |
| 75–99 | 25% | Random one-day requests |

Conflict tags: `vegetarian_vs_seafood`, `slow_pace_long_day_many_activities`,
`low_budget_large_party`, `short_window_far_must_visits`,
`must_visit_in_must_avoid`, `avoid_most_wished_activity`, and
`order_reversed_vs_geography`. The avoid/wish conflict puts all but at most one
active POI matching "leo núi" in the trip's avoid list. Tags are top-level record fields and remain
present even when the intended conflict makes a request infeasible. `allergy`
is never varied; allergy testing is outside this dataset's scope.

## Planner fields checked

The generator and runtime path read these request fields:

- Trip: `budget`, `travelers`, `start_time`, `end_time`, `activities`,
  `must_visit`, `avoid`, `areas`, `order_prefs`, `profile`, `date`, `days`,
  `meals`, `origin_id`, and the multi-day path's `day_offset`/`resume` data.
- Profile: `party_type`, `pace`, `fitness`, `accessibility`, `activities`,
  `food_prefs`, `must_avoid`, and `allergy` (kept empty; not varied).
- Ranking/value path also reads profile `spending_level` and `outdoor_bias`; v4
  samples both so the generated filter data reflects those scoring inputs.
- Template party handling supports family/kids/children, elderly/senior,
  friends/group, and couple. `solo` is sampled; it uses the neutral template
  selection path rather than a dedicated solo template.

`profile.transport` and `trip_purpose` are **không ảnh hưởng planner** in the
listed planner modules, so v4 does not pretend they provide training coverage.
Accessibility and `must_avoid` are
sampled because profile filtering/templates read them. The task's `transport`
coverage request is explicitly recorded as currently unused.

Accessibility and `must_avoid` each receive additional non-empty values on
about 12% of records, alongside any conflict profile. These are deterministic
per record seed. Impossible must-visits are removed by the v3 eligibility rule
for ordinary records; conflicts that intentionally test impossible or
contradictory must-visits retain them and carry a conflict tag.

`--shard i/N` uses `idx % N == i`, so shards are stable regardless of execution
order. Successful records are resumable by ID. A no-plan call enables the
planner's bounded diagnostic and records its reason; if no reason is available,
`infeasible_reason` is `KHÔNG XÁC ĐỊNH`.

## Local smoke

The verified task smoke is 40 indices beginning at 300000, two workers, written
outside the repository to `davel_distill_data/data/smoke_v4_20261201/verified_final/`.
The parent folder retains earlier smoke attempts; the bundle builder uses only
the final verified child dataset. The generator report includes coverage
buckets/tags, errors, no-plan count and no-plan rate.
