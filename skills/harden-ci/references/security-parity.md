# CI security parity

| Repository configuration | Authoritative CI and merge gate | Secondary forge |
| --- | --- | --- |
| GitHub-only | GitHub Actions and GitHub PR checks | None |
| GitHub-primary | GitHub Actions and GitHub PR checks | Passive GitLab mirror |
| GitLab-only | GitLab CI and GitLab MR pipelines | None |
| GitLab-primary | GitLab CI and GitLab MR pipelines | Passive GitHub mirror |

Confirm ownership from forge settings, workflow runs, and the release and mirror configuration. Remote names do not prove ownership. Verify visibility, plan, version, runners, and quota. For a mirror, check that a representative sync produces no duplicate pipelines, publication, dependency updates, or notifications. A shared CI repository may need distinct forge-specific contract checks for the reusable interfaces it publishes.

## Choose replacements by coverage

Inventory current tests, lint, builds, contract checks, and security controls. Record each check's inputs, trigger, trust boundary, failure behavior, and replacement. Start with the [GitHub Actions](github-actions.md) or [GitLab CI](gitlab-ci.md) reference. Map individual relevant [zizmor audits](https://docs.zizmor.sh/audits/) to policy, runtime, or forge settings checks; a scanner name is not a coverage claim.

Verify upstream behavior and free OSS availability. Look for independent adoption or community endorsement, such as a maintained [MegaLinter integration](https://github.com/oxsecurity/megalinter) or use in an established project. Treat popularity as adoption evidence, not proof of suitability. Prefer native controls and existing shared CI; add project-specific policy only for uncovered requirements.

Add applicable controls that close gaps: [Hadolint](https://github.com/hadolint/hadolint) for Dockerfiles, [Semgrep CE](https://semgrep.dev/docs/semgrep-ce-languages) with vetted Python and TypeScript rules, scheduled vulnerability scans, and CI policy regression tests. Keep reusable implementations in the [shared CI catalog](../SKILL.md#shared-ci-catalog) and caller settings and credentials in each consuming repo.

## Prove gates before cutover

- Run replacements on representative revisions before retiring predecessors. Verify good inputs pass and controlled bad inputs fail. Use isolated fixtures or a sandbox project for event tests so comparisons cannot duplicate production runs, releases, or notifications.
- Test changes that unpin an image or include, allow unsafe publishing, cross a trust boundary, disable or skip a mandatory job, or swallow a scanner error. Test the effective configuration, including inherited jobs and rules. Use trusted review or verification for changes to the gate itself.
- Verify merge enforcement on the candidate revision. A failing, missing, or skipped mandatory check must prevent merge. On GitLab, review **Pipelines must succeed**, skipped-pipeline handling, job rules, and the MR pipeline selected for mergeability. A successful pipeline is insufficient if it omitted a required job. Where a free plan cannot enforce a requirement, report it as a blocker and keep the predecessor in place.
- Verify out-of-band settings with a trusted audit, including credentials, protected refs, runner and cache isolation, schedules, and integrations. Record the revision, event, expected outcome, actual result, and any inaccessible settings.

## Acceptance criteria

1. Preserve every existing application test, lint, build, and contract check.
2. Preserve security coverage when retiring either CI system.
3. Mandatory security checks block; no permanent `allow_failure`, `continue-on-error`, or equivalent.
4. No broad scanner suppressions. Document any justified exception narrowly, with evidence.
5. No weakened assertions to make a pipeline pass.
6. No duplicate execution or notifications on either forge after cutover.
7. No required paid tooling or paid-only enforcement.
8. Verify every replacement gate before retiring its predecessor. Report skipped, inaccessible, and unsupported checks as unresolved.
