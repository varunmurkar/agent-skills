# agent-skills

Reusable agent skills and companion instruction files for Codex, Claude Code, Cursor, and OpenCode.

## Included skills

Repository-owned skills (checked in):

Core workflow:

- `engineering-core`
- `backend`
- `frontend`
- `testing`
- `pr-review` — PR/code review entrypoint and quality gates

Security and platform:

- `security-best-practices`
- `harden-ci` (GitHub Actions and GitLab CI)

Documentation:

- `find-docs`

Third-party skills (fetched from their owner repositories at install time):

- Cloudflare: `security-audit`
- Supabase: `supabase`, `supabase-postgres-best-practices`
- shadcn: `shadcn`
- Railway: `use-railway`
- Caveman: `caveman`, `caveman-commit`, `investigate-first`, `lean-build`,
  `migration`, `safe-refactor`, `surgical-patch`, `verify-and-stop`

## Install

Clone this repository, then run the installer from the repo root. The installer
fetches third-party skills from their owner repositories instead of keeping
checked-in copies.

```bash
./scripts/install-agent-skills.sh --scope project --tool all
```

The script supports two scopes:

- `--scope project`: install into the current repo so the whole team can commit and share the setup.
- `--scope user`: install into your user-level config for personal reuse across repositories.

You can target one tool or several tools at once:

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

For `--scope user`, skills are installed once into the agent-compatible global
agent directory:

- `~/.agents/skills/<skill>/SKILL.md`
- `~/.agents/AGENTS.md`

Codex and OpenCode read that location directly. Claude Code also gets
compatibility symlinks under `~/.claude/skills/`.

With weekly updates enabled, user installs also place:

- `~/.local/bin/agent-skill-updates`
- `~/.config/systemd/user/agent-skill-updates.service`
- `~/.config/systemd/user/agent-skill-updates.timer`

The timer checks installed third-party skills weekly. Staged updates live under
`~/.local/state/agent-skill-updates/`. To open the review TUI manually, run
`agent-skill-updates tui`; to check without waiting for the timer, run
`agent-skill-updates check`.

### Codex

- Skills:
  - project: `.agents/skills/<skill>/SKILL.md`
  - user: `~/.agents/skills/<skill>/SKILL.md`
- Guidance:
  - global: `~/.agents/AGENTS.md`
  - project: `AGENTS.md`
  - user: `${CODEX_HOME:-~/.codex}/AGENTS.md`

### Claude Code

- Skills:
  - project: `.claude/skills/<skill>/SKILL.md`
  - user: `~/.agents/skills/<skill>/SKILL.md`
  - user compatibility: `~/.claude/skills/<skill>` symlink
- Guidance:
  - global: `~/.agents/AGENTS.md`
  - project: `CLAUDE.md` (symlink to project `AGENTS.md`)
  - user: `~/.claude/CLAUDE.md` (symlink to `~/.agents/AGENTS.md`)

### OpenCode

- Skills:
  - project: `.opencode/skills/<skill>/SKILL.md`
  - user: `~/.agents/skills/<skill>/SKILL.md`
- Guidance:
  - global: `~/.agents/AGENTS.md`
  - project: `AGENTS.md`
  - user: `~/.config/opencode/AGENTS.md`

### Cursor

- Rules generated from the skill content:
  - project: `.cursor/rules/*.mdc`
  - user: `~/.cursor/rules/*.mdc`

The installer also generates a Cursor doctrine rule from the repo root `AGENTS.md`.

## Start using the skills

`harden-ci` replaces `harden-github-actions`. After installing it, remove the old installed copy from skill discovery. Use `harden-ci` for CI security audits or setup; it refreshes a single shared upstream reference on demand.

## Cost-effective agents

The installer also installs a read-only OpenCode `explore` agent using
`ollama-cloud/deepseek-v4.1-flash` and Trail's read-only search commands:

- user: `~/.config/opencode/agents/explore.md`
- project: `.opencode/agents/explore.md`

Project configuration overrides the user-level agent. Restart OpenCode after
installation so it reloads the agent configuration. Run `trail init` in each
repository you want indexed for Trail-backed search.

### Codex

Start Codex from the repo root or any subdirectory covered by the installed scope. Codex can pick up these skills automatically, or you can invoke them directly with `$<skill-name>`.

Examples:

```text
$backend
$testing
```

### Claude Code

Start Claude Code in the target repo after installation. Claude can auto-load the installed skills, and you can invoke them directly with `/<skill-name>`.

Examples:

```text
/backend
/testing
```

### OpenCode

Start OpenCode in the target repo after installation. OpenCode discovers the installed skills and can load them through its native `skill` tool or when they match the request.

Example:

```text
skill("caveman")
```

### Cursor

Open the project in Cursor after installing the generated `.cursor/rules/*.mdc` files. Restart Cursor if the new rules do not appear immediately.

## Notes

- Fetching third-party skills and running the updater require Python 3, git, and network access.
- User installs install the Trail CLI (`@trailhq/trail-code`) through npm when it is missing; Trail requires Node.js 22.3+ (or 20.16+) and `trail init` per repository.
- The Caveman runtime installer uses pinned `v2.3.1` and requires Node.js/npm; third-party skill content is fetched from the owner repositories.
- Project installs never enable the weekly timer; user installs run the Trail CLI install and Caveman's pinned runtime installer.
- The generated project and user guidance rewrites the root `AGENTS.md` skill-path references so they point at the active installed skill path.
- Repository-owned skills live under `skills/`; third-party skills are defined once in `scripts/agent_skill_updates.py` and fetched for both installation and updates.
- Run `python3 scripts/test_agent_skill_updates.py` to test the fetcher and updater.
