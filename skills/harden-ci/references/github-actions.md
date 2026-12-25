# GitHub Actions

- Run existing `actionlint`, ShellCheck, and `zizmor` checks. Use online zizmor audits with an authorized token if available; report omissions otherwise. Review auto-fixes before applying. For uncovered findings use the [zizmor audit docs](https://docs.zizmor.sh/audits/).
- Start with workflow `permissions: {}` and grant required permissions per job, including reusable workflow callers. Check actual action requirements. Use [permission mappings](permission-mappings.md) where relevant.
- Pin third-party actions and reusable workflows to full source commit IDs. Use `pinact run --min-age 7` for routine updates; review the diff. Keep tag comments accurate.
- Use Dependabot where it fits; see [cooldown](rule-dependabot-cooldown.md). Keep security updates enabled and immediate. Reuse existing lint jobs and local CI entry points; add checks only for a gap.
- Require approval for all external contributors on public repositories. Test a new fork revision and integrations separately. Keep review dispatch separate from untrusted checkout, including `pull_request_target`.
- Read only `rule-<audit>.md` for the finding. Fix where possible. Suppress narrowly with evidence: `# zizmor: ignore[rule-name] -- why the project is safe`.
