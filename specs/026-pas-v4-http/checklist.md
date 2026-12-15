# Checklist

- [x] Scope/model hash and default-off requirement specified.
- [x] Explicit user instruction overrides checkpoint push/PR requirements.
- [x] No new dependency, polish or GPS guard.
- [x] Unit, parity and HTTP validation mapped to requirements.
- [x] Implementation and full unit suite complete: 1814 passed, 4 skipped; off HTTP parity plain/GPS/resume matches origin/main after generated UUID/timing normalization.
- [x] Requests/criteria frozen; six repeated smoke cases and three outside-GPS checks passed.
- [ ] Full HTTP evaluation: RAM guard stopped at100/150 pairs (G1=60, G2=40, G3=0), recorded472.7MB. No automatic restart. Partial report/JSON saved; full completion requires explicit resume authorization.
