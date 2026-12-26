# Storage access

- [ ] **Query plans:** Read available plans for representative and skewed parameters. Compare estimated and actual rows where available, multiplying by loop counts. Look for changed scans, joins, sorts, and spills. Flag missing evidence rather than executing mutating queries.
- [ ] **Index selectivity:** Compare filters and ordering with index key order and value distribution. How much of the data must be visited for common and worst-case values?
- [ ] **Read amplification:** Count round trips, rows, and bytes fetched per result as page size and related records grow. Look for per-item queries and filtering after retrieval.
- [ ] **Write amplification:** Count index updates, derived records, and repeated rewrites per logical change. Weigh faster reads against added write cost at the expected traffic mix.
