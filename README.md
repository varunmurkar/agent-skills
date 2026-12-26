# Agent Skills

Reusable agent skills and companion instruction files for Codex, Claude Code, Cursor, OpenCode, Pi, and other agents compatible with the `.agents` standard.

## Included skills

Repository-owned skills (checked in):

Core workflow:

- `engineering-core` — shared engineering standards and verification
- `backend` — application logic, APIs, and persistence
- `frontend` — UI components, styling, and interactions
- `testing` — test design, coverage, and failure diagnosis
- `review` — quality gates and code review for local changes, commits, branches, PRs, and MRs

Security and platform:

- `security-best-practices` — secure coding guidance by language and framework
- `harden-ci` — security audits, hardening, and CI bootstrap with local hooks and API contract generation for GitHub Actions and GitLab CI

Documentation:

- `find-docs` — current documentation, API references, and examples

Third-party skills (fetched from their owner repositories at install time):

- Cloudflare: `security-audit`
- Supabase: `supabase`, `supabase-postgres-best-practices`
- shadcn: `shadcn`
- Railway: `use-railway`
- Modern Web Guidance: `modern-web-guidance`, `chrome-extensions` (fetched from the published
  `GoogleChrome/modern-web-guidance` repo, built from `GoogleChrome/modern-web-guidance-src`)
- Ponytail: `ponytail`, `ponytail-review`, `ponytail-audit`, `ponytail-debt`, `ponytail-task-to-pr`.
  `ponytail-help` and `ponytail-gain` are not installed.
- Caveman: `caveman`, `caveman-commit`, `investigate-first`, `lean-build`,
  `migration`, `safe-refactor`, `surgical-patch`, `verify-and-stop`

## Install

Clone this repository, then run the installer from the repo root. Third-party
skills are fetched with `npx skills add` in a temporary workspace, using a pinned
Skills CLI and explicit skill names. The installer handles local collisions;
weekly updates still require approval. No third-party plugins are installed for
Modern Web Guidance or Ponytail.

```bash
./scripts/install-agent-skills.sh --scope project --tool all
```

Restart your agent to pick up new or updated skills.

The script supports two scopes:

- `--scope project`: install into the current repo so the whole team can commit and share the setup.
- `--scope user`: install into your user-level config for personal reuse across repositories.

`--tool` selects agent-specific extras, not where the skills are stored. For
Pi and OpenCode together, use `--tool opencode`; Pi needs no extra setup.

```bash
./scripts/install-agent-skills.sh --scope project --tool codex
./scripts/install-agent-skills.sh --scope user --tool claude,opencode --weekly-updates
./scripts/install-agent-skills.sh --scope project --tool cursor --skill backend,frontend
```

User installs are offered optional weekly update checks for third-party skills.
Use `--weekly-updates` to enable them unattended, or `--no-weekly-updates` to
skip the prompt. The updater notifies through Omarchy on updates and opens a
terminal diff review where each update is installed only after approval.

The installer is intentionally interactive when it finds local collisions.

- Skill and Cursor rule collisions: choose `rename`, `replace`, or `skip`.
- Existing `AGENTS.md` collisions: choose `companion`, `replace`, or `skip`.

`companion` keeps the incumbent file and installs agent-skills guidance into a generated companion file, then wires the incumbent file to load it.

Claude `CLAUDE.md` is always a symlink to the available canonical `AGENTS.md`; existing files are backed up to `CLAUDE.md.backup<datestamp>` first.

## What gets installed

Skills are installed once into the shared `.agents` standard location:

- project: `<repo>/.agents/skills/<skill>/SKILL.md`
- user: `~/.agents/skills/<skill>/SKILL.md`
- guidance: `AGENTS.md` (project) and `~/.agents/AGENTS.md` (user)

Codex, OpenCode, Pi, and Cursor's Agents Window read the shared skills directly.
When Claude Code is selected, the installer adds compatibility symlinks:

- project: `.claude/skills/<skill>` -> `../../.agents/skills/<skill>`
- user: `~/.claude/skills/<skill>` -> `~/.agents/skills/<skill>`

Skills CLI telemetry is disabled for every fetch. For Modern Web Guidance,
the installer sets `"telemetry": false` in `<repo>/.mwgrc` (project) or
`~/.mwgrc` (user), preserving other config keys. It stops rather than
rewriting an invalid config or a symlink target.

Legacy `.opencode/skills/` copies and per-skill Cursor rules are not deleted
automatically. Remove old installer-generated copies you no longer need to
avoid shadowing shared skills.

With weekly updates enabled, user installs also place:

- `~/.local/bin/agent-skill-updates`
- `~/.config/systemd/user/agent-skill-updates.service`
- `~/.config/systemd/user/agent-skill-updates.timer`

The timer checks installed third-party skills weekly. Make sure Node.js and
`npx` are on the systemd user manager's `PATH`. Staged updates live under
`~/.local/state/agent-skill-updates/`. To open the review TUI manually, run
`agent-skill-updates tui`; to check without waiting for the timer, run
`agent-skill-updates check`.

## Cost-effective agents

The installer also installs a read-only OpenCode `explore` agent using
`ollama-cloud/deepseek-v4.1-flash` and Trail's read-only search commands:

- user: `~/.config/opencode/agents/explore.md`
- project: `.opencode/agents/explore.md`

Project configuration overrides the user-level agent.

## Notes

- Fetching third-party skills and running the updater require Python 3, Git, Node.js 22.20+, `npx`, and network access.
- User installs add the Trail CLI (`@trailhq/trail-code`) if missing. Trail needs `trail init` per repository.
- User installs fetch the latest stable `@caveman-ai/cli` from npm and turn its telemetry off. They do not enable Caveman hooks or change existing agent routing: the current upstream bootstrap no longer supports a runtime-only install that skips skills.
- Project installs never enable the weekly timer.
- Repository-owned skills live under `skills/`; third-party skill allowlists are in `scripts/agent_skill_updates.py` and shared by the installer and updater.
- Run `python3 scripts/test_agent_skill_updates.py` to test the fetcher and updater.

## License

Released under the [MIT License](LICENSE).
