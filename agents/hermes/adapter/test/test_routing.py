import unittest

from .test_support import (
    EXPECTED_TOOL_HEADER,
    GATEWAY_URL,
    FakeTransport,
    make_forwarder,
    rpc,
)


class RoutingTests(unittest.TestCase):
    def test_description_update_requires_verified_same_repo_draft(self):
        transport = FakeTransport()
        client = make_forwarder(transport)
        name = "update_pull_request"
        identity = {"owner": "andrewoconnor", "repo": "oconnordev", "pullNumber": 42}
        args = identity | {"body": "New text"}
        request = rpc("tools/call", {"name": name, "arguments": args})
        repo = {"full_name": "andrewoconnor/oconnordev"}
        pr = {
            "number": 42,
            "state": "open",
            "draft": True,
            "merged": False,
            "base": {"repo": repo},
            "head": {"repo": repo, "ref": "hermes/topic"},
        }
        transport.pr_result = {"structuredContent": pr}
        self.assertIn("result", client.handle(request))
        read, write = transport.gateway_calls
        self.assertEqual(
            read[3]["params"],
            {
                "name": "github___pull_request_read",
                "arguments": identity | {"method": "get"},
            },
        )
        self.assertEqual(
            write[3]["params"],
            {"name": "github___update_pull_request", "arguments": args},
        )
        self.assertEqual(write[2]["X-MCP-Tools"], EXPECTED_TOOL_HEADER)
        tools = client.handle(rpc("tools/list"))["result"]["tools"]
        schema = next(t["inputSchema"] for t in tools if t["name"] == name)
        self.assertFalse(schema["additionalProperties"])
        self.assertEqual(set(schema["properties"]), set(args))
        self.assertEqual(set(schema["required"]), set(args))
        self.assertNotIn("const", schema["properties"]["repo"])

        other = {"full_name": "andrewoconnor/openmw-nx2"}
        other_request = rpc(
            "tools/call", {"name": name, "arguments": args | {"repo": "openmw-nx2"}}
        )
        transport.gateway_calls.clear()
        self.assertIn("error", client.handle(other_request))
        self.assertEqual(len(transport.gateway_calls), 1)
        transport.pr_result = {
            "structuredContent": pr
            | {
                "base": {"repo": other},
                "head": {"ref": "hermes/port", "repo": other},
            }
        }
        transport.gateway_calls.clear()
        self.assertIn("result", client.handle(other_request))
        read, write = transport.gateway_calls
        self.assertEqual(read[3]["params"]["arguments"]["repo"], "openmw-nx2")
        self.assertEqual(write[3]["params"]["arguments"], args | {"repo": "openmw-nx2"})

        for change in (
            {"draft": False},
            {"merged": True},
            {"state": "closed"},
            {"number": 43},
            {"head": None},
            {"base": {}},
            {"head": {"ref": "hermes/x", "repo": {"full_name": "fork/oconnordev"}}},
            *(
                {"head": {"ref": ref, "repo": repo}}
                for ref in ("master", "hermes/", "x/hermes/x")
            ),
        ):
            with self.subTest(change=change):
                transport.gateway_calls.clear()
                transport.pr_result = {"structuredContent": pr | change}
                self.assertIn("error", client.handle(request))
                self.assertEqual(
                    [c[3]["params"]["name"] for c in transport.gateway_calls],
                    ["github___pull_request_read"],
                )
        for result in (
            {},
            {"isError": True, "structuredContent": pr},
            {"structuredContent": []},
        ):
            transport.pr_result = result
            self.assertIn("error", client.handle(request))

    def test_description_rejects_other_fields_and_repositories_before_forwarding(self):
        transport = FakeTransport()
        client = make_forwarder(transport)
        args = {
            "owner": "andrewoconnor",
            "repo": "oconnordev",
            "pullNumber": 42,
            "body": "New text",
        }
        for change in (
            {"title": "x"},
            {"draft": True},
            {"head": "hermes/x"},
            {"owner": "outside"},
            {"repo": "outside/openmw-nx2"},
            {"repo": ""},
            {"pullNumber": True},
            {"pullNumber": 0},
            {"body": None},
        ):
            result = client.handle(
                rpc(
                    "tools/call",
                    {"name": "update_pull_request", "arguments": args | change},
                )
            )
            self.assertIn("error", result)
        self.assertEqual(transport.gateway_calls, [])

    def test_native_settings_reads_use_exact_github_actions_and_manifest_header(self):
        for name in (
            "repository_ruleset_read",
            "list_repository_collaborators",
            "list_label",
            "get_label",
        ):
            with self.subTest(tool=name):
                transport = FakeTransport()
                arguments = {"owner": "andrewoconnor", "repo": "oconnordev"}
                if name == "repository_ruleset_read":
                    arguments.update(
                        level="repository", method="list", includes_parents=False
                    )
                result = make_forwarder(transport).handle(
                    rpc("tools/call", {"name": name, "arguments": arguments})
                )
                self.assertIn("result", result)
                self.assertEqual(
                    transport.gateway_calls[0][3]["params"],
                    {"name": "github___" + name, "arguments": arguments},
                )
                self.assertEqual(
                    transport.gateway_calls[0][2]["X-MCP-Tools"], EXPECTED_TOOL_HEADER
                )

    def test_github_call_is_forwarded_with_its_prefix_and_toolset_header(self):
        transport = FakeTransport()
        result = make_forwarder(transport).handle(
            rpc(
                "tools/call",
                {
                    "name": "get_file_contents",
                    "arguments": {
                        "owner": "andrewoconnor",
                        "repo": "sample",
                        "path": "src/main.py",
                    },
                },
            )
        )
        self.assertEqual(result["result"]["content"][0]["text"], "safe")
        self.assertEqual(
            transport.gateway_calls[0][3]["params"]["name"],
            "github___get_file_contents",
        )
        self.assertEqual(
            transport.gateway_calls[0][2]["X-MCP-Tools"], EXPECTED_TOOL_HEADER
        )

    def test_aws_call_is_forwarded_with_the_nested_prefix_and_no_toolset_header(self):
        # The client names the tool aws___list_regions; on the wire it becomes
        # aws___aws___aws___list_regions, because the security gateway and this
        # one each add a prefix on top of the server's own namespace.
        transport = FakeTransport()
        result = make_forwarder(transport).handle(
            rpc("tools/call", {"name": "aws___list_regions", "arguments": {}})
        )
        self.assertEqual(result["result"]["content"][0]["text"], "safe")
        self.assertEqual(
            transport.gateway_calls[0][3]["params"]["name"],
            "aws___aws___aws___list_regions",
        )
        self.assertNotIn(
            "x-mcp-tools", {key.lower() for key in transport.gateway_calls[0][2]}
        )

    def test_spacelift_call_is_forwarded_with_its_prefix_and_no_toolset_header(self):
        # Spacelift's upstream does not namespace its own tools, so the gateway
        # action is the single-prefixed spacelift___<tool>. The read-only
        # narrowing lives in the target's URL, not in a request header.
        transport = FakeTransport()
        result = make_forwarder(transport).handle(
            rpc("tools/call", {"name": "query", "arguments": {"operation": "stacks"}})
        )
        self.assertEqual(result["result"]["content"][0]["text"], "safe")
        self.assertEqual(
            transport.gateway_calls[0][3]["params"]["name"], "spacelift___query"
        )
        self.assertNotIn(
            "x-mcp-tools", {key.lower() for key in transport.gateway_calls[0][2]}
        )

    def test_one_token_serves_every_target(self):
        transport = FakeTransport()
        forwarder = make_forwarder(transport)
        forwarder.handle(
            rpc("tools/call", {"name": "get_file_contents", "arguments": {}})
        )
        forwarder.handle(
            rpc("tools/call", {"name": "aws___list_regions", "arguments": {}})
        )
        forwarder.handle(rpc("tools/call", {"name": "query", "arguments": {}}))
        self.assertEqual(transport.token_calls, 1)
        self.assertEqual(len(transport.gateway_calls), 3)

    def test_unknown_and_cross_target_names_are_rejected_without_forwarding(self):
        transport = FakeTransport()
        forwarder = make_forwarder(transport)
        for name in (
            "aws___get_presigned_url",
            "repository_info",
            "github___get_file_contents",
            # The raw wire action, which the client never sees and must not
            # reach by naming directly; the client name is one level shorter.
            "aws___aws___aws___list_regions",
            "spacelift___query",
            "mutate",
            "intent",
        ):
            self.assertEqual(
                forwarder.handle(rpc("tools/call", {"name": name}))["error"]["code"],
                -32602,
                name,
            )
        self.assertEqual(transport.gateway_calls, [])

    def test_unknown_methods_are_rejected_without_forwarding(self):
        transport = FakeTransport()
        self.assertEqual(
            make_forwarder(transport).handle(rpc("resources/read"))["error"]["code"],
            -32601,
        )
        self.assertEqual(transport.gateway_calls, [])

    def test_destination_cannot_be_overridden_by_tool_arguments(self):
        transport = FakeTransport()
        make_forwarder(transport).handle(
            rpc(
                "tools/call",
                {
                    "name": "get_file_contents",
                    "arguments": {
                        "owner": "andrewoconnor",
                        "repo": "sample",
                        "path": "src/main.py",
                        "url": "https://evil.invalid",
                    },
                },
            )
        )
        self.assertEqual(transport.gateway_calls[0][0], GATEWAY_URL)
        self.assertEqual(len(transport.gateway_calls), 1)
