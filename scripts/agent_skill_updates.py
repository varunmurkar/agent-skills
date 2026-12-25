#!/usr/bin/env python3
"""Check third-party agent skills for updates and install approved revisions."""

from __future__ import annotations

import difflib
import fcntl
import hashlib
import json
import os
import shutil
import subprocess
import sys
import tempfile
from datetime import datetime, timezone
from pathlib import Path

NOTIFICATION_TITLE = "Agent skill updates available"
NOTIFICATION_DISMISS = "Agent skill updates"
APP_ID = "org.omarchy.agent-skill-updates"
SKILLS_CLI = "skills@1.12.2"

# Upstream repositories -> installed skill name -> directory inside the repository.
# Caveman's CLI, proxy, and runtime are deliberately not managed here.
REPOS = (
    (
        "cloudflare/security-audit-skill",
        {"security-audit": "skills/security-audit"},
    ),
    (
        "supabase/agent-skills",
        {
            "supabase": "skills/supabase",
            "supabase-postgres-best-practices": "skills/supabase-postgres-best-practices",
        },
    ),
    (
        "shadcn-ui/ui",
        {"shadcn": "skills/shadcn"},
    ),
    (
        "GoogleChrome/modern-web-guidance",  # Published skills, not the -src build repo.
        {
            "modern-web-guidance": "skills/modern-web-guidance",
            "chrome-extensions": "skills/chrome-extensions",
        },
    ),
    (
        "DietrichGebert/ponytail",
        {
            name: f"skills/{name}"
            for name in (
                "ponytail",
                "ponytail-review",
                "ponytail-audit",
                "ponytail-debt",
                "ponytail-task-to-pr",
            )
        },
    ),
    (
        "railwayapp/railway-skills",
        {"use-railway": "plugins/railway/skills/use-railway"},
    ),
    (
        "JuliusBrussee/caveman",
        {
            name: f"skills/{name}"
            for name in (
                "caveman",
                "caveman-commit",
                "investigate-first",
                "lean-build",
                "migration",
                "safe-refactor",
                "surgical-patch",
                "verify-and-stop",
            )
        },
    ),
)


def skills_root(base: Path | None = None) -> Path:
    return (base or Path.home()) / ".agents" / "skills"


def state_root() -> Path:
    base = os.environ.get("XDG_STATE_HOME")
    return (Path(base) if base else Path.home() / ".local" / "state") / "agent-skill-updates"


def state_file() -> Path:
    return state_root() / "state.json"


def pending_root() -> Path:
    return state_root() / "pending"


class StateLock:
    """Serialize check and TUI state mutations without holding a lock during prompts."""

    def __enter__(self):
        state_root().mkdir(parents=True, exist_ok=True, mode=0o700)
        self.handle = open(state_file().with_suffix(".lock"), "a+")
        fcntl.flock(self.handle, fcntl.LOCK_EX)
        return self

    def __exit__(self, *_):
        fcntl.flock(self.handle, fcntl.LOCK_UN)
        self.handle.close()


def empty_state() -> dict:
    return {
        "version": 1,
        "pending": {},
        "skipped": {},
        "notification_id": None,
        "last_check": None,
        "errors": [],
    }


def load_state() -> dict:
    path = state_file()
    try:
        data = json.loads(path.read_text())
    except FileNotFoundError:
        return empty_state()
    except (OSError, json.JSONDecodeError) as exc:
        raise RuntimeError(f"cannot read {path}: {exc}") from exc
    if not isinstance(data, dict):
        raise RuntimeError(f"invalid state file: {path}")
    for key, default in empty_state().items():
        data.setdefault(key, default)
    if not all(isinstance(data[key], dict) for key in ("pending", "skipped")):
        raise RuntimeError(f"invalid state file: {path}")
    return data


def save_state(state: dict) -> None:
    state_root().mkdir(parents=True, exist_ok=True, mode=0o700)
    target = state_file()
    tmp = target.with_suffix(".tmp")
    tmp.write_text(json.dumps(state, indent=2, sort_keys=True) + "\n")
    os.chmod(tmp, 0o600)
    os.replace(tmp, target)


def rel_key(path: Path) -> str:
    return path.as_posix() if path.parts else "."


def tree_snapshot(root: Path) -> dict[str, tuple]:
    """Hash a skill tree and reject links/special files before staging or install."""
    if root.is_symlink() or not root.is_dir():
        raise ValueError(f"not a directory: {root}")
    snapshot: dict[str, tuple] = {}
    for dirpath, dirnames, filenames in os.walk(root, followlinks=False):
        dirnames.sort()
        filenames.sort()
        base = Path(dirpath)
        rel_dir = base.relative_to(root)
        for name in dirnames:
            path = base / name
            if path.is_symlink():
                raise ValueError(f"refusing symlink: {path}")
            snapshot[rel_key(rel_dir / name)] = ("dir",)
        for name in filenames:
            path = base / name
            if path.is_symlink():
                raise ValueError(f"refusing symlink: {path}")
            if not path.is_file():
                raise ValueError(f"refusing special file: {path}")
            digest = hashlib.sha256()
            with open(path, "rb") as handle:
                for chunk in iter(lambda: handle.read(65536), b""):
                    digest.update(chunk)
            snapshot[rel_key(rel_dir / name)] = (
                "file",
                bool(path.stat().st_mode & 0o111),
                digest.hexdigest(),
            )
    return snapshot


def tree_digest(snapshot: dict[str, tuple]) -> str:
    payload = json.dumps(sorted(snapshot.items()), separators=(",", ":")).encode()
    return hashlib.sha256(payload).hexdigest()


def copy_tree_safe(src: Path, dst: Path) -> None:
    """Copy regular files and directories, never following links from upstream."""
    if src.is_symlink() or not src.is_dir():
        raise ValueError(f"not a directory: {src}")
    dst.mkdir(parents=True, exist_ok=True)
    os.chmod(dst, 0o755)
    for dirpath, dirnames, filenames in os.walk(src, followlinks=False):
        dirnames.sort()
        filenames.sort()
        base = Path(dirpath)
        target_dir = dst / base.relative_to(src)
        target_dir.mkdir(parents=True, exist_ok=True)
        os.chmod(target_dir, 0o755)
        for name in dirnames:
            path = base / name
            if path.is_symlink():
                raise ValueError(f"refusing symlink: {path}")
            subdir = target_dir / name
            subdir.mkdir(exist_ok=True)
            os.chmod(subdir, 0o755)
        for name in filenames:
            path = base / name
            if path.is_symlink():
                raise ValueError(f"refusing symlink: {path}")
            if not path.is_file():
                raise ValueError(f"refusing special file: {path}")
            output = target_dir / name
            shutil.copyfile(path, output)
            os.chmod(output, 0o755 if path.stat().st_mode & 0o111 else 0o644)


def remove_path(path: Path) -> None:
    if path.is_symlink() or path.is_file():
        path.unlink()
    elif path.exists():
        shutil.rmtree(path)


def clear_pending(name: str, state: dict) -> None:
    state["pending"].pop(name, None)
    remove_path(pending_root() / name)


def prune_pending(state: dict) -> None:
    root = pending_root()
    if not root.is_dir():
        return
    keep = set(state["pending"])
    for child in root.iterdir():
        if child.name not in keep:
            remove_path(child)


def run(
    cmd: list[str], *, timeout: int = 120, env: dict | None = None, cwd: Path | None = None
) -> subprocess.CompletedProcess:
    result = subprocess.run(cmd, text=True, capture_output=True, timeout=timeout, env=env, cwd=cwd)
    if result.returncode != 0:
        detail = result.stderr.strip() or result.stdout.strip() or f"exit {result.returncode}"
        raise RuntimeError(detail)
    return result


def fetch_repo(repo: str, workspace: Path, skills: dict[str, str]) -> dict[str, str]:
    """Use the skills CLI as a fetcher, not to modify any live skill directories."""
    env = os.environ | {
        "DISABLE_TELEMETRY": "1",
        "SKILLS_NO_CONFIG": "1",
        "GIT_TERMINAL_PROMPT": "0",
        "npm_config_ignore_scripts": "true",
        "npm_config_update_notifier": "false",
    }
    run(
        ["npx", "--yes", SKILLS_CLI, "add", repo, "--agent", "universal", "--yes", "--skill", *skills],
        env=env,
        cwd=workspace,
    )
    entries = json.loads((workspace / "skills-lock.json").read_text())["skills"]
    revisions = {}
    for name, rel in skills.items():
        entry = entries.get(name, {})
        commit = entry.get("commit")
        if (
            entry.get("source") != repo
            or entry.get("skillPath") != f"{rel}/SKILL.md"
            or not isinstance(commit, str)
            or not commit
            or not (skills_root(workspace) / name / "SKILL.md").is_file()
        ):
            raise RuntimeError(f"skills CLI did not fetch {name} from {rel}")
        revisions[name] = commit
    return revisions


def fetch_skills(dest: Path) -> None:
    """Fetch every registered third-party skill at its current upstream revision."""
    dest.mkdir(parents=True, exist_ok=True)
    for repo, skills in REPOS:
        with tempfile.TemporaryDirectory(prefix="agent-skill-updates-") as tmp:
            workspace = Path(tmp)
            try:
                revisions = fetch_repo(repo, workspace, skills)
            except (OSError, RuntimeError, ValueError, KeyError, subprocess.TimeoutExpired) as exc:
                raise RuntimeError(f"{repo}: {exc}") from exc
            for name in skills:
                source = skills_root(workspace) / name
                tree_snapshot(source)
                target = dest / name
                if target.exists() or target.is_symlink():
                    remove_path(target)
                copy_tree_safe(source, target)
            print(f"Fetched {repo} @ {', '.join(sorted({rev[:12] for rev in revisions.values()}))}")
    print(f"Fetched {sum(len(skills) for _, skills in REPOS)} third-party skills into {dest}")


def stage_update(name: str, source: Path) -> None:
    root = pending_root()
    root.mkdir(parents=True, exist_ok=True, mode=0o700)
    final = root / name
    tmp = Path(tempfile.mkdtemp(prefix=f".{name}.new-", dir=root))
    try:
        copy_tree_safe(source, tmp)
        if final.exists() or final.is_symlink():
            remove_path(final)
        os.replace(tmp, final)
    except BaseException:
        remove_path(tmp)
        raise


def compare_trees(local_root: Path, staged_root: Path) -> tuple[list[str], list[str], list[str]]:
    staged = tree_snapshot(staged_root)
    local = tree_snapshot(local_root) if local_root.is_dir() and not local_root.is_symlink() else {}
    staged_files = {path: value for path, value in staged.items() if value[0] == "file"}
    local_files = {path: value for path, value in local.items() if value[0] == "file"}
    added = sorted(path for path in staged_files if path not in local_files)
    removed = sorted(path for path in local_files if path not in staged_files)
    modified = sorted(
        path
        for path in staged_files
        if path in local_files and staged_files[path] != local_files[path]
    )
    return added, modified, removed


def change_summary(local_root: Path, staged_root: Path) -> str:
    added, modified, removed = compare_trees(local_root, staged_root)
    return f"+{len(added)} ~{len(modified)} -{len(removed)}"


def read_text(path: Path) -> list[str] | None:
    if not path.is_file():
        return []
    data = path.read_bytes()
    if b"\x00" in data[:8192]:
        return None
    return data.decode("utf-8", errors="replace").splitlines(keepends=True)


def build_preview(name: str, meta: dict) -> str:
    local_root = skills_root() / name
    staged_root = pending_root() / name
    added, modified, removed = compare_trees(local_root, staged_root)
    lines = [
        f"Skill:      {name}",
        f"Repository: {meta['repo']}",
        f"Path:       {meta['path']}",
        f"Revision:   {meta['commit']}",
        f"Changes:    {len(added)} added, {len(modified)} modified, {len(removed)} removed",
        "",
        "Files:",
    ]
    for path in added:
        lines.append(f"  A  {path}")
    for path in modified:
        lines.append(f"  M  {path}")
    for path in removed:
        lines.append(f"  D  {path}")
    lines.append("")

    colors = {
        "add": "\033[32m",
        "del": "\033[31m",
        "hunk": "\033[36m",
        "meta": "\033[1m",
        "reset": "\033[0m",
    }
    for path in sorted(set(added + modified + removed)):
        old_lines = read_text(local_root / path) if path not in added else []
        new_lines = read_text(staged_root / path) if path not in removed else []
        if old_lines is None or new_lines is None:
            lines.append(f"Binary files a/{path} and b/{path} differ")
            lines.append("")
            continue
        old_label = f"a/{path}" if path not in added else "/dev/null"
        new_label = f"b/{path}" if path not in removed else "/dev/null"
        diff = list(difflib.unified_diff(old_lines, new_lines, fromfile=old_label, tofile=new_label))
        if not diff:
            lines.append(f"Mode changed: {path}")
            lines.append("")
            continue
        for raw in diff:
            line = raw.rstrip("\n")
            if line.startswith(("+++", "---")):
                color = colors["meta"]
            elif line.startswith("@@"):
                color = colors["hunk"]
            elif line.startswith("+"):
                color = colors["add"]
            elif line.startswith("-"):
                color = colors["del"]
            else:
                color = ""
            lines.append(f"{color}{line}{colors['reset'] if color else ''}")
        lines.append("")
    return "\n".join(lines) + "\n"


def notification_command(pending: dict, script_path: Path, replace_id: int | None) -> list[str]:
    count = len(pending)
    body = f"{count} skill update{'s' if count != 1 else ''} ready to review - click to open."
    cmd = [
        "omarchy-notification-send",
        "--app-name",
        "Agent skills",
        "-u",
        "normal",
        "--sticky",
        "-p",
    ]
    if replace_id is not None:
        cmd += ["-r", str(replace_id)]
    cmd += [
        NOTIFICATION_TITLE,
        body,
        "--exec",
        "omarchy-launch-tui",
        f"--app-id={APP_ID}",
        "--title=Agent skill updates",
        str(script_path),
        "tui",
    ]
    return cmd


def send_notification(pending: dict) -> None:
    if shutil.which("omarchy-notification-send") is None:
        raise RuntimeError("omarchy-notification-send not found")
    wait = subprocess.run(
        ["omarchy-notification-wait", "5"],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        timeout=10,
    )
    if wait.returncode != 0:
        raise RuntimeError("desktop notification server is not ready")
    with StateLock():
        replace_id = load_state().get("notification_id")
    cmd = notification_command(pending, Path(__file__).resolve(), replace_id)
    result = run(cmd, timeout=15)
    notification_id = None
    try:
        notification_id = int(result.stdout.strip().split()[-1])
    except (ValueError, IndexError):
        pass
    with StateLock():
        state = load_state()
        state["notification_id"] = notification_id
        save_state(state)


def dismiss_notification() -> None:
    if shutil.which("omarchy-notification-dismiss") is None:
        return
    subprocess.run(
        ["omarchy-notification-dismiss", NOTIFICATION_DISMISS],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        timeout=10,
    )
    try:
        with StateLock():
            state = load_state()
            if state.get("notification_id") is not None:
                state["notification_id"] = None
                save_state(state)
    except Exception:
        pass


def check() -> int:
    errors: list[str] = []
    with StateLock():
        state = load_state()
        for repo, skills in REPOS:
            installed = {}
            for name, rel in skills.items():
                local = skills_root() / name
                if local.is_dir() and not local.is_symlink():
                    installed[name] = rel
                else:
                    clear_pending(name, state)
                    state["skipped"].pop(name, None)
            if not installed:
                continue

            with tempfile.TemporaryDirectory(prefix="agent-skill-updates-") as tmp:
                workspace = Path(tmp)
                try:
                    revisions = fetch_repo(repo, workspace, installed)
                except Exception as exc:
                    errors.append(f"{repo}: {exc}")
                    continue
                for name, rel in installed.items():
                    local = skills_root() / name
                    try:
                        source = skills_root(workspace) / name
                        commit = revisions[name]
                        upstream_snapshot = tree_snapshot(source)
                        local_snapshot = tree_snapshot(local)
                        if upstream_snapshot == local_snapshot:
                            clear_pending(name, state)
                            state["skipped"].pop(name, None)
                            continue
                        if state["skipped"].get(name) == commit:
                            clear_pending(name, state)
                            continue
                        stage_update(name, source)
                        state["pending"][name] = {
                            "repo": repo,
                            "path": rel,
                            "commit": commit,
                            "staged_digest": tree_digest(upstream_snapshot),
                            "staged_at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
                        }
                    except Exception as exc:
                        errors.append(f"{name}: {exc}")
        prune_pending(state)
        state["last_check"] = datetime.now(timezone.utc).isoformat(timespec="seconds")
        state["errors"] = errors
        save_state(state)
        pending = dict(state["pending"])

    if pending:
        try:
            send_notification(pending)
        except Exception as exc:
            errors.append(f"notification: {exc}")
            with StateLock():
                state = load_state()
                state["errors"] = errors
                save_state(state)
    else:
        dismiss_notification()

    for error in errors:
        print(f"agent-skill-updates: {error}", file=sys.stderr)
    if pending:
        print(f"agent-skill-updates: {len(pending)} update(s) pending: {', '.join(sorted(pending))}")
    else:
        print("agent-skill-updates: everything up to date")
    return 1 if errors else 0


def replace_tree(staged: Path, target: Path) -> None:
    target.parent.mkdir(parents=True, exist_ok=True)
    new_dir = Path(tempfile.mkdtemp(prefix=f".{target.name}.new-", dir=target.parent))
    backup = target.parent / f".{target.name}.old-{os.getpid()}"
    try:
        copy_tree_safe(staged, new_dir)
        if backup.exists() or backup.is_symlink():
            remove_path(backup)
        had_old = target.exists() or target.is_symlink()
        if had_old:
            os.rename(target, backup)
        try:
            os.rename(new_dir, target)
        except BaseException:
            if had_old and not (target.exists() or target.is_symlink()):
                os.rename(backup, target)
            raise
        if had_old:
            remove_path(backup)
    finally:
        if new_dir.exists() or new_dir.is_symlink():
            remove_path(new_dir)


def install_update(name: str, commit: str) -> tuple[bool, str]:
    with StateLock():
        state = load_state()
        meta = state["pending"].get(name)
        if not meta:
            return False, "no pending update"
        if meta.get("commit") != commit:
            return False, "pending update changed; reopen the updater"
        staged = pending_root() / name
        try:
            actual_digest = tree_digest(tree_snapshot(staged))
        except Exception as exc:
            return False, str(exc)
        if actual_digest != meta.get("staged_digest"):
            return False, "staged files changed; run a check again"
        try:
            replace_tree(staged, skills_root() / name)
        except Exception as exc:
            return False, str(exc)
        clear_pending(name, state)
        state["skipped"].pop(name, None)
        save_state(state)
        return True, ""


def skip_update(name: str, commit: str) -> bool:
    with StateLock():
        state = load_state()
        meta = state["pending"].get(name)
        if not meta or meta.get("commit") != commit:
            return False
        state["skipped"][name] = commit
        clear_pending(name, state)
        save_state(state)
        return True


def gum_choose(header: str, options: list[str]) -> str | None:
    cmd = ["gum", "choose", "--header", header, "--height", str(min(len(options), 12) + 2), *options]
    # Keep stderr on the terminal: gum renders its interactive UI there when
    # stdout is piped so the selected value can be captured.
    result = subprocess.run(cmd, text=True, stdout=subprocess.PIPE)
    if result.returncode == 130:
        return None
    if result.returncode != 0:
        raise RuntimeError(result.stderr.strip() or "gum choose failed")
    return result.stdout.rstrip("\n")


def gum_confirm(prompt: str) -> bool:
    result = subprocess.run(
        ["gum", "confirm", prompt, "--affirmative", "Install", "--negative", "Cancel"]
    )
    return result.returncode == 0


def show_header(title: str) -> None:
    color = os.environ.get("GUM_CHOOSE_HEADER_FOREGROUND", "212")
    result = subprocess.run(
        [
            "gum",
            "style",
            "--border",
            "rounded",
            "--border-foreground",
            color,
            "--padding",
            "0 2",
            "--bold",
            title,
        ],
        text=True,
        capture_output=True,
    )
    print(result.stdout if result.returncode == 0 else title)


def show_status(message: str | None) -> None:
    if message:
        print(message)
        print()


def show_done() -> None:
    if shutil.which("omarchy-show-done"):
        subprocess.run(["omarchy-show-done", "0"])


def tui() -> int:
    if not sys.stdin.isatty() or not sys.stdout.isatty():
        print("agent-skill-updates: tui must run in a terminal", file=sys.stderr)
        return 2
    if shutil.which("gum") is None:
        print("agent-skill-updates: gum not found", file=sys.stderr)
        return 2

    message: str | None = None
    while True:
        with StateLock():
            pending = dict(load_state()["pending"])
        if not pending:
            sys.stdout.write("\033[2J\033[H")
            show_header("Agent skills are up to date")
            show_status(message)
            dismiss_notification()
            show_done()
            return 0

        options: list[str] = []
        mapping: dict[str, str] = {}
        for name in sorted(pending):
            try:
                summary = change_summary(skills_root() / name, pending_root() / name)
            except Exception:
                summary = "changed"
            label = f"{name}  ({summary})  {pending[name]['commit'][:7]}"
            options.append(label)
            mapping[label] = name
        options += [f"Install all ({len(pending)})", "Quit"]

        sys.stdout.write("\033[2J\033[H")
        show_header("Agent skill updates")
        show_status(message)
        message = None
        choice = gum_choose("Select an update to review:", options)
        if choice is None or choice == "Quit":
            return 0
        if choice.startswith("Install all"):
            if gum_confirm(f"Install all {len(pending)} updates?"):
                installed: list[str] = []
                failed: list[str] = []
                for name in sorted(pending):
                    ok, error = install_update(name, pending[name]["commit"])
                    (installed if ok else failed).append(name if ok else f"{name} ({error})")
                parts = []
                if installed:
                    parts.append("Installed: " + ", ".join(installed))
                if failed:
                    parts.append("Failed: " + ", ".join(failed))
                message = "; ".join(parts) or "Nothing installed."
            continue

        name = mapping[choice]
        meta = pending[name]
        sys.stdout.write("\033[2J\033[H")
        preview = build_preview(name, meta)
        subprocess.run(
            ["gum", "pager", "--show-line-numbers", "--soft-wrap"],
            input=preview,
            text=True,
            check=False,
        )
        action = gum_choose(
            f"Review {name}",
            ["Install this update", "Skip this version", "Back"],
        )
        if action == "Install this update":
            ok, error = install_update(name, meta["commit"])
            message = f"Installed {name}." if ok else f"Could not install {name}: {error}"
        elif action == "Skip this version":
            if skip_update(name, meta["commit"]):
                message = f"Skipped {name} at {meta['commit'][:7]}."
            else:
                message = f"Pending update for {name} changed; reopen the updater."
    return 0


def usage() -> None:
    print("Usage: agent-skill-updates <check|tui|fetch --dest DIR>")
    print("  check         fetch upstream skills, stage changes, and notify on updates")
    print("  tui           review staged changes and approve installation")
    print("  fetch --dest  download latest upstream skills into DIR (used by the installer)")


def main(argv: list[str]) -> int:
    if len(argv) == 2 and argv[1] in ("-h", "--help"):
        usage()
        return 0
    if len(argv) >= 2 and argv[1] == "fetch":
        args = argv[2:]
        if len(args) != 2 or args[0] != "--dest":
            usage()
            return 2
        try:
            fetch_skills(Path(args[1]))
            return 0
        except Exception as exc:
            print(f"agent-skill-updates: {exc}", file=sys.stderr)
            return 1
    if len(argv) != 2:
        usage()
        return 2
    try:
        if argv[1] == "check":
            return check()
        if argv[1] == "tui":
            return tui()
    except Exception as exc:
        print(f"agent-skill-updates: {exc}", file=sys.stderr)
        return 1
    usage()
    return 2


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
