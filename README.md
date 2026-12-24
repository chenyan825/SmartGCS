<p align="center">
  <img src="custom/docs/images/hero-poster.jpg" alt="SmartGCS — 新一代 AI 智能地面站" width="760">
</p>

<h1 align="center">SmartGCS</h1>

<p align="center">
  <strong>新一代 AI 智能无人机地面站 · 面向 PX4 / ArduPilot 的自然语言调参与航线工作流</strong>
</p>

<p align="center">
  <strong>简体中文</strong> · <a href="README.en.md">English</a>
</p>

<p align="center">
  <a href="https://github.com/chenyan825/SmartGCS/releases/latest"><img src="https://img.shields.io/github/v/release/chenyan825/SmartGCS?style=for-the-badge&color=0BB4D3&label=RELEASE" alt="Latest Release"></a>
  <a href="https://github.com/chenyan825/SmartGCS/releases/download/v1.1.0/SmartGCS-Setup-v1.1.0-win64.exe"><img src="https://img.shields.io/badge/Windows_10%2F11-下载安装包-0078D4?style=for-the-badge&logo=windows&logoColor=white" alt="Download Windows Installer"></a>
  <a href="https://github.com/mavlink/qgroundcontrol"><img src="https://img.shields.io/badge/Based_on-QGroundControl-1E293B?style=for-the-badge" alt="Based on QGroundControl"></a>
  <img src="https://img.shields.io/badge/Qt_6-C%2B%2B20-41CD52?style=for-the-badge&logo=qt&logoColor=white" alt="Qt 6 / C++20">
  <img src="https://img.shields.io/badge/AI-Built--in_%2B_MCP-8B5CF6?style=for-the-badge" alt="AI + MCP">
</p>

<p align="center">
  <a href="#快速开始"><strong>下载安装</strong></a> ·
  <a href="#界面预览">界面预览</a> ·
  <a href="#核心能力">核心能力</a> ·
  <a href="#设计理念">设计理念</a> ·
  <a href="#系统架构">系统架构</a> ·
  <a href="custom/docs/MCP接入说明.md">MCP 接入文档</a> ·
  <a href="#源码构建与打包">源码构建</a>
</p>

---

## 简介

**SmartGCS** 基于 [QGroundControl（QGC）](https://github.com/mavlink/qgroundcontrol) 构建，将 **内置 AI 对话助手（含语音输入）** 与 **标准 MCP 网关** 原生融入地面站，同时对界面视觉、交互手感、中文化覆盖和 `.kml` 航线工作流进行了系统级重构。

无论是用自然语言排查飞控告警、安全修改并回读参数，还是导入外部 `.kml` 航线、一键切换卫星/道路底图、自由拖拽钉住编辑面板，都可以在一套桌面地面站中流畅完成。

---

## 界面预览

<table>
  <tr>
    <td width="50%" align="center">
      <img src="custom/docs/images/flyview-ai.png" alt="飞行视图与内置 AI 助手"><br>
      <sub><b>飞行视图 & 内置 AI 助手</b> · <code>Ctrl+L</code> 侧边栏 · 语音输入 · 4 档安全策略</sub>
    </td>
    <td width="50%" align="center">
      <img src="custom/docs/images/planview.png" alt="规划视图与航线编辑"><br>
      <sub><b>规划视图</b> · 一键切换道路/卫星/混合 · 可拖拽/缩放/钉住航线编辑面板</sub>
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <img src="custom/docs/images/analyze.png" alt="分析工具"><br>
      <sub><b>分析工具</b> · 统一圆角悬浮框架 · 日志查看器 · 视频录制</sub>
    </td>
    <td width="50%" align="center">
      <img src="custom/docs/images/settings.png" alt="应用程序设置"><br>
      <sub><b>深度中文化设置</b> · <code>qgc_json_zh_CN.qm</code> 100% 完成</sub>
    </td>
  </tr>
</table>

---

## 核心能力

| 模块 | 能力亮点 |
| :--- | :--- |
| **内置 AI 对话侧边栏** | `Ctrl+L` 或右侧 `AI ‹` 把手随时呼出；支持 SSE 流式输出、Markdown / 表格渲染、**4 档安全策略直选弹窗**（只读 / 需确认 / 自动 / 免确认），兼容 DeepSeek / 通义千问 / OpenAI / Ollama。 |
| **语音输入（STT）** | 一键麦克风录音与实时电平波形，自动封装 16 kHz PCM → WAV，兼容 OpenAI `/audio/transcriptions` 接口（SiliconFlow SenseVoice、Whisper、Groq 等），支持中文 / 英文 / 自动识别。 |
| **密钥本地加密** | API Key 与 STT Key 通过 Windows **DPAPI（crypt32）** 写入即加密存储，UI 不可回显明文，旧明文自动迁移清除。 |
| **原生 MCP 网关** | 内置 Streamable HTTP（`/mcp`）、Legacy SSE（`/sse`）与 stdio 代理，连接时自动下发内置 `smartgcs` Skill 指引，可无缝接入 Claude Desktop、Cursor、Antigravity 等外部 AI 客户端。 |
| **`.kml` 航线转换** | 在「打开」或 `≡ → 导入 KML 航线...` 直接导入 `<Point>` / `<LineString>` 航线，兼容 `command / cmd / mav_cmd`、`hover_time`、`param2 / speed`、`param4`、`altitudeMode` 及 `.txt` 后缀 KML；导出采用 `QSaveFile` 原子写入并内嵌 `qgc_plan` 支持无损回环。 |
| **现代交互与视觉** | 悬浮圆角导航栏与统一细边线设计；地图左上角一键切换 **`道路 | 卫星 | 混合`**；「航线编辑」支持**自由拖动浮动、多边/角缩放、钉住/双击复位**；内嵌可折叠圆角 **`航线变换`** 卡片（偏移 / 重定位 / 旋转）。 |
| **深度中文化** | 全面补齐设置页、遥测速率、RTK / NTRIP、分析工具、规划面板与日志表头中文文案，优化小字比例至 **`0.88`**，阅读与点击更舒适。 |

---

## 设计理念

开源飞控（PX4 / ArduPilot）非常强大，但参数交互门槛长期偏高。

面对上千个英文缩写参数（如 `BAT_LOW_THR`、`MPC_Z_VEL_MAX_UP`、`COM_ARM_*`、`EKF2_*`），无论是刚入门的新手，还是专注业务应用、并不擅长底层调参的开发者，只要遇到一次 Prearm 告警或想调整悬停手感与低电返航策略，往往都要在手册、论坛和参数表之间反复跳转——**查参数难、看懂参数难、敢不敢改更难。**

**SmartGCS 希望把人与飞控的交互，从「记忆参数名 + 手动填数字」升级为「自然语言协作 + 安全确认闭环」：**

1. **读现场** — 直接问「*现在为什么不能解锁？*」，AI 自动读取实时遥测、告警与相关参数进行排查。
2. **讲明白** — 结合飞控真实元数据（说明、单位、范围、枚举、是否需重启），用中文解释清楚影响。
3. **可控改** — 默认 `confirm_write` 确认策略，在地面站内弹出修改卡片，由飞手确认后再安全写入。
4. **可核对** — 写入后自动回读参数值，结合遥测和告警状态验证修改效果。

---

## 系统架构

```mermaid
flowchart LR
    FC["PX4 / ArduPilot 飞控"] <-->|MAVLink| CORE["SmartGCS 核心层\n(QGC + KmlMissionConverter)"]
    CORE <--> UI["现代圆角 QML 界面\n(飞行 · 规划 · 分析 · 设置)"]
    CORE <--> AI["内置 AI 助手\n(流式对话 · STT 语音 · DPAPI)"]
    CORE <--> MCP["内置 MCP 网关\n(HTTP / SSE / stdio)"]
    MCP <--> AGENTS["外部 AI 客户端\n(Antigravity · Cursor · Claude)"]
```

---

## 快速开始

### 方式一：下载 Windows 11 安装包（推荐）

| 版本 | 下载 | 说明 |
| :--- | :--- | :--- |
| **`v1.1.0`** | [**SmartGCS-Setup-v1.1.0-win64.exe**](https://github.com/chenyan825/SmartGCS/releases/download/v1.1.0/SmartGCS-Setup-v1.1.0-win64.exe) | 101.48 MB · Windows 10/11 64 位 · 内置 VC++ 运行库、中英文向导、桌面/开始菜单快捷方式及完整卸载 |
| 校验文件 | [SmartGCS-Setup-v1.1.0-win64.exe.sha256](https://github.com/chenyan825/SmartGCS/releases/download/v1.1.0/SmartGCS-Setup-v1.1.0-win64.exe.sha256) | SHA-256: `017900a6afa1e8f81f0e3ce991de4d56f3943e4ad4be5bfeca33fd3a0cd1987a` |

安装完成后启动 **SmartGCS**：
- **使用内置 AI**：按 **`Ctrl+L`** 或点击右边缘 **`AI ‹`** 把手，填入任意 OpenAI 兼容 API（如 DeepSeek、通义千问、OpenAI 或本地 Ollama）即可开始对话；语音输入在 **设置 → AI 助手** 中开启。
- **使用外部 AI（MCP）**：进入 **设置 → AI MCP** 查看监听地址与 Token，复制 JSON 配置填入客户端即可。

### 常用对话示例

> 「帮我找出和电池告警有关的参数，解释当前值、单位和作用，先给建议。」
>
> 「现在为什么无法解锁？结合飞控告警和相关参数，列出排查步骤。」
>
> 「哪些参数和默认值不同？整理出来并说明它们会影响什么。」

<details>
<summary><b>展开查看：MCP 接入配置与本地 Python CLI</b></summary>

<br>

默认 Streamable HTTP 地址为 `http://127.0.0.1:19100/mcp`（实际端口与认证信息以 **设置 → AI MCP** 页面为准）：

```json
{
  "mcpServers": {
    "smartgcs": {
      "url": "http://127.0.0.1:19100/mcp"
    }
  }
}
```

客户端也可调用只读工具 `get_skill` 或读取资源 `smartgcs://skills/smartgcs` 获取内置 [`smartgcs` Agent Skill](custom/skills/smartgcs/SKILL.md)。完整配置说明见 [MCP 接入文档](custom/docs/MCP接入说明.md)。

在源码根目录还可以使用可选的本地 Python CLI：

```powershell
python custom/skills/smartgcs/scripts/smartgcs.py health
python custom/skills/smartgcs/scripts/smartgcs.py status
python custom/skills/smartgcs/scripts/smartgcs.py telemetry --groups vehicle,gps,battery
python custom/skills/smartgcs/scripts/smartgcs.py alerts --limit 30
python custom/skills/smartgcs/scripts/smartgcs.py params --query BAT --limit 30
python custom/skills/smartgcs/scripts/smartgcs.py params --changed --limit 50
```

</details>

---

## 源码构建与打包

<details>
<summary><b>展开查看：Windows 10/11 源码编译与 NSIS 打包步骤</b></summary>

<br>

**环境要求**：Git、MSVC 2022 Build Tools、Qt **6.10.3**（`msvc2022_64`）、CMake 3.28+、Ninja、Python、uv，打包安装包需 NSIS 3.x。

```powershell
git clone https://github.com/chenyan825/SmartGCS.git
cd SmartGCS

# 安装代码生成脚本依赖
uv sync --frozen --project tools --group scripts

# 编译并部署到 build/staging/
.\custom\tools\build_windows_c.cmd

# 打包 Windows 11 安装包与 SHA-256 校验文件到 build/installer/
.\custom\tools\build_windows_installer.cmd 1.1.0
```

构建脚本默认使用 `C:\Qt\6.10.3\msvc2022_64`，可通过环境变量 `QT_ROOT`、`VCVARS`、`CMAKE_EXE`、`NINJA_EXE`、`SMARTGCS_PYTHON` 自定义路径。详情参阅 [build_windows_c.cmd](custom/tools/build_windows_c.cmd) 与 [build_windows_installer.cmd](custom/tools/build_windows_installer.cmd)。

</details>

---

## 项目结构

| 路径 | 说明 |
| :--- | :--- |
| [`custom/src/AiAssistant/`](custom/src/AiAssistant/) | 内置 AI 对话管理、工具注册、增量消息模型与语音输入（STT） |
| [`custom/src/McpBridge/`](custom/src/McpBridge/) | 内置 MCP 网关（HTTP / SSE / 安全策略 / UI 自动化） |
| [`custom/res/`](custom/res/) | 品牌图标、AI 侧边栏、设置页与 Markdown 渲染器 |
| [`custom/docs/`](custom/docs/) | 接入文档、设计规范与界面展示图 |
| [`custom/tools/`](custom/tools/) | Windows 构建脚本、NSIS 安装包脚本、图标校验与 stdio 代理 |
| [`src/MissionManager/KmlMissionConverter.*`](src/MissionManager/) | `.kml` 航线解析、转换与无损导出模块 |
| [`src/GeoMap/`](src/GeoMap/) · [`src/PlanView/`](src/PlanView/) | 一键切图、可拖拽钉住面板与内嵌航线变换 |
| [`translations/`](translations/) | 深度中文化语言包（`qgc_json_zh_CN.ts` / `qgc_source_zh_CN.ts`） |

---

## 致谢与许可证

特别感谢 **[QGroundControl](https://github.com/mavlink/qgroundcontrol)** 开发团队及 MAVLink、PX4、ArduPilot、Qt、GStreamer 开源社区，SmartGCS 的地面站核心能力建立在这些优秀的开源项目之上。

- SmartGCS 新增代码遵循 [Apache 2.0 许可证](LICENSE)。
- 上游 QGroundControl 文件保留其原有 [Apache 2.0](LICENSE-APACHE) / [GPL v3](LICENSE-GPL) 许可说明。
- 欢迎通过 [Issues](https://github.com/chenyan825/SmartGCS/issues) 反馈建议与问题，或提交 Pull Request。

---

## Star History

[![Star History Chart](https://star-history.dera.page/svg?repos=chenyan825/SmartGCS&type=date&legend=top-left)](https://star-history.dera.page/#chenyan825/SmartGCS&type=date&legend=top-left)
