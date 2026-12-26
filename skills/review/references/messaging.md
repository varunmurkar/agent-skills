# Messaging and replay

- [ ] **Change data capture (CDC):** Trace the snapshot-to-stream handoff and restart from a checkpoint. Can updates or deletes be missed, duplicated, or decoded under the wrong schema?
- [ ] **Outbox pattern:** Check that the business write and event record commit together. Trace a relay crash after publishing but before recording success. Can pending events be lost during cleanup?
- [ ] **At-least-once delivery:** Trace crashes before and after the consumer's side effect and acknowledgment. Check duplicate and out-of-order deliveries, including concurrent processing of the same event.
- [ ] **Dead-letter queues:** Follow a poison message through retry exhaustion, isolation, diagnosis, and replay. Does replay preserve the original identity and avoid repeating successful effects or blocking healthy messages?
