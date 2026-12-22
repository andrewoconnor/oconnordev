import json
import unittest
from types import SimpleNamespace
from unittest.mock import Mock, patch

from infra.aws.tools.lambdas.draftpr import draftpr

REPO = {"id": 183514975, "full_name": "andrewoconnor/oconnordev"}
PR = {
    "number": 42,
    "draft": True,
    "state": "open",
    "merged": False,
    "base": {"repo": REPO, "ref": "master"},
    "head": {"repo": REPO, "ref": "hermes/topic"},
    "body": "old",
}
ARGS = {"pullNumber": 42, "body": "## Updated ✓"}


def response(pr, status=200, etag='"a1"'):
    result = Mock(status=status)
    result.getheader.return_value = etag
    result.read.return_value = json.dumps(pr).encode()
    return result


class DraftDescriptionTests(unittest.TestCase):
    def setUp(self):
        self.context = SimpleNamespace(
            client_context=SimpleNamespace(
                custom={"bedrockAgentCoreToolName": "draftpr___updateDescription"}
            )
        )
        self.secret = self.enterContext(
            patch.object(draftpr, "github_token", return_value="fixture")
        )
        self.connect = self.enterContext(patch.object(draftpr, "HTTPSConnection"))
        self.client = self.connect.return_value

    def test_only_body_is_patched_and_verified(self):
        self.client.getresponse.side_effect = [
            response(PR),
            response({**PR, "body": ARGS["body"]}),
        ]
        self.assertEqual(
            draftpr.handler(ARGS, self.context), {"updated": True, "pullNumber": 42}
        )
        self.assertEqual(self.connect.call_args.args[0], "api.github.com")
        read, write = self.client.request.call_args_list
        path = "/repos/andrewoconnor/oconnordev/pulls/42"
        self.assertEqual(read.args, ("GET", path))
        self.assertEqual(write.args, ("PATCH", path))
        self.assertEqual(json.loads(write.kwargs["body"]), {"body": ARGS["body"]})
        self.assertEqual(write.kwargs["headers"]["If-Match"], '"a1"')
        self.client.close.assert_called_once()

    def test_rejects_spoofed_or_unexpected_arguments_before_secrets(self):
        for key in (
            "draft",
            "head",
            "base",
            "repo",
            "owner",
            "url",
            "title",
            "state",
            "maintainer_can_modify",
        ):
            self.assertIn("error", draftpr.handler({**ARGS, key: True}, self.context))
        for number in (True, "42", -1, 0, 1.5, "42/merge"):
            self.assertIn(
                "error", draftpr.handler({**ARGS, "pullNumber": number}, self.context)
            )
        for body in (None, {}, "a" * 65537):
            self.assertIn(
                "error", draftpr.handler({**ARGS, "body": body}, self.context)
            )
        self.context.client_context.custom["bedrockAgentCoreToolName"] = (
            "github___update_pull_request"
        )
        self.assertIn("error", draftpr.handler(ARGS, self.context))
        self.secret.assert_not_called()
        self.connect.assert_not_called()

    def test_github_metadata_denies_non_drafts_forks_wrong_heads_and_missing_fields(
        self,
    ):
        for change in (
            {"draft": False},
            {"draft": "true"},
            {"merged": True},
            {"state": "closed"},
            {"number": 43},
            {"base": {"repo": None}},
            {"head": None},
            *(
                {"head": {**PR["head"], "repo": repo}}
                for repo in (
                    None,
                    {**REPO, "id": 77},
                    {**REPO, "full_name": "fork/oconnordev"},
                )
            ),
            *(
                {"head": {**PR["head"], "ref": ref}}
                for ref in ("master", "hermes/", "other/hermes/topic", "Hermes/topic")
            ),
        ):
            with self.subTest(change=change):
                self.client.reset_mock()
                self.client.getresponse.return_value = response({**PR, **change})
                self.assertIn("error", draftpr.handler(ARGS, self.context))
                self.assertEqual(
                    [call.args[0] for call in self.client.request.call_args_list],
                    ["GET"],
                )

    def test_read_failures_never_write_or_follow_redirects(self):
        for result in (
            response({}, 302),
            response({}, 403),
            response(PR, etag=None),
            response(PR, etag='W/"123"'),
            response({}),
            response({"x": "x" * 1048576}),
        ):
            self.client.reset_mock()
            self.client.getresponse.return_value = result
            self.assertIn("error", draftpr.handler(ARGS, self.context))
            self.assertEqual(self.client.request.call_count, 1)

    def test_stale_or_unconfirmed_mutation_is_not_retried(self):
        for result in (
            response(PR, 412),
            response(PR),
            response({**PR, "body": ARGS["body"], "draft": False}),
            TimeoutError("sensitive"),
        ):
            self.client.reset_mock()
            self.client.getresponse.side_effect = [response(PR), result]
            result = draftpr.handler(ARGS, self.context)
            self.assertIn("error", result)
            self.assertNotIn("sensitive", str(result))
            self.assertEqual(self.client.request.call_count, 2)
