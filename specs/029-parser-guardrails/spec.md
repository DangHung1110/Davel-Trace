# Parser topic and injection guardrails

Both optional extraction paths classify topic without giving the model authority
over planning or place IDs. Empty extraction (including deterministic areas)
is off-topic even if the model claims travel. A negative flag with real trip
content keeps review and adds one Vietnamese unresolved note. Assumptions,
uncertainties and saved context do not count as extracted trip content.
Region-only text remains useful content. Zero budget is valid content.

Keep existing response shapes; app off-topic retains a new proposal UUID and
provider metadata, empty proposal sections, and the specified Vietnamese message.
Legacy off-topic returns200 and empty clarification/assumption/preference lists.
Both paths sanitize credentials and bound trimmed text to3–4000 before the LLM.
Untrusted text cannot grant catalog authority: app IDs are locally resolved;
legacy retains ordinary name slots and rejects explicit provider-ID syntax.
