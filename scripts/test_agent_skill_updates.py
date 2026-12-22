#!/usr/bin/env python3
"""Focused tests for the agent-skills third-party fetcher and weekly updater."""

import importlib.util
import os
import shutil
import tempfile
import unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("agent_skill_updates", ROOT / "scripts" / "agent_skill_updates.py")
updates = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(updates)


class AgentSkillUpdatesTests(unittest.TestCase):
    def test_registry_has_unique_skill_names(self):
        names = [name for _, skills in updates.REPOS for name in skills]
        self.assertEqual(len(names), len(set(names)))
        self.assertIn("security-audit", names)
        self.assertIn("use-railway", names)
        self.assertIn("supabase-postgres-best-practices", names)

    def test_notification_opens_tui_and_replaces_old_id(self):
        cmd = updates.notification_command(
            {"shadcn": {"commit": "abc"}},
            Path("/home/user/.local/bin/agent-skill-updates"),
            42,
        )
        self.assertIn("--sticky", cmd)
        self.assertEqual(cmd[cmd.index("-r") + 1], "42")
        self.assertEqual(
            cmd[cmd.index("--exec") :],
            [
                "--exec",
                "omarchy-launch-tui",
                "--app-id=org.omarchy.agent-skill-updates",
                "--title=Agent skill updates",
                "/home/user/.local/bin/agent-skill-updates",
                "tui",
            ],
        )

    def test_fetch_copies_registered_skill_tree(self):
        with tempfile.TemporaryDirectory() as raw:
            tmp = Path(raw)
            fixture = tmp / "fixture"
            skill_fixture = fixture / "skills" / "foo"
            skill_fixture.mkdir(parents=True)
            (skill_fixture / "SKILL.md").write_text("foo\n")
            (skill_fixture / "run.sh").write_text("#!/bin/sh\n")
            (skill_fixture / "run.sh").chmod(0o755)
            dest = tmp / "dest"

            def fake_clone(_repo, target, _paths):
                shutil.copytree(fixture, target)
                return "a" * 40

            with mock.patch.object(updates, "REPOS", (("owner/repo", {"foo": "skills/foo"}),)), mock.patch.object(
                updates, "clone_repo", side_effect=fake_clone
            ):
                updates.fetch_skills(dest)

            self.assertEqual((dest / "foo" / "SKILL.md").read_text(), "foo\n")
            self.assertTrue(os.access(dest / "foo" / "run.sh", os.X_OK))

    def test_preview_install_and_skip_manage_state(self):
        with tempfile.TemporaryDirectory() as raw:
            tmp = Path(raw)
            home = tmp / "home"
            local = home / ".agents" / "skills" / "foo"
            local.mkdir(parents=True)
            (local / "SKILL.md").write_text("old\n")
            with mock.patch.dict(
                os.environ,
                {"HOME": str(home), "XDG_STATE_HOME": str(tmp / "state")},
            ):
                staged = updates.pending_root() / "foo"
                staged.mkdir(parents=True)
                (staged / "SKILL.md").write_text("new\n")
                snapshot = updates.tree_snapshot(staged)
                meta = {
                    "repo": "owner/repo",
                    "path": "skills/foo",
                    "commit": "b" * 40,
                    "staged_digest": updates.tree_digest(snapshot),
                    "staged_at": "test",
                }
                state = updates.empty_state()
                state["pending"]["foo"] = meta
                updates.save_state(state)

                preview = updates.build_preview("foo", meta)
                self.assertIn("-old", preview)
                self.assertIn("+new", preview)

                ok, error = updates.install_update("foo", meta["commit"])
                self.assertTrue(ok, error)
                self.assertEqual((local / "SKILL.md").read_text(), "new\n")
                self.assertNotIn("foo", updates.load_state()["pending"])

                shutil.copytree(staged if staged.exists() else local, staged)
                (local / "SKILL.md").write_text("local edit\n")
                (staged / "SKILL.md").write_text("newer\n")
                snapshot = updates.tree_snapshot(staged)
                meta["staged_digest"] = updates.tree_digest(snapshot)
                state = updates.load_state()
                state["pending"]["foo"] = meta
                updates.save_state(state)
                self.assertTrue(updates.skip_update("foo", meta["commit"]))
                state = updates.load_state()
                self.assertEqual(state["skipped"]["foo"], meta["commit"])
                self.assertNotIn("foo", state["pending"])

    def test_tree_snapshot_rejects_symlink(self):
        with tempfile.TemporaryDirectory() as raw:
            root = Path(raw) / "skill"
            root.mkdir()
            (root / "SKILL.md").write_text("ok\n")
            (root / "link").symlink_to("SKILL.md")
            with self.assertRaises(ValueError):
                updates.tree_snapshot(root)


if __name__ == "__main__":
    unittest.main()
