"""Read-only integration checks against a running SmartGCS MCP endpoint.

Set SMARTGCS_TEST_URL to the /mcp endpoint and SMARTGCS_TEST_TOKEN if required.
Run: python -m unittest discover -s custom/tests -p test_mcp_skill.py -v
"""

from __future__ import annotations

import json
import os
import unittest
import urllib.request
from pathlib import Path


class McpSkillTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.url = os.environ.get("SMARTGCS_TEST_URL")
        if not cls.url:
            raise unittest.SkipTest("Set SMARTGCS_TEST_URL to a running SmartGCS /mcp endpoint")
        cls.headers = {"Content-Type": "application/json", "Accept": "application/json"}
        token = os.environ.get("SMARTGCS_TEST_TOKEN")
        if token:
            cls.headers["Authorization"] = f"Bearer {token}"
        cls.request_id = 0
        cls.skill = (
            (Path(__file__).resolve().parents[1] / "skills/smartgcs/SKILL.md")
            .read_bytes()
            .decode("utf-8")
        )
        cls.initialized = cls.rpc(
            "initialize",
            {
                "protocolVersion": "2025-03-26",
                "capabilities": {},
                "clientInfo": {"name": "smartgcs-skill-test", "version": "1.0"},
            },
        )["result"]
        cls.post({"jsonrpc": "2.0", "method": "notifications/initialized"})

    @classmethod
    def post(cls, payload):
        request = urllib.request.Request(
            cls.url,
            data=json.dumps(payload).encode("utf-8"),
            headers=cls.headers,
            method="POST",
        )
        with urllib.request.urlopen(request, timeout=10) as response:
            body = response.read()
        return json.loads(body) if body else {}

    @classmethod
    def rpc(cls, method, params):
        cls.request_id += 1
        return cls.post(
            {"jsonrpc": "2.0", "id": cls.request_id, "method": method, "params": params}
        )

    def test_handshake_provides_complete_bundled_skill(self):
        self.assertTrue(self.skill.strip())
        self.assertIn(self.skill, self.initialized["instructions"])
        status_result = self.rpc("tools/call", {"name": "get_gcs_status", "arguments": {}})[
            "result"
        ]
        self.assertFalse(status_result["isError"])
        status = json.loads(status_result["content"][0]["text"])
        connection_instructions = self.initialized["instructions"].split(self.skill, 1)[0]
        self.assertIn(status["mcpSafetyMode"], connection_instructions)

    def test_tools_only_clients_can_read_same_skill(self):
        tools = self.rpc("tools/list", {})["result"]["tools"]
        guide_tool = next(tool for tool in tools if tool["name"] == "get_skill")
        self.assertTrue(guide_tool["annotations"]["readOnlyHint"])
        result = self.rpc("tools/call", {"name": "get_skill", "arguments": {}})["result"]
        self.assertFalse(result["isError"])
        self.assertEqual(result["content"], [{"type": "text", "text": self.skill}])

    def test_resource_discovery_read_and_legacy_alias(self):
        resources = self.rpc("resources/list", {})["result"]["resources"]
        guide = next(item for item in resources if item["uri"] == "smartgcs://skills/smartgcs")
        self.assertEqual(guide["mimeType"], "text/markdown")
        for uri in (guide["uri"], "qgc://skills/smartgcs"):
            with self.subTest(uri=uri):
                contents = self.rpc("resources/read", {"uri": uri})["result"]["contents"]
                self.assertEqual(
                    contents, [{"uri": uri, "mimeType": "text/markdown", "text": self.skill}]
                )
        summary = self.rpc("resources/read", {"uri": "smartgcs://vehicle/active/summary"})[
            "result"
        ]["contents"][0]
        self.assertEqual(summary["mimeType"], "application/json")
        self.assertIsInstance(json.loads(summary["text"]), dict)
        error = self.rpc("resources/read", {"uri": "smartgcs://skills/unknown"})["error"]
        self.assertEqual(error["code"], -32602)


if __name__ == "__main__":
    unittest.main()
