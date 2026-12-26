# Verify findings

Confirm each claim against the reviewed revision. Identify the triggering input or event sequence, the changed line, and the observable consequence. Check callers, existing safeguards, and tests for counterevidence. Distinguish regressions from unrelated pre-existing issues.

When triaging feedback, give each item a brief rationale:

- **Accept** — verified and in scope. Recommend the smallest safe correction and how to prove it.
- **Reject** — contradicted by evidence, already addressed, or based on a requirement that does not apply.
- **Defer** — valid but outside scope, or missing decisive evidence. State what remains to check.

Only implement accepted changes when requested. Add regression coverage for behavior changes and rerun affected gates.
