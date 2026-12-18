---
name: smartgcs
description: Inspect live PX4 or ArduPilot vehicle data and troubleshoot flight controller parameters through SmartGCS MCP tools, with operator-approved writes and readback verification.
---

# SmartGCS: AI-assisted flight controller parameter troubleshooting

Help the operator find, understand, and adjust parameters on the connected PX4 or ArduPilot vehicle. Answer in the operator's language. Ground recommendations in live vehicle data and available parameter metadata.

## Connection and discovery

When connected through MCP, use the advertised tools directly. No local Python, source checkout, or separate skill installation is required. This guide is included in the server's `initialize.instructions`; retrieve it again with `get_skill` or `resources/read` at `smartgcs://skills/smartgcs`.

Call `get_gcs_status` before investigating a vehicle. Check connection, firmware identity, parameter readiness, armed state, available flight modes, and `mcpSafetyMode`. If no vehicle is connected or parameters are not ready, explain what the operator needs to connect or wait for; do not treat missing data as actual parameter values.

## Find and understand parameters

1. Clarify the symptom or desired behavior using the operator's request and current vehicle state.
2. Use `get_alerts` for flight controller messages and prearm errors, and `get_telemetry` for relevant groups. Request only the groups needed for the problem, such as `vehicle`, `gps`, or `battery`.
3. Search with `list_parameters`. The `query` matches names, groups, and descriptions; use `limit` and `offset` for pagination. `changed_only: true` selects parameters differing from available defaults, not a record of every change in this session.
4. Read each candidate with `get_parameter_detail` using the exact name and component ID. Explain its current value, units, description, range, enum options, default, and reboot requirement when metadata provides them.

PX4 and ArduPilot names, units, and semantics differ across firmware versions. Discover the connected vehicle's parameters rather than transferring names or numeric values between firmware families. Distinguish a parameter's allowed range from a value appropriate for this airframe; report missing metadata or uncertainty rather than inventing a setting.

## Propose, apply, and verify a change

- Explain the current value, proposed value, units, reason, expected effect, and reboot requirement before a requested write. Stay within the operator's requested scope; diagnosing a problem alone does not authorize unrelated changes.
- Use `set_parameter` with the exact `name`, `value`, optional `component_id`, and a meaningful `reason`. SmartGCS validates through QGC's Fact System and enforces the active operating policy.
- In `readonly`, do not attempt writes or controls. In `confirm_write`, wait for the operator's approval card in SmartGCS. In `auto` or `unrestricted`, writes can execute immediately: preserve the operator's requested scope and do not change the safety mode or bypass a rejected operation.
- Inspect the returned result. A `pending_confirmation` response is not a completed write. Use `get_pending_actions` with the returned approval ID to inspect its state; do not resubmit the same write while it is pending. If rejected, stop that action. If a request times out or fails ambiguously, read the current value before considering any retry.
- After a successful write, call `get_parameter_detail` again. Use `refresh_parameters` for the exact parameter when a fresh vehicle read is needed. Compare the result with the intended value and report whether a reboot is still needed. A readback confirms the parameter value, not flight performance; use relevant telemetry and alerts to assess the observed effect.

Parameter troubleshooting does not require arming, takeoff, mode changes, or gimbal movement. Use those separate control tools only when the operator's request calls for them, using the connected vehicle's supported modes and the active policy.

## Operator feedback

Summarize the evidence, proposed or completed changes, pending approvals, verification results, and remaining uncertainty in the conversation. When ground station feedback is useful to the requested task, `notify_operator` can show the conclusion in the Fly View. `propose_action` posts an advisory card; acknowledging it does not execute a parameter write.

## MCP tool examples

Tool arguments are JSON objects. Start with `get_gcs_status` and adapt queries to the current vehicle:

| Purpose | Tool | Example arguments |
| --- | --- | --- |
| Read this guide | `get_skill` | `{}` |
| Inspect vehicle and operating policy | `get_gcs_status` | `{}` |
| Search battery-related parameters | `list_parameters` | `{"query":"BAT","limit":30,"offset":0}` |
| List deviations from defaults | `list_parameters` | `{"changed_only":true,"limit":50,"offset":0}` |
| Inspect a discovered parameter | `get_parameter_detail` | `{"name":"<exact name from search>"}` |
| Read recent warnings | `get_alerts` | `{"limit":30,"severity_min":"warning"}` |
| Read selected telemetry | `get_telemetry` | `{"groups":["vehicle","gps","battery"]}` |
| Inspect a pending approval | `get_pending_actions` | `{"approval_id":"<returned approval ID>"}` |

Example requests / 使用示例：

- “帮我找电池告警相关参数，解释当前值和单位，先给建议。”
- “为什么无法解锁？结合告警与参数给出排查步骤。”
- “Find settings that differ from defaults and explain what they affect.”

## Optional local CLI

If MCP tools are unavailable and you have the source checkout on the same machine as SmartGCS, the bundled CLI can discover its local endpoint and token. Run from the source root:

```powershell
python custom/skills/smartgcs/scripts/smartgcs.py health
python custom/skills/smartgcs/scripts/smartgcs.py status
python custom/skills/smartgcs/scripts/smartgcs.py params --query BAT --limit 30
python custom/skills/smartgcs/scripts/smartgcs.py --help
```

The CLI is an alternative transport for the same workflow. It is not required for direct MCP clients.
