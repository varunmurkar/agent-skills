# GitLab CI

- Inspect `.gitlab-ci.yml`, effective includes, protected refs, runner access, and job-token allowlists. Validate expanded YAML with GitLab CI Lint. Read live settings with `glab`; tier and version matter.
- Keep fork pipelines on fork resources. For strict quota control, set `ci_allow_fork_pipelines_to_run_in_parent_project=false`. To test a fork on owner resources, review that exact revision and bring it to a maintainer-controlled, unprivileged branch for a deliberate run. Do not expose protected runners or variables. Check `workflow: rules` and integrations for extra triggers.
- Prefer scoped job tokens, protected variables, and short-lived ID tokens. Keep release jobs on protected refs; isolate caches and artifacts from MR jobs.
- Use existing scanners. Prefer Renovate if GitLab needs an updater. Set `minimumReleaseAge: "7 days"` for ordinary updates; verify supported security alerts bypass that rule.
- Reuse CI/CD components or project includes. Pin to a full commit ID; pin execution images by digest where practical.
