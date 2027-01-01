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
        for root in (
            "drumrollworld",
            "oconnordev",
            "production",
            "security",
            "tools",
            "general",
        ):
            target = (
                root.upper()
                if root in ("security", "tools", "general")
                else "PRODUCTION"
            )
            provider = (ROOT.parent / f"aws/{root}/providers.tf").read_text()
            self.assertNotIn("assume_role", provider)
            if root == "general":
                self.assertIn(
                    "allowed_account_ids = [local.general_account_id]", provider
                )
                self.assertRegex(
                    (ROOT.parent / "aws/general/cost-export.tf").read_text(),
                    r'general_account_id\s*=\s*local.accounts\["GENERAL"\]',
                )
                continue
            self.assertRegex(
                provider,
                rf'allowed_account_ids\s*=\s*\[local.accounts\["{target}"\]\]',
            )

    def test_phase_identity_check(self):
        source = (ROOT / "stacks.tf").read_text()
        match = re.search(r"phase => <<-SH\n(.*?)\n *SH", source, re.S)
        self.assertIsNotNone(match)
        for slug, other in (
            ("drumrollworld", "oconnordev-resume"),
            ("oconnordev-resume", "drumrollworld"),
            ("production", "drumrollworld"),
            ("security", "production"),
            ("tools", "security"),
            ("general", "tools"),
        ):
            for phase in ("plan", "apply"):
                self.check_identity(match[1], slug, other, phase)

    def check_identity(self, template, slug, other, phase):
        def expected_role(name, stage):
            if (
                name in ("production", "security", "tools", "general")
                and stage == "apply"
            ):
                return "spacelift"
            return f"spacelift-{name}-{stage}"

        target = {
            "security": "482921124454",
            "tools": "421680664125",
            "general": "905418422177",
        }.get(slug, "767397796791")
        hook = (
            template.replace("${phase}", phase)
            .replace("${site.account}", target)
            .replace("${site.roles[phase]}", expected_role(slug, phase))
            .replace("${site.label}", slug)
        )
        wrong = "apply" if phase == "plan" else "plan"
        for account, role, ok in (
            (target, expected_role(slug, phase), True),
            (target, expected_role(slug, wrong), False),
            (target, f"spacelift-{other}-{phase}", False),
            (target, "spacelift", expected_role(slug, phase) == "spacelift"),
            (
                "482921124454" if target == "767397796791" else "767397796791",
                expected_role(slug, phase),
                False,
            ),
            ("905418422177", "spacelift", slug == "general" and phase == "apply"),
            ("905418422177", expected_role(slug, phase), slug == "general"),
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
