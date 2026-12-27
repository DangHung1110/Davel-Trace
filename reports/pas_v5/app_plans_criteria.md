# PaS v5 for new plans in the app

## What changes

New plans created through `/v1/trips/{id}/planning-requests` now use PaS v5.
The app keeps its fast budget (0.85 per solve, 0.45 per refill, 7 s wall): PaS only
adds its region and never shortens that budget. Replans keep PaS off. The plain
`/v1/itinerary` path is unchanged.

`DAVEL_PAS_APP=off` turns PaS off for app plans only. `DAVEL_PAS_MODE=off` still
turns it off everywhere. Both are read from the process environment, not `BE/.env`.

Places picked by a travel group (`soft_poi_weights`) never enter S0, because the
model was trained without that input.

## Evidence: R14 (2026-12-19)

115 requests, 3 plan types, app fast budget, PaS on against PaS off. Criteria were
frozen before the first solve.

| Measure | PaS on | PaS off |
|---|---|---|
| Better score, of 306 pairs (141 ties) | 136 | 29 |
| Plans more than 10% worse than the other side | 8 | 65 |
| Plans returned | 308 | 310 |
| Restaurant days lost / gained with PaS | 3 | 3 |

Mean relative score change +16.5%; median time ratio 0.976.

**R14 did not pass its frozen criteria.** Two overall checks failed: 8/306 = 2.6% of
plans were more than 10% worse (limit 2%), and PaS returned 2 fewer plans (limit 0).
Several subgroups failed too, including GPS starts with the experience profile.
The thresholds were not changed. The team turns PaS on as an explicit trade-off.

## Not measured

- Group trips with `soft_poi_weights`.
- Replans through the app path.
