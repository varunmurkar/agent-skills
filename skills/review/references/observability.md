# Service objectives and diagnostics

- [ ] **SLOs:** Map the changed user journey to the measured success and latency indicators. Are timeouts, partial responses, and fallback results counted according to the service contract?
- [ ] **Error budgets:** Compare projected failures or slow requests with the remaining allowance over the objective window. Check whether retries hide user-visible failures or inflate failure counts.
- [ ] **Correlation IDs:** Follow one request through logs, downstream calls, queued jobs, and retries. Can operators distinguish attempts while linking them to the same operation?
- [ ] **Tracing:** Check propagation across asynchronous boundaries and fan-out. Do spans capture waiting, failures, and cancellation without exposing sensitive payloads or adding unbounded metric labels?
