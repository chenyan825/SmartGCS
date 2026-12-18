#!/usr/bin/env python3
"""Zero-config CLI gateway for SmartGCS.

Auto-discovers the running SmartGCS HTTP gateway (reads port & Bearer token from
Windows Registry HKCU\\Software\\SmartGCS\\McpBridge, or scans ports 19100-19109),
so any AI Agent with a Skill can inspect and control SmartGCS immediately without
editing mcp_config.json or restarting the host client.
"""

from __future__ import annotations

import argparse
import json
import os
import sys
import urllib.error
import urllib.request

try:
    import winreg
except ImportError:
    winreg = None  # Non-Windows fallback


def read_registry_config() -> tuple[str, int, str]:
    host = "127.0.0.1"
    port = 19100
    token = ""
    if winreg is None:
        return host, port, token
    try:
        key = winreg.OpenKey(winreg.HKEY_CURRENT_USER, r"Software\SmartGCS\McpBridge")
        try:
            h, _ = winreg.QueryValueEx(key, "mcpHost")
            if h and str(h).strip():
                host = str(h).strip()
        except FileNotFoundError:
            pass
        try:
            p, _ = winreg.QueryValueEx(key, "mcpPort")
            port = int(p)
        except (FileNotFoundError, ValueError):
            pass
        try:
            t, _ = winreg.QueryValueEx(key, "mcpToken")
            token = str(t).strip()
        except FileNotFoundError:
            pass
        winreg.CloseKey(key)
    except OSError:
        pass
    if host in ("0.0.0.0", "::", ""):
        host = "127.0.0.1"
    return host, port, token


def probe_health(base_url: str, timeout: float = 1.5) -> dict | None:
    try:
        with urllib.request.urlopen(base_url + "/health", timeout=timeout) as resp:
            if resp.status == 200:
                data = json.loads(resp.read().decode("utf-8"))
                if data.get("server") == "smartgcs-mcp":
                    return data
    except Exception:
        return None
    return None


def discover_gateway(explicit_url: str | None, explicit_token: str | None) -> tuple[str, str, dict]:
    reg_host, reg_port, reg_token = read_registry_config()
    token = explicit_token if explicit_token is not None else (os.environ.get("SMARTGCS_TOKEN") or reg_token)

    candidates: list[str] = []
    if explicit_url:
        candidates.append(explicit_url.rstrip("/").removesuffix("/mcp"))
    elif os.environ.get("SMARTGCS_URL"):
        candidates.append(os.environ["SMARTGCS_URL"].rstrip("/").removesuffix("/mcp"))
    else:
        candidates.append(f"http://{reg_host}:{reg_port}")
        for p in range(19100, 19110):
            u = f"http://127.0.0.1:{p}"
            if u not in candidates:
                candidates.append(u)

    for base in candidates:
        health = probe_health(base)
        if health is not None:
            return base, token, health

    raise SystemExit(
        json.dumps(
            {
                "ok": False,
                "error": "SmartGCS local gateway not reachable. Please start SmartGCS.exe and ensure AI MCP is enabled.",
                "checked": candidates[:4],
            },
            ensure_ascii=False,
            indent=2,
        )
    )


def post_json(base: str, path: str, token: str, payload: dict, timeout: float = 65.0) -> dict:
    headers = {"Content-Type": "application/json", "Accept": "application/json"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    req = urllib.request.Request(
        base + path,
        data=json.dumps(payload, ensure_ascii=False).encode("utf-8"),
        headers=headers,
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            return json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as exc:
        body = exc.read().decode("utf-8", errors="replace")
        raise SystemExit(json.dumps({"ok": False, "httpStatus": exc.code, "error": body}, ensure_ascii=False, indent=2))


def call_tool(base: str, token: str, name: str, arguments: dict) -> object:
    rpc = {
        "jsonrpc": "2.0",
        "id": 1,
        "method": "tools/call",
        "params": {"name": name, "arguments": arguments},
    }
    resp = post_json(base, "/mcp", token, rpc)
    if "error" in resp:
        return {"ok": False, "rpcError": resp["error"]}
    result = resp.get("result", {})
    content = result.get("content", [])
    is_err = result.get("isError", False)
    if content and isinstance(content[0], dict) and "text" in content[0]:
        text = content[0]["text"]
        try:
            parsed = json.loads(text)
            if isinstance(parsed, dict) and is_err:
                parsed.setdefault("isError", True)
            return parsed
        except json.JSONDecodeError:
            return {"ok": not is_err, "text": text}
    return result


def parse_scalar(raw: str) -> object:
    low = raw.lower()
    if low == "true":
        return True
    if low == "false":
        return False
    try:
        if "." in raw or "e" in low:
            return float(raw)
        return int(raw)
    except ValueError:
        return raw


def main() -> int:
    parser = argparse.ArgumentParser(prog="smartgcs", description="SmartGCS zero-config AI CLI gateway")
    parser.add_argument("--url", help="Override gateway base URL (e.g. http://127.0.0.1:19101)")
    parser.add_argument("--token", help="Override Bearer token")
    sub = parser.add_subparsers(dest="cmd", required=True)

    sub.add_parser("health", help="Auto-discover SmartGCS gateway and check health")
    sub.add_parser("status", help="Get active vehicle status, mode, armed, GPS, batteries, param readiness")

    p_tel = sub.add_parser("telemetry", help="Get live FactGroup telemetry")
    p_tel.add_argument("--groups", default="", help="Comma-separated FactGroup names (e.g. gps,battery,vehicle)")
    p_tel.add_argument("--meta", action="store_true", help="Include rawValue and field descriptions")

    p_al = sub.add_parser("alerts", help="Get MAVLink STATUSTEXT alerts and prearm errors")
    p_al.add_argument("--limit", type=int, default=30)
    p_al.add_argument("--min", dest="sev_min", default="debug")

    sub.add_parser("mission", help="Get current mission items")
    sub.add_parser("gimbal-status", help="Get C10 pod, MAVLink gimbal, and CameraRelay status")

    p_pl = sub.add_parser("params", help="Search/list vehicle parameters")
    p_pl.add_argument("--query", default="")
    p_pl.add_argument("--group", default="")
    p_pl.add_argument("--comp", type=int, default=-1)
    p_pl.add_argument("--changed", action="store_true")
    p_pl.add_argument("--limit", type=int, default=50)
    p_pl.add_argument("--offset", type=int, default=0)

    p_pg = sub.add_parser("param-get", help="Get full metadata & edit history for one parameter")
    p_pg.add_argument("name")
    p_pg.add_argument("--comp", type=int, default=-1)

    p_ps = sub.add_parser("param-set", help="Modify a vehicle parameter")
    p_ps.add_argument("name")
    p_ps.add_argument("value")
    p_ps.add_argument("--comp", type=int, default=-1)
    p_ps.add_argument("--reason", default="")

    p_pr = sub.add_parser("param-refresh", help="Refresh one or all parameters from vehicle")
    p_pr.add_argument("name", nargs="?", default="")
    p_pr.add_argument("--comp", type=int, default=-1)

    p_mode = sub.add_parser("mode", help="Switch vehicle flight mode")
    p_mode.add_argument("mode")
    p_mode.add_argument("--reason", default="")

    p_arm = sub.add_parser("arm", help="Arm or disarm vehicle")
    p_arm.add_argument("state", choices=["on", "off", "true", "false"])
    p_arm.add_argument("--force", action="store_true")
    p_arm.add_argument("--reason", default="")

    p_fly = sub.add_parser("fly", help="Send guided flight command")
    p_fly.add_argument("action", choices=["takeoff", "land", "rtl", "pause", "goto", "cancel_goto"])
    p_fly.add_argument("--alt", type=float)
    p_fly.add_argument("--lat", type=float)
    p_fly.add_argument("--lon", type=float)
    p_fly.add_argument("--alt-amsl", type=float)
    p_fly.add_argument("--smart", action="store_true")
    p_fly.add_argument("--reason", default="")

    p_gim = sub.add_parser("gimbal", help="Control C10 or MAVLink gimbal")
    p_gim.add_argument("target", choices=["c10", "mavlink"])
    p_gim.add_argument("action")
    p_gim.add_argument("--direction", default="")
    p_gim.add_argument("--nx", type=float)
    p_gim.add_argument("--ny", type=float)

    p_not = sub.add_parser("notify", help="Push an AI diagnostic message onto GCS FlyView UI")
    p_not.add_argument("message")
    p_not.add_argument("--title", default="AI 助手")
    p_not.add_argument("--level", choices=["info", "warning", "critical"], default="info")
    p_not.add_argument("--speak", action="store_true")

    p_prop = sub.add_parser("propose", help="Push an advisory proposal onto GCS FlyView UI")
    p_prop.add_argument("title")
    p_prop.add_argument("description")
    p_prop.add_argument("--type", dest="action_type", default="advisory")

    p_pend = sub.add_parser("pending", help="Check pending operator approvals")
    p_pend.add_argument("--id", dest="approval_id", default="")

    p_shot = sub.add_parser("screenshot", help="Capture non-intrusive grabWindow() PNG of GCS")
    p_shot.add_argument("path")

    p_call = sub.add_parser("call", help="Invoke any MCP tool directly with JSON arguments")
    p_call.add_argument("tool_name")
    p_call.add_argument("json_args", nargs="?", default="{}")

    args = parser.parse_args()
    base, token, health = discover_gateway(args.url, args.token)

    if args.cmd == "health":
        out = {"ok": True, "url": base, "health": health, "tokenDetected": bool(token)}
    elif args.cmd == "status":
        out = call_tool(base, token, "get_gcs_status", {})
    elif args.cmd == "telemetry":
        groups = [g.strip() for g in args.groups.split(",") if g.strip()]
        out = call_tool(base, token, "get_telemetry", {"groups": groups, "include_metadata": args.meta})
    elif args.cmd == "alerts":
        out = call_tool(base, token, "get_alerts", {"limit": args.limit, "severity_min": args.sev_min})
    elif args.cmd == "mission":
        out = call_tool(base, token, "get_mission", {})
    elif args.cmd == "gimbal-status":
        out = call_tool(base, token, "get_gimbal_status", {})
    elif args.cmd == "params":
        out = call_tool(
            base,
            token,
            "list_parameters",
            {
                "query": args.query,
                "group": args.group,
                "component_id": args.comp,
                "changed_only": args.changed,
                "limit": args.limit,
                "offset": args.offset,
            },
        )
    elif args.cmd == "param-get":
        out = call_tool(base, token, "get_parameter_detail", {"name": args.name, "component_id": args.comp})
    elif args.cmd == "param-set":
        out = call_tool(
            base,
            token,
            "set_parameter",
            {
                "name": args.name,
                "value": parse_scalar(args.value),
                "component_id": args.comp,
                "reason": args.reason,
            },
        )
    elif args.cmd == "param-refresh":
        out = call_tool(base, token, "refresh_parameters", {"name": args.name, "component_id": args.comp})
    elif args.cmd == "mode":
        out = call_tool(base, token, "set_flight_mode", {"mode": args.mode, "reason": args.reason})
    elif args.cmd == "arm":
        out = call_tool(
            base,
            token,
            "arm_disarm",
            {"arm": args.state in ("on", "true"), "force": args.force, "reason": args.reason},
        )
    elif args.cmd == "fly":
        params: dict[str, object] = {}
        if args.alt is not None:
            params["altitude"] = args.alt
        if args.lat is not None:
            params["lat"] = args.lat
        if args.lon is not None:
            params["lon"] = args.lon
        if args.alt_amsl is not None:
            params["altAmsl"] = args.alt_amsl
        if args.smart:
            params["smart"] = True
        out = call_tool(base, token, "flight_command", {"action": args.action, "params": params, "reason": args.reason})
    elif args.cmd == "gimbal":
        params = {}
        if args.direction:
            params["direction"] = parse_scalar(args.direction)
        if args.nx is not None:
            params["nx"] = args.nx
        if args.ny is not None:
            params["ny"] = args.ny
        out = call_tool(base, token, "gimbal_control", {"target": args.target, "action": args.action, "params": params})
    elif args.cmd == "notify":
        out = call_tool(
            base,
            token,
            "notify_operator",
            {"title": args.title, "message": args.message, "level": args.level, "speak": args.speak},
        )
    elif args.cmd == "propose":
        out = call_tool(
            base,
            token,
            "propose_action",
            {"title": args.title, "description": args.description, "action_type": args.action_type},
        )
    elif args.cmd == "pending":
        out = call_tool(base, token, "get_pending_actions", {"approval_id": args.approval_id})
    elif args.cmd == "screenshot":
        out = post_json(base, "/ui/screenshot", token, {"path": os.path.abspath(args.path)})
    elif args.cmd == "call":
        out = call_tool(base, token, args.tool_name, json.loads(args.json_args))
    else:
        raise SystemExit(2)

    print(json.dumps(out, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
