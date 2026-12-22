from __future__ import annotations

import re
import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3] / "infra/spacelift"


class RunBoundaryTests(unittest.TestCase):
    def test_only_tracked_master_reaches_init(self):
        source = (ROOT / "main.tf").read_text()
        match = re.search(r"trusted_init\s*=\s*<<-SH\n(.*?)\n *SH", source, re.S)
        self.assertIsNotNone(match)
        command = match[1].strip() + " && printf initialized"
        for kind, branch, allowed in (
            ("TRACKED", "master", True),
            ("TRACKED", "hermes/test", False),
            ("PROPOSED", "hermes/test", False),
            ("PROPOSED", "master", False),
            ("TASK", "master", False),
            ("DESTROY", "master", False),
            ("TESTING", "master", False),
            ("PARSE", "master", False),
            ("TRACKED", None, False),
            (None, "master", False),
        ):
            with self.subTest(kind=kind, branch=branch):
                env = {}
                if kind:
                    env["TF_VAR_spacelift_run_type"] = kind
                if branch:
                    env["TF_VAR_spacelift_commit_branch"] = branch
                result = subprocess.run(
                    ["sh", "-c", command], env=env, capture_output=True, text=True
                )
                self.assertEqual(result.returncode == 0, allowed)
                self.assertEqual(result.stdout, "initialized" if allowed else "")

    def test_no_fork_opt_in(self):
        for path in ROOT.rglob("*"):
            if path.suffix in {".tf", ".rego"} and ".terraform" not in path.parts:
                self.assertNotRegex(path.read_text(), r"\ballow_fork\b", str(path))
