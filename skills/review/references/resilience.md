# Failure isolation and recovery

- [ ] **Timeouts:** Fit connection setup, reads, and all attempts inside the caller's deadline. Does cancellation actually stop downstream work and release resources?
- [ ] **Idempotency keys:** Replay the same request concurrently and after a lost response. Check key scope, payload mismatch, retention across the retry window, and the crash gap between effect and recorded result.
- [ ] **Retry with backoff and jitter:** Identify retryable failures. Count attempts across nested clients, check delay caps and jitter, and honor downstream retry hints without exceeding the deadline.
- [ ] **Circuit breakers:** Trace trip, probe, and recovery under sustained failure. Can a failing target block healthy targets or trigger a flood of probes?
- [ ] **Bulkheads:** Saturate one dependency conceptually. Which unrelated requests lose workers, connections, or queue slots?
- [ ] **Graceful degradation:** Verify fallback results remain safe and recognizable as degraded. Check whether fallback load can overwhelm another dependency.
