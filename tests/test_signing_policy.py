"""Verify signing decisions offline, without provider access or a release tag."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from signing_policy import select  # noqa: E402


class SigningPolicyTests(unittest.TestCase):
    def test_signed_builds_only_use_the_selected_provider(self):
        for tag in ("v3.6.0-beta.1", "v3.6.0"):
            for mode in ("signpath", "azure"):
                with self.subTest(tag=tag, mode=mode):
                    self.assertEqual(select(mode, tag), mode)

    def test_no_default_or_implicit_fallback(self):
        for mode in ("", "off", "unsigned", "SignPath", "azure ", "signpath\nmode=unsigned-beta"):
            with self.subTest(mode=mode), self.assertRaises(ValueError):
                select(mode, "v3.6.0-beta.1")

    def test_unsigned_is_limited_to_explicit_numbered_betas(self):
        self.assertEqual(select("unsigned-beta", "v3.6.0-beta.1"), "unsigned-beta")
        for tag in ("", "v3.6.0", "v3.6.0-rc.2", "v3.6.0-beta", "v3.6.0-beta.1-extra",
                    "v3.6.0-beta.1\n", "v3.6.0-BETA.1", "3.6.0-beta.1"):
            with self.subTest(tag=tag), self.assertRaises(ValueError):
                select("unsigned-beta", tag)

    def test_action_output_is_appended_only_for_an_allowed_policy(self):
        with tempfile.TemporaryDirectory() as folder:
            output = Path(folder) / "output"
            output.write_text("before=1\n", encoding="utf-8")
            for mode in ("", "unsigned-beta", "signpath"):
                env = dict(os.environ, GITHUB_REF_NAME="v3.6.0", MODE=mode, GITHUB_OUTPUT=str(output))
                run = subprocess.run([sys.executable, ROOT / "tools/signing_policy.py"],
                                     env=env, capture_output=True, timeout=15)
                self.assertEqual(run.returncode == 0, mode == "signpath", run.stderr)
            self.assertEqual(output.read_text(encoding="utf-8"), "before=1\nmode=signpath\n")
