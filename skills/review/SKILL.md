---
name: review
description: >
  Run quality gates and review committed or uncommitted code before merge.
  Use for "review", "/review", "code review", "review the diff", "review staged",
  "review uncommitted", "review last commit", "review against develop",
  "review this PR", "review this MR", and triage of existing review comments.
---

# Review

Review is read-only unless the user requests fixes or posting comments. Reuse skills and references already loaded; load only missing guidance relevant to this diff.

## 1. Establish scope

Honor explicit paths, revisions, and exclusions. For a bare review, infer scope from context and repository state. Ask only if plausible scopes would produce materially different reviews.

| Request | What to inspect |
| --- | --- |
| `review uncommitted` | Inspect `git diff --cached` and `git diff` separately, plus the contents of files listed by `git ls-files --others --exclude-standard`. |
| `review staged` | Index vs HEAD (`git diff --cached`); read staged contents, not later edits. |
| `review last commit` | The change introduced by HEAD (`git show --diff-merges=first-parent HEAD`). |
| `review against develop` | `git diff develop...HEAD` (merge base to HEAD). Substitute the requested base; exclude local edits. |
| PR or MR | Resolve the actual target and head using the forge diff or CLI. Do not assume the current checkout matches. |

## 2. Run gates in order

Use repository commands and CI policy. Reuse prior local or CI results only when they cover the reviewed snapshot, configuration, and scope. Run missing or stale checks against that snapshot, isolated from unrelated edits. Never overwrite local work or expose credentials to untrusted code.

1. **Deterministic checks.** Use `engineering-core/references/verification-core.md` in check-only mode, or run lint, format checks, and targeted tests if that reference is absent. Include required type and build checks. For example, for Bun 1.5 projects, use `bun lint`, `bun fmt --check`, `bun check`, and `bun test` as applicable.
2. **OSS scans.** Run applicable scanners with project rules, e.g. Semgrep CE for source, zizmor for GitHub Actions, Gitleaks for secrets, or Trivy for dependencies and images. Check that scan inputs include the requested changes, especially untracked files.

Record failed, unavailable, or unsafe checks as gaps, not passes. Continue independent checks and review where possible.

## 3. Review behavior

Trace changed paths through callers, data, and tests. Compare before and after against project conventions, invariants, and any requested spec. Load only the checklists whose behavior changes, not every checklist associated with the file type. Multiple or no checklists may apply. A missing pattern alone is not a finding.

| Changed behavior | Checklist |
| --- | --- |
| Business rules, responsibilities, state transitions, defaults | `references/design.md` |
| Hot paths, fan-out, concurrency limits, resource pools | `references/performance.md` |
| Dependency failures, deadlines, retries, fallbacks | `references/resilience.md` |
| Transaction boundaries, concurrent writes, visibility guarantees | `references/consistency.md` |
| Queries, indexes, data access patterns | `references/storage.md` |
| Routing, partition ownership, replicas | `references/distribution.md` |
| Event publication, delivery, replay | `references/messaging.md` |
| Cache keys, freshness, eviction, refill | `references/caching.md` |
| Service objectives, error budgets, telemetry, trace propagation | `references/observability.md` |

Use the relevant specialist for depth, not a second broad review: `security-audit` for security findings, `security-best-practices` for requested hardening, `harden-ci` for CI trust changes, or the matching domain skill for framework or database specifics.

## 4. Verify and report

Apply `references/review-triage-core.md` to candidate findings, scanner results, and existing comments. Report verified findings first, highest impact first, using `references/comment-style.md`. If none, say so. State scope, checks run or reused, blockers, and residual uncertainty. Do not edit files, create TODOs, or publish feedback as part of a review alone.
