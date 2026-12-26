# Bootstrap CI and local checks

Use this checklist when asked to set up CI and local checks, not for read-only audits.

## Inventory and wire up applicable checks

1. Read the project's guidance, manifests, lockfiles, API routes, CI config, and check commands. Inspect the effective Git hook configuration (`git config --show-origin --get core.hooksPath` and the repository hooks directory when unset) and any hook manager. Record what runs locally, what runs in CI, and what's missing. Use [CI security parity](security-parity.md) to identify the authoritative forge and preserve existing gates. Don't activate CI on a passive mirror.
2. Read the README and available components in the supplied `telchar-ci` checkout (e.g. `~/Work/telchar-ci`), or the canonical `telchar-works/ci` repository. Reuse supported components on the active forge, pinned to a full commit SHA. Don't assume a component exists: use the consumer's own checked-in check command in an existing job when no shared component fits. The consumer owns its commands and runtime dependencies; keep reusable, stack-neutral logic in `telchar-ci` and secrets out of it.
3. Put fast, applicable checks in pre-commit (format/lint, staged secret scanning, contract regeneration on relevant changes). Put heavier parity checks in pre-push when practical (tests, types, builds, security scans). CI still enforces the required checks, even if hooks aren't installed or are bypassed. Share check commands rather than reimplementing them inside each hook or job.

## Default HTTP API contracts to OpenAPI

- Skip projects without a relevant HTTP API. Reuse an existing working contract generator and convention; don't add a competing format or parallel check.
- For an HTTP API without contract tooling, default to OpenAPI 3.1. Prefer the framework's native export from routes and runtime models. If it has no native export, use executable route/schema definitions shared with runtime validation and the exporter, migrating existing checks without changing the API. A handwritten second specification serialized to YAML or JSON is not runtime-derived generation. If a runtime-backed generator cannot be added safely in scope, report the gap instead of claiming it is enforced.
- Check in deterministic snapshots and one documented regeneration command. Derive the contract without a running deployment, live credentials, or production data. Preserve the existing methods, requests, responses, and authorization requirements. Include indirect inputs such as shared validators, versioned configuration, generator dependencies and lockfiles when determining which changes can affect the export.
- In CI, regenerate in a clean checkout with locked dependencies and fail on missing, changed, or newly generated untracked snapshots. Print the regeneration command and affected paths with the failure. Don't commit or push generated files from CI.

## Install hooks without changing what gets committed

- Extend the existing hook manager or hook chain; don't replace unrelated hooks or override global `core.hooksPath` silently. If no manager is in use, use repo-owned hook scripts with a documented, repeatable local installation step. Install and verify them in the current checkout when authorized, and document prerequisites for other developers. Never run hooks or installers from unreviewed contributions.
- When API inputs or snapshots are staged, run the same regeneration command as CI. If using the working tree, first stop on unstaged or untracked contract inputs or snapshots that would make it differ from the index. If relevant inputs can't be enumerated safely, run on every commit and require a clean working tree relative to the index for generation. Don't stash, overwrite, or discard unrelated work.
- If regeneration changes a snapshot, leave the generated diff in the working tree and block the commit with instructions to review, stage, and retry. Never auto-stage. Missing tools or generator errors must fail clearly, not silently skip. The local pre-push checks and CI are verification gates, not file repair steps.

## Prove the setup

Run the installed hook and CI check on current snapshots. In a disposable checkout, change a real route or runtime schema without updating the snapshot: CI must reject the drift, and pre-commit must produce a diff and stop without touching the index. Stage the reviewed snapshot and confirm the hook passes and a second regeneration produces no diff. Test a partially staged API change to verify the hook protects unstaged edits, and verify existing hooks still run. Check the required CI job on the active forge before calling the setup complete; report anything not verified.
