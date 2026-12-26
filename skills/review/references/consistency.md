# Transactions and concurrency

- [ ] **ACID:** Name the invariant and the writes that must commit together. Trace rollback, concurrent transactions at the actual isolation level, and a crash after success is acknowledged.
- [ ] **Strong vs eventual consistency:** Which reads must see a completed write immediately? Trace a stale read into the next decision, especially if that decision causes another write.
- [ ] **BASE:** Where temporary divergence is allowed, identify the convergence mechanism. Check how conflicting updates, delayed propagation, and failed reconciliation affect the permitted staleness window.
- [ ] **Optimistic locking:** Interleave two updates using the same version. Is the version check atomic with the write? Does the losing caller detect the conflict and recompute from fresh state?
- [ ] **Pessimistic locking:** Compare lock order and duration across competing paths. Check for unlocked gaps, remote calls while holding locks, and safe recovery from deadlocks or lock timeouts.
