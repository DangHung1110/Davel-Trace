# Opt-in PaS v4 HTTP planning

Ship the supplied schema-2 v4 model while keeping PaS off by default. POST itinerary may use nominal det3 only when PaS successfully constrains its main search. Off, failed scoring/loading and skipped regions retain nominal det5. Replanning remains unchanged and must not apply PaS. Preserve objective v1 and existing diversity behavior. Do not ship polish or enable GPS-specific gating.

Acceptance: byte-exact candidate SHA9019c9ad..., v3 removed from this branch; off parity against origin/main; applied/failure/skipped budgets tested; replan isolation; full unit suite green. Evaluate real loopback HTTP with three profiles on frozen fresh G1/G2/G3 requests, reporting all predefined criteria and GPS/preference behavior honestly. No push, PR, default enablement or model retraining.
