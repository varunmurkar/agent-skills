# Partitioning and replication

- [ ] **Sharding keys:** Map common reads and writes to shards. Do missing, mutable, or low-cardinality keys cause scatter reads, misplaced updates, or cross-shard transactions?
- [ ] **Hot partitions:** Estimate peak traffic per key, not just average shard size. Check dominant customers, time-ordered writes, and bursts against a single partition's capacity.
- [ ] **Consistent hashing:** Trace key ownership as nodes join or leave. Can clients with different membership views disagree on the owner during migration? Check reads and writes while data moves.
- [ ] **Replication lag:** Follow a write through replica reads, failover, and catch-up. Can a caller observe an older version, repeat an effect, or lose an acknowledged update?
