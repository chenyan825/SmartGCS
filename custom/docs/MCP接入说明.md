# SmartGCS 内置 MCP 服务器接入说明

## 1. 概述

SmartGCS 在地面站进程内部集成了符合 **MCP (Model Context Protocol)** 的本地服务端，同时支持三种标准接入方式，方便 Antigravity、Claude Desktop、Cursor 及各类自研 Agent 直接连接：

- **Streamable HTTP**（默认推荐）：`http://127.0.0.1:19100/mcp`
- **Legacy HTTP + SSE**（兼容旧版客户端）：`http://127.0.0.1:19100/sse`
- **Stdio 代理**：`custom/tools/mcp_stdio_proxy.py`

## 2. 设置与安全策略

打开地面站 **设置 → AI MCP**：
- **监听地址 / 端口**：默认 `127.0.0.1:19100`。
- **本机免密访问**：默认仅绑定 `127.0.0.1` 时免校验 Token，各类本机 Agent 填写 URL 即可即插即用；如勾选“本机 127.0.0.1 访问也强制校验 Token”或将监听地址改为局域网地址（如 `0.0.0.0`），则强制校验 `Bearer Token`。
- **AI 操作安全策略**：
  1. `readonly`（只读模式）：仅允许查询状态/遥测/告警/参数及向界面发送建议（`notify_operator`、`propose_action`），禁止改参和控制。
  2. `confirm_write`（安全确认模式，默认）：AI 发起改参、切换模式、解锁/上锁、起飞/降落/返航/指点飞行时，会在飞行界面的 **AI 助手浮层** 弹出确认卡片，MCP 工具调用会同步等待飞手点击（最多 55 秒）并直接把真实执行结果返回给 AI；超时未点则保持待确认卡片并返回 `pending_confirmation`。
  3. `auto`（自动执行模式）：AI 发起的写参数（通过 `FactMetaData` 校验后）与控制指令直接执行，适用于台架调试或仿真。

## 3. 提供的 MCP Resources

- `smartgcs://vehicle/active/summary`：当前活动无人机连接状态、模式、解锁、位置、Prearm 错误与参数就绪状态
- `smartgcs://vehicle/active/telemetry`：当前无人机全部 `FactGroup` 实时数据
- `smartgcs://vehicle/active/alerts`：飞控 `STATUSTEXT` 告警与统计
- `smartgcs://vehicle/active/parameters`：参数目录首页摘要
- `smartgcs://vehicle/active/mission`：当前任务航点列表
- `smartgcs://gimbal/c10/status`：MAVLink 云台、云卓 C10 吊舱及视频转发状态

## 4. 提供的 MCP Tools

- **观测类**：`get_gcs_status`、`get_telemetry`、`get_alerts`、`get_mission`、`get_gimbal_status`
- **参数类**：`list_parameters`、`get_parameter_detail`、`set_parameter`、`refresh_parameters`
- **控制类**：`set_flight_mode`、`arm_disarm`、`flight_command`、`gimbal_control`
- **AI 回应类**：`notify_operator`、`propose_action`、`get_pending_actions`

## 5. 客户端接入示例

### 方式 A：Streamable HTTP 直连（Antigravity / 支持 HTTP 的客户端）
```json
{
  "mcpServers": {
    "smartgcs": {
      "url": "http://127.0.0.1:19100/mcp"
    }
  }
}
```
（若启用了 Token 校验，可在地面站 **设置 → AI MCP** 点击“复制配置 JSON”，会自动带上 `headers.Authorization`。）

### 方式 B：Legacy SSE 客户端
```json
{
  "mcpServers": {
    "smartgcs": {
      "url": "http://127.0.0.1:19100/sse"
    }
  }
}
```

### 方式 C：Stdio 代理（Claude Desktop / Cursor / CLI Agent）
```json
{
  "mcpServers": {
    "smartgcs": {
      "command": "python",
      "args": [
        "C:/path/to/SmartGCS/custom/tools/mcp_stdio_proxy.py",
        "--url", "http://127.0.0.1:19100/mcp"
      ]
    }
  }
}
```
