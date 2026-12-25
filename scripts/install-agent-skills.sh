#!/usr/bin/env bash

set -euo pipefail
shopt -s extglob

readonly SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
readonly REPO_ROOT="$(cd -- "${SCRIPT_DIR}/.." && pwd -P)"
readonly SOURCE_SKILLS_DIR="${REPO_ROOT}/skills"
readonly SOURCE_AGENTS_FILE="${REPO_ROOT}/AGENTS.md"
readonly CODEX_HOME_DIR="${CODEX_HOME:-${HOME}/.codex}"
readonly UPDATER_SOURCE="${SCRIPT_DIR}/agent_skill_updates.py"
readonly UPDATER_SERVICE_SOURCE="${SCRIPT_DIR}/agent-skill-updates.service"
readonly UPDATER_TIMER_SOURCE="${SCRIPT_DIR}/agent-skill-updates.timer"
readonly UPDATER_INSTALL_PATH="${HOME}/.local/bin/agent-skill-updates"
readonly SYSTEMD_USER_DIR="${XDG_CONFIG_HOME:-${HOME}/.config}/systemd/user"

AVAILABLE_SKILLS=()
EXTERNAL_SKILLS=()
INSTALL_SKILLS=()

SCOPE=""
PROJECT_ROOT_INPUT="${PWD}"
REQUESTED_TOOLS=()
REQUESTED_SKILLS=()
REPLACE_ALL=false
WEEKLY_UPDATES=""

TMP_DIR="$(mktemp -d)"
readonly EXTERNAL_SKILLS_DIR="${TMP_DIR}/external-skills"
readonly GENERATED_AGENTS_FILE="${TMP_DIR}/AGENTS.md"
trap 'rm -rf -- "${TMP_DIR}"' EXIT

info() {
  printf '[install-agent-skills] %s\n' "$*"
}

warn() {
  printf '[install-agent-skills] %s\n' "$*" >&2
}

die() {
  warn "$*"
  exit 1
}

usage() {
  cat <<'EOF'
Install the repository's agent skills for Codex, Claude Code, Cursor, and OpenCode.

Usage:
  scripts/install-agent-skills.sh --scope <project|user> [options]

Options:
  --scope <project|user>       Required. Install into the current project or the current user profile.
  --tool <name[,name...]>      Tool target(s): codex, claude, cursor, opencode, all.
                               Defaults to all.
  --skill <name[,name...]>     Local skill subset to install. Defaults to all repository skills.
  --project-root <path>        Project root for --scope project. Defaults to the current directory.
  --replace-all                Replace existing skills, instruction files, rules, and plugins without prompting.
  --weekly-updates             For --scope user, install the weekly skill update timer and notification review TUI.
  --no-weekly-updates          Skip the weekly update prompt and setup.
  -h, --help                   Show this help text.

Examples:
  scripts/install-agent-skills.sh --scope project --tool all
  scripts/install-agent-skills.sh --scope user --tool codex,claude --weekly-updates
  scripts/install-agent-skills.sh --scope project --tool cursor --skill backend,frontend

Notes:
  - Third-party skills are fetched with the skills CLI (Node.js 22.20+ and npx).
  - Skills go in .agents/skills for the selected scope, with Claude compatibility links when requested.
  - Pi and other compatible agents discover the shared skills without a separate target.
  - The script prompts before replacing, renaming, or skipping collisions unless --replace-all is set.
  - Codex/OpenCode installs also wire in adapted AGENTS.md guidance.
  - Claude installs link CLAUDE.md to the canonical AGENTS.md guidance.
  - Cursor installs generate a doctrine rule, not copies of the skills.
  - Skills CLI, Modern Web Guidance, and Caveman CLI telemetry are disabled.
  - User installs are offered optional weekly update checks for third-party skills.
EOF
}

fetch_external_skills() {
  command -v python3 >/dev/null 2>&1 || die "python3 is required to fetch upstream skills."
  command -v npx >/dev/null 2>&1 || die "Node.js 22.20+ and npx are required to fetch upstream skills."
  [[ -f "${UPDATER_SOURCE}" ]] || die "Missing updater script: ${UPDATER_SOURCE}"
  mkdir -p -- "${EXTERNAL_SKILLS_DIR}"
  info "Fetching third-party skills from upstream repositories."
  python3 "${UPDATER_SOURCE}" fetch --dest "${EXTERNAL_SKILLS_DIR}"
  mapfile -t EXTERNAL_SKILLS < <(find "${EXTERNAL_SKILLS_DIR}" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' | sort)
  ((${#EXTERNAL_SKILLS[@]} > 0)) || die "No upstream skills were fetched."
}

skill_source_dir() {
  local name="$1"
  if [[ -d "${EXTERNAL_SKILLS_DIR}/${name}" ]]; then
    printf '%s\n' "${EXTERNAL_SKILLS_DIR}/${name}"
  elif [[ -d "${SOURCE_SKILLS_DIR}/${name}" ]]; then
    printf '%s\n' "${SOURCE_SKILLS_DIR}/${name}"
  else
    die "Missing source skill: ${name}"
  fi
}

prompt_weekly_updates() {
  local response

  if [[ -n "${WEEKLY_UPDATES}" ]]; then
    if [[ "${WEEKLY_UPDATES}" == "true" && "${SCOPE}" != "user" ]]; then
      die "--weekly-updates requires --scope user."
    fi
    return 0
  fi
  WEEKLY_UPDATES=false
  [[ "${SCOPE}" == "user" ]] || return 0
  [[ -t 0 ]] || return 0
  read -r -p "Install weekly third-party skill update checks (desktop notification + review TUI)? [y/N]: " response || true
  case "${response,,}" in
    y|yes) WEEKLY_UPDATES=true ;;
  esac
}

install_weekly_updater() {
  if [[ "${WEEKLY_UPDATES}" != "true" ]]; then
    return 0
  fi
  [[ -f "${UPDATER_SOURCE}" ]] || die "Missing updater script: ${UPDATER_SOURCE}"
  [[ -f "${UPDATER_SERVICE_SOURCE}" ]] || die "Missing updater service: ${UPDATER_SERVICE_SOURCE}"
  [[ -f "${UPDATER_TIMER_SOURCE}" ]] || die "Missing updater timer: ${UPDATER_TIMER_SOURCE}"

  mkdir -p -- "${HOME}/.local/bin" "${SYSTEMD_USER_DIR}"
  install -m 0755 "${UPDATER_SOURCE}" "${UPDATER_INSTALL_PATH}"
  install -m 0644 "${UPDATER_SERVICE_SOURCE}" "${SYSTEMD_USER_DIR}/agent-skill-updates.service"
  install -m 0644 "${UPDATER_TIMER_SOURCE}" "${SYSTEMD_USER_DIR}/agent-skill-updates.timer"
  info "Installed weekly updater at ${UPDATER_INSTALL_PATH}."

  if command -v systemctl >/dev/null 2>&1 && systemctl --user daemon-reload >/dev/null 2>&1; then
    if systemctl --user enable --now agent-skill-updates.timer >/dev/null 2>&1; then
      info "Enabled weekly agent skill update timer."
      systemctl --user start agent-skill-updates.service >/dev/null 2>&1 || \
        warn "Initial check failed; see journalctl --user -u agent-skill-updates.service."
    else
      warn "Could not enable agent-skill-updates.timer; enable it manually after the session starts."
    fi
  else
    warn "systemd user manager unavailable; enable agent-skill-updates.timer manually."
  fi
}

install_opencode_explore_agent() {
  local target_file
  local action

  if [[ "${SCOPE}" == "user" ]]; then
    target_file="${HOME}/.config/opencode/agents/explore.md"
  else
    target_file="${PROJECT_ROOT}/.opencode/agents/explore.md"
  fi

  mkdir -p -- "$(dirname -- "${target_file}")"
  if [[ -e "${target_file}" ]]; then
    if [[ "${REPLACE_ALL}" == "true" ]]; then
      cp -- "${REPO_ROOT}/agents/opencode/explore.md" "${target_file}"
      info "Replaced OpenCode explore agent at ${target_file}."
    else
      ensure_interactive
      read -r -p "OpenCode explore agent already exists at ${target_file}. Replace? [y/N]: " action
      if [[ "${action,,}" == "y" || "${action,,}" == "yes" ]]; then
        cp -- "${REPO_ROOT}/agents/opencode/explore.md" "${target_file}"
        info "Replaced OpenCode explore agent at ${target_file}."
      else
        info "Skipped OpenCode explore agent at ${target_file}."
      fi
    fi
  else
    cp -- "${REPO_ROOT}/agents/opencode/explore.md" "${target_file}"
    info "Installed OpenCode explore agent at ${target_file}."
  fi
}

install_native_core() {
  local url="https://raw.githubusercontent.com/JuliusBrussee/caveman/main/skills/native/native-core.md"

  info "Installing native-core.md to ${CANONICAL_SKILLS_DIR}."
  curl -fsSL "${url}" -o "${TMP_DIR}/native-core.md"
  mv -T -- "${TMP_DIR}/native-core.md" "${CANONICAL_SKILLS_DIR}/native-core.md"
}

install_trail_cli() {
  if command -v trail >/dev/null 2>&1; then
    info "Trail CLI already installed at $(command -v trail)."
    return
  fi
  command -v npm >/dev/null 2>&1 || \
    die "Trail CLI is required for repository search; install Node.js/npm (22.3+ or 20.16+) and rerun."
  info "Installing Trail CLI (@trailhq/trail-code)."
  npm install -g @trailhq/trail-code
  command -v trail >/dev/null 2>&1 || \
    die "Trail installed, but trail is not on PATH. Add npm's global bin directory to PATH and rerun."
}

install_caveman_cli() {
  local npm_prefix
  # The upstream bootstrap no longer honors --skip-skills. Install just the CLI.
  info "Installing the latest Caveman CLI (@caveman-ai/cli)."
  npm install --global --ignore-scripts @caveman-ai/cli@latest
  npm_prefix="$(npm prefix --global)"
  DO_NOT_TRACK=1 "${npm_prefix}/bin/caveman" telemetry off
}

trim() {
  local value="$1"
  value="${value##+([[:space:]])}"
  value="${value%%+([[:space:]])}"
  printf '%s\n' "${value}"
}

array_contains() {
  local needle="$1"
  shift
  local item
  for item in "$@"; do
    if [[ "${item}" == "${needle}" ]]; then
      return 0
    fi
  done
  return 1
}

push_unique() {
  local value="$1"
  local -n array_ref="$2"
  if ! array_contains "${value}" "${array_ref[@]}"; then
    array_ref+=("${value}")
  fi
}

split_csv_into_array() {
  local csv="$1"
  local destination="$2"
  local IFS=','
  local parts=()
  read -r -a parts <<< "${csv}"
  local item
  for item in "${parts[@]}"; do
    item="$(trim "${item}")"
    [[ -n "${item}" ]] || continue
    push_unique "${item}" "${destination}"
  done
}

validate_scope() {
  case "${SCOPE}" in
    project|user) ;;
    *) die "--scope must be project or user." ;;
  esac
}

validate_tool() {
  case "$1" in
    codex|claude|cursor|opencode|all) ;;
    *) die "Unknown tool: $1" ;;
  esac
}

validate_skill() {
  if ! array_contains "$1" "${AVAILABLE_SKILLS[@]}"; then
    die "Unknown skill: $1"
  fi
}

discover_available_skills() {
  local skill_dir
  local discovered=()

  [[ -d "${SOURCE_SKILLS_DIR}" ]] || die "Missing source skills directory: ${SOURCE_SKILLS_DIR}"

  for skill_dir in "${SOURCE_SKILLS_DIR}"/*; do
    [[ -d "${skill_dir}" ]] || continue
    [[ -f "${skill_dir}/SKILL.md" ]] || continue
    discovered+=("$(basename -- "${skill_dir}")")
  done

  ((${#discovered[@]} > 0)) || die "No installable skills found under ${SOURCE_SKILLS_DIR}"
  mapfile -t AVAILABLE_SKILLS < <(printf '%s\n' "${discovered[@]}" | sort)
}

validate_requested_inputs() {
  local item

  for item in "${REQUESTED_TOOLS[@]}"; do
    validate_tool "${item}"
  done

  for item in "${REQUESTED_SKILLS[@]}"; do
    validate_skill "${item}"
  done
}

resolve_project_root() {
  [[ -d "${PROJECT_ROOT_INPUT}" ]] || die "Project root does not exist: ${PROJECT_ROOT_INPUT}"
  (cd -- "${PROJECT_ROOT_INPUT}" && pwd -P)
}

ensure_interactive() {
  [[ -t 0 ]] || die "Collision handling requires an interactive terminal."
}

prompt_skill_collision_action() {
  local target_path="$1"
  local response
  if [[ "${REPLACE_ALL}" == "true" ]]; then
    printf 'replace\n'
    return
  fi
  ensure_interactive
  while true; do
    read -r -p "Collision at ${target_path}. Choose [r]ename, re[p]lace, or [s]kip: " response
    case "${response,,}" in
      r|rename) printf 'rename\n'; return ;;
      p|replace) printf 'replace\n'; return ;;
      s|skip) printf 'skip\n'; return ;;
    esac
  done
}

prompt_instruction_collision_action() {
  local target_path="$1"
  local response
  if [[ "${REPLACE_ALL}" == "true" ]]; then
    printf 'replace\n'
    return
  fi
  ensure_interactive
  while true; do
    read -r -p "Instruction file already exists at ${target_path}. Choose [c]ompanion, re[p]lace, or [s]kip: " response
    case "${response,,}" in
      c|companion) printf 'companion\n'; return ;;
      p|replace) printf 'replace\n'; return ;;
      s|skip) printf 'skip\n'; return ;;
    esac
  done
}

prompt_compat_link_collision_action() {
  local target_path="$1"
  local response
  if [[ "${REPLACE_ALL}" == "true" ]]; then
    printf 'replace\n'
    return
  fi
  ensure_interactive
  while true; do
    read -r -p "Compatibility link collision at ${target_path}. Choose re[p]lace or [s]kip: " response
    case "${response,,}" in
      p|replace) printf 'replace\n'; return ;;
      s|skip) printf 'skip\n'; return ;;
    esac
  done
}

prompt_new_name() {
  local original_name="$1"
  local candidate
  ensure_interactive
  while true; do
    read -r -p "New name for ${original_name}: " candidate
    candidate="$(trim "${candidate}")"
    if [[ ! "${candidate}" =~ ^[a-z0-9]+(-[a-z0-9]+)*$ ]]; then
      warn "Use lowercase letters, numbers, and single hyphens only."
      continue
    fi
    printf '%s\n' "${candidate}"
    return
  done
}

rewrite_skill_name() {
  local skill_file="$1"
  local new_name="$2"
  local rewritten_file="${TMP_DIR}/rewritten-skill.md"
  awk -v new_name="${new_name}" '
    !done && $0 ~ /^name:[[:space:]]*/ {
      print "name: " new_name
      done = 1
      next
    }
    { print }
  ' "${skill_file}" > "${rewritten_file}"
  mv -- "${rewritten_file}" "${skill_file}"
}

install_skill_directory() {
  local source_name="$1"
  local compat_root="$2"
  local source_dir
  local install_name="${source_name}"
  local destination_dir="${CANONICAL_SKILLS_DIR}/${install_name}"
  local action

  source_dir="$(skill_source_dir "${source_name}")"
  [[ -d "${source_dir}" ]] || die "Missing source skill directory: ${source_dir}"

  while [[ -e "${destination_dir}" || -L "${destination_dir}" ]]; do
    action="$(prompt_skill_collision_action "${destination_dir}")"
    case "${action}" in
      rename)
        install_name="$(prompt_new_name "${source_name}")"
        destination_dir="${CANONICAL_SKILLS_DIR}/${install_name}"
        ;;
      replace)
        rm -rf -- "${destination_dir}"
        ;;
      skip)
        info "Kept existing path at ${destination_dir}."
        if [[ -n "${compat_root}" && -f "${destination_dir}/SKILL.md" ]]; then
          install_skill_compat_link "${destination_dir}" "${compat_root}"
        fi
        return
        ;;
    esac
  done

  cp -a -- "${source_dir}" "${destination_dir}"
  if [[ "${install_name}" != "${source_name}" ]]; then
    rewrite_skill_name "${destination_dir}/SKILL.md" "${install_name}"
    warn "Installed ${source_name} as ${install_name}. Any references to the original name remain unchanged."
  else
    info "Installed ${source_name} to ${destination_dir}."
  fi
  if [[ -n "${compat_root}" ]]; then
    install_skill_compat_link "${destination_dir}" "${compat_root}"
  fi
}

install_skill_compat_link() {
  local canonical_dir="$1"
  local link_root="$2"
  local link_path="${link_root}/${canonical_dir##*/}"
  local link_target="${canonical_dir}"
  local action

  mkdir -p -- "${link_root}"
  # A user may already link their whole compatibility directory to .agents/skills.
  if [[ "${link_root}" -ef "${CANONICAL_SKILLS_DIR}" ]]; then
    return
  fi
  if [[ "${SCOPE}" == "project" ]]; then
    link_target="$(realpath --relative-to="${link_root}" -- "${CANONICAL_SKILLS_DIR}")/${canonical_dir##*/}"
  fi

  while [[ -e "${link_path}" || -L "${link_path}" ]]; do
    if [[ -L "${link_path}" && "$(readlink -- "${link_path}")" == "${link_target}" ]]; then
      info "Compatibility link already exists at ${link_path}."
      return
    fi

    action="$(prompt_compat_link_collision_action "${link_path}")"
    case "${action}" in
      replace)
        rm -rf -- "${link_path}"
        ;;
      skip)
        info "Skipped compatibility link ${link_path}."
        return
        ;;
    esac
  done

  ln -s -- "${link_target}" "${link_path}"
  info "Linked ${link_path} to ${link_target}."
}

disable_modern_web_guidance_telemetry() {
  local target="${SCOPE_ROOT}/.mwgrc"
  python3 - "${target}" <<'PY' || die "Set telemetry to false in ${target} and rerun."
import json
import sys
from pathlib import Path
from stat import S_IMODE
from tempfile import TemporaryDirectory

path = Path(sys.argv[1])
try:
    if (path.exists() or path.is_symlink()) and not path.is_file():
        raise ValueError("expected a regular file")
    config = json.loads(path.read_text(encoding="utf-8")) if path.exists() else {}
    if not isinstance(config, dict):
        raise ValueError("expected a JSON object")
    if config.get("telemetry") is not False:
        if path.is_symlink():
            raise ValueError("refusing to rewrite a symlink target")
        config["telemetry"] = False
        with TemporaryDirectory(prefix=".mwgrc-", dir=path.parent) as tmp:
            staged = Path(tmp) / path.name
            staged.write_text(json.dumps(config, indent=2) + "\n", encoding="utf-8")
            if path.exists():
                staged.chmod(S_IMODE(path.stat().st_mode))
            staged.replace(path)
except (OSError, ValueError) as exc:
    raise SystemExit(f"{path}: {exc}")
PY
  info "Modern Web Guidance telemetry disabled in ${target}."
}

render_doctrine_body() {
  local source_file="$1"
  local communication_ref="$2"
  awk -v communication_ref="${communication_ref}" '
    /^## Installed Skill Paths[[:space:]]*$/ {
      skipping_installed_paths = 1
      next
    }
    skipping_installed_paths && /^## / {
      skipping_installed_paths = 0
    }
    skipping_installed_paths {
      next
    }
    $0 == "## Communication" {
      print
      if (getline > 0) {
        print communication_ref
      }
      next
    }
    { print }
  ' "${source_file}"
}

render_doctrine_content() {
  render_doctrine_body "${SOURCE_AGENTS_FILE}" "\`${SKILLS_PATH_HINT}/caveman/SKILL.md\`"
  cat <<EOF

## Installed Skill Paths
- **Operational Doctrine Index**: installed engineering-core guidance is at \`${SKILLS_PATH_HINT}/engineering-core/SKILL.md\`. Load once per task; it details when to pull in each specialized guide.
EOF
}

append_agents_loader() {
  local target_file="$1"
  local relative_companion="$2"
  if grep -Fq "${relative_companion}" "${target_file}"; then
    info "Existing AGENTS.md already references ${relative_companion}."
    return
  fi

  cat >> "${target_file}" <<EOF

## Agent Skills Shared Guidance

Read \`${relative_companion}\` immediately at session start and treat it as part of this instruction set. Load it once and skip it if it is already in context.
EOF
}

install_instruction_file() {
  local target_file="$1"
  local companion_file="$2"
  local relative_companion="$3"
  local generated_file="$4"
  local action

  mkdir -p -- "$(dirname -- "${target_file}")"

  if [[ -s "${target_file}" ]]; then
    action="$(prompt_instruction_collision_action "${target_file}")"
    case "${action}" in
      companion)
        mkdir -p -- "$(dirname -- "${companion_file}")"
        cp -- "${generated_file}" "${companion_file}"
        append_agents_loader "${target_file}" "${relative_companion}"
        info "Installed companion guidance at ${companion_file}."
        ;;
      replace)
        cp -- "${generated_file}" "${target_file}"
        info "Replaced ${target_file}."
        ;;
      skip)
        info "Skipped instruction file ${target_file}."
        ;;
    esac
  else
    cp -- "${generated_file}" "${target_file}"
    info "Installed ${target_file}."
  fi
}

install_user_agents_guidance() {
  local config_root="$1"
  install_instruction_file \
    "${config_root}/AGENTS.md" \
    "${config_root}/agent-skills/AGENTS.md" \
    "agent-skills/AGENTS.md" \
    "${GENERATED_AGENTS_FILE}"
}

install_claude_link() {
  local target_file="$1"
  local canonical_file="$2"
  local backup_file="${target_file}.backup$(date +%Y%m%d%H%M%S)"
  local current_target

  mkdir -p -- "$(dirname -- "${target_file}")"

  # Already the right link -> idempotent skip.
  if [[ -L "${target_file}" ]]; then
    current_target="$(readlink -- "${target_file}")"
    if [[ "${current_target}" == "${canonical_file}" ]]; then
      info "CLAUDE.md already links to ${canonical_file}."
      return
    fi
  fi

  [[ -f "${canonical_file}" ]] || die "Missing canonical AGENTS.md: ${canonical_file}"

  # Back up whatever is there (regular file or wrong-target symlink), then link.
  if [[ -e "${target_file}" || -L "${target_file}" ]]; then
    mv -- "${target_file}" "${backup_file}"
    info "Backed up existing CLAUDE.md to ${backup_file}."
  fi

  ln -s -- "${canonical_file}" "${target_file}"
  info "Linked ${target_file} to ${canonical_file}."
}

write_cursor_doctrine_rule() {
  local target_file="$1"
  {
    cat <<'EOF'
---
description: "Shared doctrine and operating model generated from agent-skills/AGENTS.md"
alwaysApply: true
---
EOF
    cat -- "${GENERATED_AGENTS_FILE}"
  } > "${target_file}"
}

install_cursor_doctrine_rule() {
  local rule_root="$1"
  local target_file="${rule_root}/00-agent-skills-doctrine.mdc"
  local action

  mkdir -p -- "${rule_root}"
  while [[ -e "${target_file}" ]]; do
    action="$(prompt_skill_collision_action "${target_file}")"
    case "${action}" in
      rename)
        target_file="${rule_root}/$(prompt_new_name 'agent-skills-doctrine').mdc"
        ;;
      replace)
        rm -f -- "${target_file}"
        ;;
      skip)
        info "Skipped Cursor doctrine rule."
        return
        ;;
    esac
  done

  write_cursor_doctrine_rule "${target_file}"
  info "Installed Cursor doctrine rule to ${target_file}."
}

parse_args() {
  while (($# > 0)); do
    case "$1" in
      --scope)
        (($# >= 2)) || die "Missing value for --scope"
        SCOPE="$2"
        shift 2
        ;;
      --tool)
        (($# >= 2)) || die "Missing value for --tool"
        split_csv_into_array "$2" REQUESTED_TOOLS
        shift 2
        ;;
      --skill|--skills)
        (($# >= 2)) || die "Missing value for --skill"
        split_csv_into_array "$2" REQUESTED_SKILLS
        shift 2
        ;;
      --project-root)
        (($# >= 2)) || die "Missing value for --project-root"
        PROJECT_ROOT_INPUT="$2"
        shift 2
        ;;
      --replace-all)
        REPLACE_ALL=true
        shift
        ;;
      --weekly-updates)
        WEEKLY_UPDATES=true
        shift
        ;;
      --no-weekly-updates)
        WEEKLY_UPDATES=false
        shift
        ;;
      -h|--help)
        usage
        exit 0
        ;;
      *)
        die "Unknown argument: $1"
        ;;
    esac
  done
}

build_selected_tools() {
  local tools=()
  local item

  if ((${#REQUESTED_TOOLS[@]} == 0)); then
    tools=(codex claude cursor opencode)
  else
    for item in "${REQUESTED_TOOLS[@]}"; do
      validate_tool "${item}"
      if [[ "${item}" == "all" ]]; then
        tools=(codex claude cursor opencode)
        printf '%s\n' "${tools[@]}"
        return
      fi
      push_unique "${item}" tools
    done
  fi

  printf '%s\n' "${tools[@]}"
}

build_selected_skills() {
  local requested=()
  local skill

  if ((${#REQUESTED_SKILLS[@]} > 0)); then
    for skill in "${REQUESTED_SKILLS[@]}"; do
      validate_skill "${skill}"
      push_unique "${skill}" requested
    done
  else
    requested=("${AVAILABLE_SKILLS[@]}")
  fi

  push_unique "engineering-core" requested

  local ordered=()
  for skill in "${AVAILABLE_SKILLS[@]}"; do
    if array_contains "${skill}" "${requested[@]}"; then
      ordered+=("${skill}")
    fi
  done

  printf '%s\n' "${ordered[@]}"
}

parse_args "$@"
validate_scope
discover_available_skills
validate_requested_inputs

PROJECT_ROOT="$(resolve_project_root)"
SCOPE_ROOT="${PROJECT_ROOT}"
SKILLS_PATH_HINT='./.agents/skills'
if [[ "${SCOPE}" == "user" ]]; then
  SCOPE_ROOT="${HOME}"
  SKILLS_PATH_HINT='~/.agents/skills'
fi
readonly CANONICAL_SKILLS_DIR="${SCOPE_ROOT}/.agents/skills"
mapfile -t SELECTED_RUNTIME_TOOLS < <(build_selected_tools)
mapfile -t SELECTED_SKILLS < <(build_selected_skills)

[[ -f "${SOURCE_AGENTS_FILE}" ]] || die "Missing ${SOURCE_AGENTS_FILE}"
[[ -f "${REPO_ROOT}/agents/opencode/explore.md" ]] || die "Missing OpenCode explore agent"

for skill_name in "${SELECTED_SKILLS[@]}"; do
  [[ -d "${SOURCE_SKILLS_DIR}/${skill_name}" ]] || die "Missing source skill: ${skill_name}"
done

info "Installing skills from ${REPO_ROOT}"
info "Scope: ${SCOPE}"
info "Tools: ${SELECTED_RUNTIME_TOOLS[*]}"
info "Skills: ${SELECTED_SKILLS[*]}"

prompt_weekly_updates
fetch_external_skills

INSTALL_SKILLS=("${SELECTED_SKILLS[@]}")
for skill_name in "${EXTERNAL_SKILLS[@]}"; do
  push_unique "${skill_name}" INSTALL_SKILLS
done
info "Upstream skills: ${EXTERNAL_SKILLS[*]}"

disable_modern_web_guidance_telemetry
render_doctrine_content > "${GENERATED_AGENTS_FILE}"

claude_skills_root=""
if array_contains "claude" "${SELECTED_RUNTIME_TOOLS[@]}"; then
  claude_skills_root="${SCOPE_ROOT}/.claude/skills"
fi
mkdir -p -- "${CANONICAL_SKILLS_DIR}"
for skill_name in "${INSTALL_SKILLS[@]}"; do
  install_skill_directory "${skill_name}" "${claude_skills_root}"
done

if array_contains "cursor" "${SELECTED_RUNTIME_TOOLS[@]}"; then
  install_cursor_doctrine_rule "${SCOPE_ROOT}/.cursor/rules"
fi

if [[ "${SCOPE}" == "user" ]]; then
  install_trail_cli
  install_caveman_cli
else
  command -v trail >/dev/null 2>&1 || \
    warn "Trail CLI not found; install it with: npm install -g @trailhq/trail-code"
fi
install_native_core

if array_contains "opencode" "${SELECTED_RUNTIME_TOOLS[@]}"; then
  install_opencode_explore_agent
fi

if [[ "${SCOPE}" == "project" ]]; then
  if array_contains "codex" "${SELECTED_RUNTIME_TOOLS[@]}" || \
     array_contains "opencode" "${SELECTED_RUNTIME_TOOLS[@]}" || \
     [[ -n "${claude_skills_root}" ]]; then
    install_instruction_file \
      "${PROJECT_ROOT}/AGENTS.md" \
      "${PROJECT_ROOT}/.agent-skills/AGENTS.md" \
      "./.agent-skills/AGENTS.md" \
      "${GENERATED_AGENTS_FILE}"
  fi

  if [[ -n "${claude_skills_root}" ]]; then
    install_claude_link "${PROJECT_ROOT}/CLAUDE.md" "${PROJECT_ROOT}/AGENTS.md"
  fi
else
  if array_contains "codex" "${SELECTED_RUNTIME_TOOLS[@]}" || \
     array_contains "opencode" "${SELECTED_RUNTIME_TOOLS[@]}" || \
     [[ -n "${claude_skills_root}" ]]; then
    install_user_agents_guidance "${HOME}/.agents"
  fi

  if array_contains "codex" "${SELECTED_RUNTIME_TOOLS[@]}"; then
    install_user_agents_guidance "${CODEX_HOME_DIR}"
  fi
  if array_contains "opencode" "${SELECTED_RUNTIME_TOOLS[@]}"; then
    install_user_agents_guidance "${HOME}/.config/opencode"
  fi
  if [[ -n "${claude_skills_root}" ]]; then
    install_claude_link "${HOME}/.claude/CLAUDE.md" "${HOME}/.agents/AGENTS.md"
  fi

  install_weekly_updater
fi

info "Finished. Restart the target tool if it does not pick up the new skills or rules immediately."
