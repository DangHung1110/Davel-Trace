# Converged

Validation on feat/parser-guardrails from origin/main34ed878:

- Focused parser/AI/gateway tests plus legacy parse HTTP contract:140 passed,
  1 dependency deprecation warning,3.41s.
- Complete BE/tests/unit:1903 passed,4 skipped,48 subtests passed,
  4 dependency deprecation warnings,542.80s; exit0.
- The40 fixture cases (15travel/12off-topic/8injection/5mixed) run through
  both interpretation and real in-process legacy HTTP routing with fake LLMs.
- Additional boundaries cover3/4000 text lengths, zero budget, false model flag
  with actual content, region-only content, empty drafts despite saved context,
  secret removal, catalog-backed IDs, explicit provider-ID rejection and422s.
- The optional live evaluator was NOT executed. Its provider allowlist,
  loopback validation and redirect refusal were tested offline by import only.
- git diff --check passed. No FE/dependency/planner changes or push/PR.

Topic flag is non-authoritative: a populated negative draft is reviewed with
one note. Empty refers to extracted trip content including deterministic areas,
never assumptions/unresolved or the saved context. This preserves useful
region-only proposals and avoids turning a saved budget into travel intent.
App IDs originate in verified catalog name resolution; legacy name slots stay
compatible, with explicit provider-ID syntax removed before TripRequest use.
Legacy mixed-topic notes are exposed as unresolved and mirrored in the existing
uncertainties list for clients that render that field.

Test artifacts were written outside the repo under
E:/davel_parser_guardrails_20261219_1/. Existing FE_preview/,tasks/,tmp_reports/
and reports/p0/review_v21_20261119 (1).json were not read, edited or staged.
Only the explicitly requested Spec Kit documents are outside BE.
