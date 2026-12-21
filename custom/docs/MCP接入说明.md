# SmartGCS 内置 MCP 服务器接入说明

## 连接后获取操作 Skill

SmartGCS 将 `custom/skills/smartgcs/SKILL.md` 编译进程序。连接 MCP 即可获取服务端提供的指南，客户端无需额外安装 skill、下载源码或准备 Python：

| 入口 | 行为 |
| --- | --- |
| `initialize` → `result.instructions` | 连接初始化时返回完整 Skill 和当前操作策略 |
| `resources/list` / `resources/read` | 发现并读取 `smartgcs://skills/smartgcs`，类型为 `text/markdown` |
| `tools/call` → `get_skill` | 通过只读工具读取同一份指南，兼容主要使用工具的 AI 客户端 |

指南覆盖连接状态检查、PX4 / ArduPilot 参数搜索与解释、告警排查、修改确认、待确认结果处理及回读验证。三个入口读取同一份内置内容，避免独立副本产生差异。源码中的 Skill 更新后需要重新编译程序，再让客户端重新连接。

MCP 提供指南，但是否自动把 `instructions` 或资源放入模型上下文由客户端决定。若 AI 没有自动获取指南，可直接说：**「先调用 SmartGCS 的 get_skill，按照指南帮我排查参数。」** 这不会自动在客户端的本地 skills 目录安装文件。

相关机制见 [MCP 初始化规范](https://modelcontextprotocol.io/specification/2025-03-26/basic/lifecycle) 和 [MCP 资源规范](https://modelcontextprotocol.io/specification/2025-03-26/server/resources)。

工具调用示例：

```json
{
  "jsonrpc": "2.0",
  "id": 2,
  "method": "tools/call",
  "params": {
    "name": "get_skill",
    "arguments": {}
  }
}
```

只读集成检查可在启动地面站后运行；使用设置页显示的实际地址，如启用认证则通过环境变量 `SMARTGCS_TEST_TOKEN` 提供 Token：

```powershell
$env:SMARTGCS_TEST_URL = "http://127.0.0.1:19100/mcp"
python -m unittest discover -s custom/tests -p test_mcp_skill.py -v
```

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

- `smartgcs://skills/smartgcs`：内置 SmartGCS 操作 Skill（`text/markdown`），包含 PX4 / ArduPilot 参数调试流程，无需连接无人机即可读取
- `smartgcs://vehicle/active/summary`：当前活动无人机连接状态、模式、解锁、位置、Prearm 错误与参数就绪状态
- `smartgcs://vehicle/active/telemetry`：当前无人机全部 `FactGroup` 实时数据
- `smartgcs://vehicle/active/alerts`：飞控 `STATUSTEXT` 告警与统计
- `smartgcs://vehicle/active/parameters`：参数目录首页摘要
- `smartgcs://vehicle/active/mission`：当前任务航点列表
- `smartgcs://gimbal/c10/status`：MAVLink 云台、MAVLink 云台及视频转发状态

## 4. 提供的 MCP Tools

- **入门指南**：`get_skill`（只读，无需本地 Python 或源码）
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

