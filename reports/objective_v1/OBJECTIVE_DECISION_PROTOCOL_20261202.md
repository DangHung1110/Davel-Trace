# Decision protocol: v1 versus E4 on the shared pipeline

Run directory: external DATA/eval/objective_decision_shared_20261202.
No runtime or generator source changes; the frozen Kaggle teacher run is untouched.

## Design fixed before results

- Same 259 held-out and 30 gold requests, balanced structural profile.
- Same shared preparation, danang-v2, PATM model, fixed 30 C / zero rain, HYBRID,
  candidate cap 40, one solver worker and deterministic budget 5 per call with
  60 s wall safety. Both weights have search_scale=1.2. Python hash seed 0.
- Run v1 then E4, at most two solver processes; recycle workers every 16 requests.
- Learned filter and pointer disabled. Never overwrite existing raw results.
- Historical E4 calibration used 40 request IDs from the held-out family. Separately
  report the overlapping requests and those outside the recorded E4 calibration;
  do not call the entire historical held-out set untouched validation. This split
  is recorded before inspecting any E4 outcomes in the new run.
- Hash prepared inputs for every request. Record actual solver pool separately:
  E4's candidate reservations are part of the existing E4 package, not a pure
  coefficient-only ablation.

## Outcomes

1. Report planned/gate-pass/no-plan counts over ALL requests. Do not score empty
   plans as zero soft violations. List every feasibility regression by request ID.
2. Apply the same E4 rule observer to both completed plans: repeat/time-window/meal/
   vegetarian counts, stops, ride, start/end slack. Also compare quality on the
   intersection where BOTH arms have a plan, to expose survivorship effects.
3. Ride-cap headline is total matrix ride (including transfers and required legs)
   greater than pace cap 60/90/120, with strict >. Report discretionary penalty
   separately; do not use each objective's native ride_cap feature as the headline.
4. Report p50/p95 wall solve latency with fixed solver work limits. Do not compare
   native v1 J and native E4 J as though they were one quality scale.
5. Generate blind sheets only for differing plans, two swapped independent passes,
   headings exactly ## Pk-pass and separate keys. Sonnet subscription CLI only;
   retain raw/model provenance, no substitute labels if quota/auth fails.
6. After solver arms, a fixed-weather real HTTP pilot checks default API behavior
   (10 gold standard + first 3 diverse per variant) sequentially, one server at a
   time, with unchanged schema contract. HTTP pilot latency is not a full SLA test.

## Decision boundary

Evaluate feasibility first, then quality improvements and regressions, then latency.
Report material trade-offs rather than selecting by the objective's own score or
silently dropping failures. Recommend whether the provisional E4 target is confirmed
on current inputs; do not change weights to fit this test. A clear hard-gate or
request-satisfaction regression needs diagnosis before default activation.

The user's running teacher data already uses frozen E4. This evaluation provides
evidence for the runtime objective decision; it does not enable learned models or
claim completed full Kaggle training.
