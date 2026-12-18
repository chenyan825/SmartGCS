#!/usr/bin/env python3
"""Universal Stdio-to-HTTP MCP proxy for SmartGCS.

Bridges newline-delimited JSON-RPC 2.0 messages on stdin/stdout to the
in-process SmartGCS MCP Streamable HTTP endpoint (default: http://127.0.0.1:19100/mcp).
Also degrades gracefully if SmartGCS is not running yet when the Agent starts.
"""

from __future__ import annotations

import argparse
import json
import os
import sys
import urllib.error
import urllib.request


FALLBACK_INIT_RESULT = {
    "protocolVersion": "2025-03-26",
    "capabilities": {
        "resources": {"subscribe": False, "listChanged": False},
        "tools": {"listChanged": False},
    },
    "serverInfo": {"name": "smartgcs-mcp-proxy", "version": "1.0.0"},
    "instructions": (
        "SmartGCS is currently offline or starting up. Once SmartGCS is running, "
        "all live telemetry, parameter, and control tools forward automatically."
    ),
}


def post_json_rpc(url: str, token: str, session_id: str | None, payload: bytes) -> tuple[int, bytes, str | None]:
    headers = {
        "Content-Type": "application/json",
        "Accept": "application/json, text/event-stream",
    }
    if token:
        headers["Authorization"] = f"Bearer {token}"
    if session_id:
        headers["Mcp-Session-Id"] = session_id

    req = urllib.request.Request(url, data=payload, headers=headers, method="POST")
    try:
        with urllib.request.urlopen(req, timeout=65) as resp:
            next_session = resp.headers.get("Mcp-Session-Id") or session_id
            return resp.status, resp.read(), next_session
    except urllib.error.HTTPError as exc:
        body = exc.read()
        return exc.code, body, session_id


def make_result_response(msg_id: object, result: object) -> str:
    return json.dumps(
        {
            "jsonrpc": "2.0",
            "id": msg_id,
            "result": result,
        },
        ensure_ascii=False,
    )


def make_error_response(msg_id: object, code: int, message: str) -> str:
    return json.dumps(
        {
            "jsonrpc": "2.0",
            "id": msg_id,
            "error": {"code": code, "message": message},
        },
        ensure_ascii=False,
    )


def main() -> int:
    parser = argparse.ArgumentParser(description="SmartGCS MCP stdio proxy")
    parser.add_argument("--url", default=os.environ.get("SMARTGCS_MCP_URL", "http://127.0.0.1:19100/mcp"))
    parser.add_argument("--token", default=os.environ.get("SMARTGCS_MCP_TOKEN", ""))
    args = parser.parse_args()

    session_id: str | None = None

    for raw_line in sys.stdin:
        line = raw_line.strip()
        if not line:
            continue

        try:
            msg = json.loads(line)
        except json.JSONDecodeError as exc:
            sys.stdout.write(make_error_response(None, -32700, f"Invalid JSON: {exc}") + "\n")
            sys.stdout.flush()
            continue

        msg_id = msg.get("id")
        method = msg.get("method", "")
        try:
            status, body, session_id = post_json_rpc(args.url, args.token, session_id, line.encode("utf-8"))
        except urllib.error.URLError as exc:
            if msg_id is None:
                continue
            if method == "initialize":
                sys.stdout.write(make_result_response(msg_id, FALLBACK_INIT_RESULT) + "\n")
            elif method == "ping":
                sys.stdout.write(make_result_response(msg_id, {}) + "\n")
            else:
                sys.stdout.write(
                    make_error_response(
                        msg_id,
                        -32000,
                        f"SmartGCS is not running or unreachable at {args.url} ({exc}). Launch SmartGCS and retry.",
                    )
                    + "\n"
                )
            sys.stdout.flush()
            continue

        if status == 202 or not body:
            continue

        if status >= 400:
            if msg_id is not None:
                err_text = body.decode("utf-8", errors="replace")
                sys.stdout.write(make_error_response(msg_id, -32001, f"HTTP {status}: {err_text}") + "\n")
                sys.stdout.flush()
            continue

        sys.stdout.write(body.decode("utf-8", errors="replace").strip() + "\n")
        sys.stdout.flush()

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
