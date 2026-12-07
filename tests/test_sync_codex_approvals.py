import os
import shutil
import subprocess
import sys
import tempfile
import tomllib
import unittest
from pathlib import Path

SYNC_SCRIPT = Path(__file__).resolve().parents[1] / "scripts" / "sync-codex-approvals.py"


class SyncCodexApprovalsTests(unittest.TestCase):
    def test_seeds_a_private_config_without_codex_installed(self):
        with tempfile.TemporaryDirectory() as directory:
            config = Path(directory) / ".codex" / "config.toml"
            subprocess.run(
                [sys.executable, SYNC_SCRIPT, config],
                env={**os.environ, "PATH": ""},
                check=True,
                timeout=10,
            )

            self.assertEqual(
                tomllib.loads(config.read_text()),
                {
                    "approval_policy": "on-request",
                    "approvals_reviewer": "auto_review",
                    "default_permissions": ":workspace",
                },
            )
            self.assertEqual(config.stat().st_mode & 0o777, 0o600)

    @unittest.skipUnless(shutil.which("codex"), "requires the Codex CLI")
    def test_sync_updates_top_level_approvals_and_preserves_local_settings(self):
        with tempfile.TemporaryDirectory() as directory:
            config = Path(directory) / "config.toml"
            config.write_text(
                'approval_policy = "never" # local comment\n'
                '\'approvals_reviewer\' = "user"\n'
                'sandbox_mode = "read-only"\n'
                '\n[apps.example]\napprovals_reviewer = "user"\n'
            )

            subprocess.run([sys.executable, SYNC_SCRIPT, config], check=True, timeout=10)
            synced = config.read_text()
            subprocess.run([sys.executable, SYNC_SCRIPT, config], check=True, timeout=10)

            self.assertEqual(
                tomllib.loads(synced),
                {
                    "approval_policy": "on-request",
                    "approvals_reviewer": "auto_review",
                    "sandbox_mode": "read-only",
                    "apps": {"example": {"approvals_reviewer": "user"}},
                },
            )
            self.assertIn("# local comment", synced)
            self.assertEqual(config.read_text(), synced)
