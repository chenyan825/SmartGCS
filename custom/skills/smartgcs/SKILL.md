---
name: smartgcs
description: >-
  通过零配置本地 CLI 网关直连运行中的 SmartGCS 无人机地面站，自动发现端口与密钥，
  无需配置 mcp_config.json 或重启客户端即可实时读取无人机遥测、电池、告警、航线与全部飞控参数，
  并按地面站安全策略修改参数、切换飞行模式、执行飞行控制及向地面站界面发送 AI 回应。
  Trigger on: "SmartGCS", "连接SmartGCS", "连接地面站", "地面站状态", "无人机状态",
  "查看飞控参数", "修改飞控参数", "飞控告警", "QGC状态".
---

# SmartGCS 地面站 AI 操控 Skill

无需手动编辑 `mcp_config.json`，也无需重启 Antigravity/IDE。只要 SmartGCS（`SmartGCS.exe`）正在运行，直接调用本 Skill 自带的 `scripts/smartgcs.py` 即可**自动读取当前监听端口与 Bearer Token**（从 Windows 注册表 `HKCU\Software\SmartGCS\McpBridge` 读取，并自动扫描 `19100-19109` 兜底）并与地面站完成实时交互。

## 调用方式

使用本机 Python 3，从 SmartGCS 源码根目录运行以下命令。

```powershell
python "custom/skills/smartgcs/scripts/smartgcs.py" <子命令> [参数]
```

## 标准工作流

1. **先探测连通与状态**：任何查询或操作前，先执行 `health` 或 `status`，确认地面站在线、当前安全策略（`readonly` / `confirm_write` / `auto` / `unrestricted`）以及是否有活动无人机连接。
2. **按需读遥测与告警**：
   - `telemetry --groups vehicle,gps,battery`：读取姿态、GPS、电量等核心遥测（避免一次性拉取全部无关分组）。
   - `alerts --limit 30`：查看 `prearmError` 和飞控 `STATUSTEXT` 告警。
   - `mission`：查看当前航线航点。
3. **参数查询与修改（先读后写）**：
   - 先用 `params --query <关键字>` 搜索目标参数，再用 `param-get <参数名>` 核对单位、最小/最大值、枚举项与是否需要重启。
   - 执行 `param-set <参数名> <值> --reason "<原因>"` 修改；若地面站处于 `confirm_write` 模式，命令会自动等待飞手在地面站界面点击「同意执行 / 拒绝」并直接返回结果；若处于 `auto` / `unrestricted` 模式则立即生效。
4. **向地面站界面回应**：
   - 完成诊断或操作后，可用 `notify "<结论>" --title "<标题>" --level info|warning|critical` 将关键提示直接推送到地面站飞行页右上角的 AI 助手浮层。

## 常用命令速查表

| 目的 | 命令 |
|---|---|
| 自动发现与健康检查 | `smartgcs.py health` |
| 无人机总览与模式/参数状态 | `smartgcs.py status` |
| 读取实时遥测（支持分组） | `smartgcs.py telemetry --groups vehicle,gps,battery` |
| 读取飞控告警与 Prearm 错误 | `smartgcs.py alerts --limit 30 --min warning` |
| 查看当前航线 | `smartgcs.py mission` |
| 搜索全部参数 / 仅看改动项 | `smartgcs.py params --query BAT --changed --limit 50` |
| 查看单个参数详情 | `smartgcs.py param-get BAT_LOW_THR` |
| 修改参数 | `smartgcs.py param-set BAT_LOW_THR 0.25 --reason "提高低电返航裕度"` |
| 刷新参数 | `smartgcs.py param-refresh [参数名]` |
| 切换飞行模式 | `smartgcs.py mode Hold --reason "原地悬停"` |
| 解锁 / 上锁 | `smartgcs.py arm on --reason "起飞前解锁"` / `smartgcs.py arm off` |
| 引导飞行指令 | `smartgcs.py fly takeoff --alt 10` / `rtl` / `land` / `pause` / `goto --lat ... --lon ...` |
| 向地面站推送 AI 回复 | `smartgcs.py notify "电量偏低建议返航" --title "AI 诊断" --level warning` |
| 查看待确认操作 | `smartgcs.py pending` |
| 无干扰截取地面站画面 | `smartgcs.py screenshot out.png` |
| 透传任意 MCP 工具 | `smartgcs.py call <tool_name> '{"key":"value"}'` |
