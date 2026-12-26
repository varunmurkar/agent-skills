# Latency and load

- [ ] **p95 / p99 latency:** Compare the same operation, payload mix, concurrency, and measurement window. Include queue and acquisition time. Do not infer percentiles from averages or claim an unmeasured regression.
- [ ] **Tail latency amplification:** Count serial waits and parallel calls on the critical path. If completion waits for every branch, trace the effect of one slow dependency as fan-out grows.
- [ ] **Connection pooling:** Multiply pool limits by peak instance count and compare with downstream capacity. Check acquisition deadlines and release on errors and cancellation.
- [ ] **Backpressure:** Follow a burst into a slow consumer. Where does queued work accumulate, what bounds it, and how does saturation reach producers?
- [ ] **Rate limiting:** Check the limiting key, window, burst allowance, and scope across instances. Can one caller starve others or bypass limits by spreading requests?
