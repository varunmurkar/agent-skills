# Design and correctness

- [ ] **DRY:** Compare all paths enforcing the changed rule. Can validation, calculation, and presentation now disagree for the same input? Distinguish shared rules from coincidentally similar code.
- [ ] **SOLID:** Identify who owns the decision. Does the change force unrelated callers to change, depend on implementation details, or handle exceptions to an existing contract?
- [ ] **Implicit state machines:** List reachable combinations of flags, nullable fields, and statuses. Trace duplicate, late, cancelled, and out-of-order events. Can terminal states reopen or required steps be skipped?
- [ ] **Magic values:** Trace thresholds, units, sentinels, and defaults to their source. Check whether zero, missing, and empty values mean different things across boundaries.
- [ ] **Logic and recovery:** Compare old and new results just below, at, and above each changed boundary. Check early returns and partial failures for skipped cleanup or unintended side effects.
