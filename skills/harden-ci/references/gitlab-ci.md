# GitLab CI

- Inspect `.gitlab-ci.yml`, effective includes, protected refs, runner access, and job-token allowlists. Read live settings with `glab`; tier and version matter. In GitLab-primary mode, verify the GitHub mirror stays passive.
- Keep fork pipelines on fork resources. For strict quota control, set `ci_allow_fork_pipelines_to_run_in_parent_project=false`. To test a fork on owner resources, review that exact revision and bring it to a maintainer-controlled, unprivileged branch for a deliberate run. Do not expose protected runners or variables. Check `workflow: rules` and integrations for extra triggers.
- Prefer scoped job tokens, protected variables, and short-lived ID tokens. Keep release jobs on protected refs; isolate caches and artifacts from MR jobs.
- Reuse CI/CD components or project includes. Pin external project includes and components to full commit IDs; use integrity checks for remote URLs where supported. Pin execution images and services by digest. Verify nested dependencies and effective inherited configuration.

## Blocking checks

| Coverage | GitLab control and proof |
| --- | --- |
| YAML and expressions (`actionlint`) | Run [GitLab CI Lint](https://docs.gitlab.com/api/lint/) in project context against the candidate configuration with its includes. Add [yamllint](https://github.com/adrienverge/yamllint) for YAML hygiene; configure it for GitLab YAML. Dry-run relevant refs and inspect the resulting job list. Verify actual MR, fork, protected push/tag, schedule, and any enabled manual/API or downstream path as applicable. A branch/tag lint dry-run does not model every event. |
| Embedded shell (`actionlint`) | Run [ShellCheck](https://github.com/koalaman/shellcheck) for Bash/sh scripts and embedded commands, including `before_script` and `after_script`. Preserve script boundaries and shell dialect. Verify equivalent coverage with a known failing fixture. |
| Immutable dependencies (`zizmor`) | Block mutable images, services, and external includes with explicit policy checks over source and effective config. [Checkov's GitLab CI rules](https://www.checkov.io/5.Policy%20Index/gitlab_ci.html) can supplement coverage; [its image detection rule](https://github.com/bridgecrewio/checkov/blob/main/checkov/gitlab_ci/checks/job/DetectImagesUsage.py) does not enforce digests. |
| Token permissions and secrets (`zizmor`) | Audit job-token scopes, allowlists and push access, protected/scoped variables, runner isolation, and short-lived identity claims in live settings. Use policy checks for YAML-controlled exposure and [Gitleaks](https://github.com/gitleaks/gitleaks) for committed secrets. Secret scanning cannot prove a job keeps secrets out of logs, artifacts, or untrusted code. |
| Unsafe triggers and publication (`zizmor`) | Check effective workflow/job rules and verify event behavior; untrusted jobs must not publish, deploy, or access privileged resources. Test both permitted and denied paths. |
| Cache and artifact poisoning (`zizmor`) | Keep [protected cache separation](https://docs.gitlab.com/ci/caching/) enabled. Also isolate trusted namespaces and artifact producers from untrusted jobs, including maintainer-triggered runs. Reject cross-trust cache sharing and unsafe fallback keys. |
| Vulnerability detection (Dependabot alerts) | Run [Trivy](https://trivy.dev/) filesystem and built-image scans where applicable, including scheduled scans with current advisory data and one notification route. Verify direct/transitive lockfile and image package coverage against the predecessor. Block findings under the agreed triage policy, and fail on scanner errors. Verify alert routing and remediation separately. |

## Dependency updates

- Use self-hosted [Renovate](https://docs.renovatebot.com/modules/platform/gitlab/) where GitLab needs an updater. Enforce [`minimumReleaseAge`](https://docs.renovatebot.com/key-concepts/minimum-release-age/) of at least seven days for routine updates. Verify release timestamps for each datasource and installer/lockfile enforcement where needed. Prove an ordinary update waits and a security fix installs immediately.
- Renovate's GitHub advisory integration does not apply to GitLab. Its [experimental OSV alerts](https://docs.renovatebot.com/configuration-options/#osvvulnerabilityalerts) have datasource and transitive coverage limits. Prove detection and timely fixes per ecosystem, including automated security update creation if the old setup provided it. A Trivy report alone does not replace that automation.

Use the [shared acceptance criteria](security-parity.md) for merge enforcement and policy regression tests. Keep audit credentials out of untrusted pipelines; verify live settings through a trusted context.
