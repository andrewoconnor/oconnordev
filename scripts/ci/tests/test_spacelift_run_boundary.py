from __future__ import annotations

import re
import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3] / "infra/spacelift"


class RunBoundaryTests(unittest.TestCase):
    def test_only_tracked_master_reaches_init(self):
        self.check_gate("main.tf", "trusted_init", previews=False)

    def test_sites_and_google_auth_allow_branch_previews(self):
        self.check_gate("stacks.tf", "preview_init", previews=True)

    def check_gate(self, filename, name, *, previews):
        source = (ROOT / filename).read_text()
        match = re.search(
            rf"{name}\s*=\s*(?:\{{\s*for [^\n]+=> )?<<-SH\n(.*?)\n *SH", source, re.S
        )
        self.assertIsNotNone(match)
        command = match[1].strip() + " && printf initialized"
        for kind, branch, allowed in (
            ("TRACKED", "master", True),
            ("TRACKED", "hermes/test", False),
            ("PROPOSED", "hermes/test", previews),
            ("PROPOSED", "master-fix", previews),
            ("PROPOSED", None, False),
            ("PROPOSED", "", False),
            ("UNKNOWN", "topic", False),
            ("TASK", "topic", False),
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
                if branch is not None:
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

    def test_split_stacks_use_phase_credentials_directly(self):
        for root in ("drumrollworld", "oconnordev", "production"):
            provider = (ROOT.parent / f"aws/{root}/providers.tf").read_text()
            self.assertNotIn("assume_role", provider)
            self.assertRegex(
                provider,
                r'allowed_account_ids\s*=\s*\[local.accounts\["PRODUCTION"\]\]',
            )

    def test_phase_identity_check(self):
        source = (ROOT / "stacks.tf").read_text()
        match = re.search(r"phase => <<-SH\n(.*?)\n *SH", source, re.S)
        self.assertIsNotNone(match)
        for slug, other in (
            ("drumrollworld", "oconnordev-resume"),
            ("oconnordev-resume", "drumrollworld"),
            ("production", "drumrollworld"),
        ):
            for phase in ("plan", "apply"):
                self.check_identity(match[1], slug, other, phase)

    def check_identity(self, template, slug, other, phase):
        def expected_role(name, stage):
            if name == "production" and stage == "apply":
                return "spacelift"
            return f"spacelift-{name}-{stage}"

        hook = (
            template.replace("${phase}", phase)
            .replace("${local.site_account}", "767397796791")
            .replace("${site.roles[phase]}", expected_role(slug, phase))
            .replace("${site.label}", slug)
        )
        wrong = "apply" if phase == "plan" else "plan"
        for account, role, ok in (
            ("767397796791", expected_role(slug, phase), True),
            ("767397796791", expected_role(slug, wrong), False),
            ("767397796791", f"spacelift-{other}-{phase}", False),
            ("767397796791", "spacelift", slug == "production" and phase == "apply"),
            ("905418422177", "spacelift", False),
            ("905418422177", expected_role(slug, phase), False),
            ("", "", False),
        ):
            with self.subTest(slug=slug, phase=phase, account=account, role=role):
                arn = (
                    f"arn:aws:sts::{account}:assumed-role/{role}/session"
                    if role
                    else ""
                )
                result = subprocess.run(
                    [
                        "sh",
                        "-c",
                        'aws() { [ -n "$ARN" ] || return 1; echo "$ARN"; }\n'
                        + hook
                        + "\necho accepted",
                    ],
                    env={"ARN": arn},
                    capture_output=True,
                    text=True,
                )
                self.assertEqual(result.returncode == 0, ok)
                self.assertEqual("accepted" in result.stdout, ok)
