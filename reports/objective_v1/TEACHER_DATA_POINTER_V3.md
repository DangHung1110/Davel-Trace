# E4 teacher data: pointer readiness

The v3 teacher rows preserve the pointer supervision in `solution` as ordered
`[poi_id, start, end]` entries. Each row also stores the exact solver `pool`,
request/profile, and the larger `ranked` candidate list. Thus every solution
stop can be checked against the solver pool and its target order and times are
present.

No pointer model is implemented here. Candidate features, travel edges, and
time encodings can be derived from the saved IDs/times and the pinned snapshot;
the rows do not include a precomputed pointer tensor or action mask. Confirm the
pilot reports `solution_in_pool=100%` before starting pointer training.
