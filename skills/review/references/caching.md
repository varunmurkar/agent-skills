# Cache correctness and load

- [ ] **Key scope:** Compare requests that should produce different responses. Do identity, permissions, parameters, and representation changes affect the key where necessary?
- [ ] **Cache invalidation:** Trace updates, deletes, and rollbacks through every cached representation. Can a refill started before commit restore stale data after invalidation?
- [ ] **Freshness:** Compare expiry and stale-on-error behavior with the maximum tolerable staleness. Check negative entries after a previously missing record is created.
- [ ] **Cache stampede protection:** Estimate concurrent origin requests when a hot key expires or the cache goes cold. If refreshes are coalesced, what happens to waiters when the refresher fails?
