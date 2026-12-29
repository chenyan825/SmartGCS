<p align="center">
  <img src="custom/docs/media/hero-ai-demo.webp" alt="SmartGCS — 新一代 AI 智能地面站动态演示" width="100%">
</p>

<h1 align="center">SmartGCS</h1>

<p align="center">
  <strong>新一代 AI 智能无人机地面站 · 面向 PX4 / ArduPilot 的自然语言调参、自动跳页定位与仿真闭环</strong>
</p>

<p align="center">
  <strong>简体中文</strong> · <a href="README.en.md">English</a>
</p>

<p align="center">
  <a href="https://github.com/chenyan825/SmartGCS/releases/latest"><img src="https://img.shields.io/github/v/release/chenyan825/SmartGCS?style=for-the-badge&color=0BB4D3&label=RELEASE" alt="Latest Release"></a>
  <a href="https://github.com/chenyan825/SmartGCS/releases/download/v1.1.0/SmartGCS-Setup-v1.1.0-win64.exe"><img src="https://img.shields.io/badge/Windows_10%2F11-下载安装包-0078D4?style=for-the-badge&logo=windows&logoColor=white" alt="Download Windows Installer"></a>
  <a href="custom/docs/media/smartgcs-showcase-1080p.mp4"><img src="https://img.shields.io/badge/1080p_演示片-带配乐_30s-8B5CF6?style=for-the-badge" alt="1080p Showcase Video"></a>
  <a href="https://github.com/mavlink/qgroundcontrol"><img src="https://img.shields.io/badge/Based_on-QGroundControl-1E293B?style=for-the-badge" alt="Based on QGroundControl"></a>
  <img src="https://img.shields.io/badge/Qt_6-C%2B%2B20-41CD52?style=for-the-badge&logo=qt&logoColor=white" alt="Qt 6 / C++20">
</p>

<p align="center">
  <a href="#功能动态演示"><strong>动态演示</strong></a> ·
  <a href="#界面预览">界面预览</a> ·
  <a href="#核心能力">核心能力</a> ·
  <a href="#设计理念">设计理念</a> ·
  <a href="#快速开始">下载安装</a> ·
  <a href="#系统架构">系统架构</a> ·
  <a href="custom/docs/MCP接入说明.md">MCP 接入文档</a> ·
  <a href="#源码构建与打包">源码构建</a>
</p>

---

## 简介

**SmartGCS** 基于 [QGroundControl（QGC）](https://github.com/mavlink/qgroundcontrol) 深度二次开发，将 **内置 AI 对话助手（流式回复 + 语音输入 + 自动跳页高亮）** 与 **标准 MCP 网关** 原生融入地面站，并补齐了 **1,836 项 PX4 参数全量离线汉化 + 独立模型 AI 参谋解析**、**PX4 `10x` 实时仿真模式**、**天地图 / 必应地图一键切换**、**`.kml` 航线无损转换** 与系统级性能内存优化。

> 你不需要死记 `GF_ACTION`、`BAT1_N_CELLS`、`EKF2_*` 这些缩写——直接用自然语言提问，SmartGCS 会带你**直接跳到对应设置页并高亮参数**，用中文讲清楚作用与风险，再由你确认安全写入。

---

## 功能动态演示

### ① AI 自然语言导航 · 自动跳页并聚光高亮

直接提问「*电子围栏越界后动作在哪里设置，只带我跳过去*」，内置 `navigate_gcs_ui (99ms)` 自动从飞行视图切入「配置 → 参数」，筛选并高亮 **`GF_ACTION`**，无需死记任何缩写。

<p align="center">
  <img src="custom/docs/media/demo-ai-navigate.webp" alt="AI 自然语言自动跳页并高亮参数" width="100%">
</p>

<br>

### ② 1,836 项参数离线汉化 + AI 参谋解析

支持 **`中文 | EN | 双语`** 毫秒秒切与双语搜索；点击任意参数弹窗内的 **`AI 解析`**，即用你自己的 API 快速流式讲解「作用 · 当前值 · 建议 · 风险」。

<p align="center">
  <img src="custom/docs/media/demo-param-ai-explain.webp" alt="离线中文参数与 AI 参谋解析" width="100%">
</p>

<br>

### ③ 地图底图瞬切 & PX4 `10x` 实时仿真

规划视图左上角一键切换 **`道路 / 卫星 / 混合`** 底图；无需真实飞机也能在 `10x` 倍速仿真中实时验证爬升（`40 m`）、转弯轨迹与自动返航。

<p align="center">
  <img src="custom/docs/media/demo-sim-flight.webp" alt="底图瞬切与 PX4 10x 实时仿真飞行" width="100%">
</p>

<br>

### 🎬 完整 1080p 演示片（含品牌 Logo 片头与合成配乐）

<p align="center">
  <a href="custom/docs/media/smartgcs-showcase-1080p.mp4">
    <img src="custom/docs/media/showcase-poster.jpg" alt="SmartGCS 1080p 完整演示片（含品牌片头与配乐）" width="100%">
  </a><br>
  <sub>点击封面查看 / 下载 <b><a href="custom/docs/media/smartgcs-showcase-1080p.mp4">smartgcs-showcase-1080p.mp4</a></b>（1920×1080 · 30fps · 30s · 7.94 MB · 含立体声配乐音效 · 可由 <a href="custom/tools/record_demo_video.py"><code>record_demo_video.py</code></a> 一键重渲）</sub>
</p>

---

## 界面预览

<table>
  <tr>
    <td width="50%" align="center">
      <img src="custom/docs/images/flyview-ai.png" alt="飞行视图与内置 AI 助手" width="100%"><br>
      <sub><b>飞行视图 & 内置 AI 助手</b> · <code>Ctrl+L</code> 侧边栏 · 悬浮快捷指令条 · 4 档安全策略</sub>
    </td>
    <td width="50%" align="center">
      <img src="custom/docs/images/planview.png" alt="规划视图与航线编辑" width="100%"><br>
      <sub><b>规划视图</b> · 一键切换道路/卫星/混合 · 可拖拽/缩放/钉住航线编辑面板</sub>
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <img src="custom/docs/images/analyze.png" alt="分析工具" width="100%"><br>
      <sub><b>分析工具</b> · 统一圆角悬浮框架 · 日志查看器 · 视频录制</sub>
    </td>
    <td width="50%" align="center">
      <img src="custom/docs/images/settings.png" alt="应用程序设置" width="100%"><br>
      <sub><b>深度中文化设置</b> · 引导式配置顺序 · 天地图按需显示与申请入口</sub>
    </td>
  </tr>
</table>

---

## 核心能力

| 模块 | 能力亮点 |
| :--- | :--- |
| **内置 AI 助手 & 快捷条** | `Ctrl+L` 或右侧边缘把手随时呼出（首次打开懒加载）；底部可移动悬浮 `AiQuickBar` 免展开侧边栏直发指令；支持 SSE 流式输出、Markdown / 表格渲染、**4 档安全策略直选**（只读 / 需确认 / 自动 / 免确认），兼容 DeepSeek / 通义千问 / OpenAI / Ollama。 |
| **自然语言 UI 导航高亮** | 接入 `navigate_gcs_ui` 与 `AiUiChoreographer` / `AiUiSpotlightOverlay`：说出需求即可自动跳转到对应设置页或参数表，并弹出柔和聚光高亮框引导操作。 |
| **全量离线汉化 + AI 解析** | 内置 `PX4ParameterFactMetaData.zh_CN.json`（**74 分组 · 1,836 参数 · 3,335 枚举 · 191 位掩码**）及 `enHash` 漂移保护；支持 `中文 / EN / 双语` 秒切与中英双语搜索；弹窗内 **`AI 解析`** 使用用户自有 API（支持为参数解析单独指定更快的模型并本地缓存）。 |
| **PX4 实时仿真模式** | 内置 `SimulationManager` + 悬浮 `SimControlPill`，支持 `1x / 2x / 5x / 10x` 倍速飞行、起飞 / 悬停 / 指点飞行 / 返航 / 降落 / 复位完整闭环，离线也能调试航线与配置。 |
| **语音输入（STT）** | 一键麦克风录音与实时电平波形，自动封装 16 kHz PCM → WAV，兼容 OpenAI `/audio/transcriptions` 接口（SiliconFlow SenseVoice、Whisper、Groq 等）。 |
| **密钥本地加密** | API Key、STT Key 与参数解析独立 Key 均经 Windows **DPAPI（crypt32）** 写入即加密存储，UI 不可回显明文。 |
| **原生 MCP 网关** | 内置 Streamable HTTP（`/mcp`）、Legacy SSE（`/sse`）与 stdio 代理，自动下发内置 `smartgcs` Skill 指引，可无缝接入 Antigravity、Cursor、Claude Desktop。 |
| **`.kml` 航线与底图工作流** | 直接导入 `.kml` / `.txt` 航线并支持 `qgc_plan` 无损回环导出；地图一键切换 **`道路 | 卫星 | 混合`**；天地图密钥栏按需显现并直达申请页。 |
| **现代视觉 & 性能工程** | 统一圆角悬浮语言与柔和动效（尊重系统减少动态效果）；引导式载具配置顺序 + `3×2` 大图传感器校准卡片；`O(1)` 参数缓存、轨迹 2,000 点滑动窗口、流式缓冲区收缩、空闲 GC 与隐藏动画门控（实测进入仿真内存降低 **~75 MB**，6 轮开关零泄漏）。 |

---

## 设计理念

开源飞控（PX4 / ArduPilot）非常强大，但参数交互门槛长期偏高。

面对上千个英文缩写参数，无论是刚入门的新手，还是专注业务应用的开发者，只要遇到一次告警或想调整返航与围栏策略，往往都要在手册、论坛和参数表之间反复跳转——**查参数难、看懂参数难、敢不敢改更难。**

**SmartGCS 的原则是「把复杂留给系统，不要留给用户」：**

1. **读现场** — 直接问「*现在为什么不能解锁？*」或「*围栏越界动作在哪里设置？*」，AI 自动读取遥测、告警与参数。
2. **指到位** — 软件自己利落跳到对应页面并高亮目标项，新手也能看懂设置位置。
3. **讲明白** — 结合真实飞控元数据与中文说明，讲清楚作用、当前值、建议与风险。
4. **可控改** — 默认 `confirm_write` 确认策略，确认后写入并自动回读验证效果。

---

## 系统架构

```mermaid
flowchart LR
    FC["PX4 / ArduPilot 飞控"] <-->|MAVLink| CORE["SmartGCS 核心层\n(QGC + Simulation + KML)"]
    CORE <--> UI["现代圆角 QML 界面\n(飞行 · 规划 · 分析 · 配置 · 设置)"]
    CORE <--> AI["内置 AI 助手\n(流式对话 · 导航高亮 · 参数解析 · STT)"]
    CORE <--> MCP["内置 MCP 网关\n(HTTP / SSE / stdio)"]
    MCP <--> AGENTS["外部 AI 客户端\n(Antigravity · Cursor · Claude)"]
```

---

## 快速开始

### 方式一：下载 Windows 11 安装包（推荐）

| 版本 | 下载 | 说明 |
| :--- | :--- | :--- |
| **`v1.1.0`** | [**SmartGCS-Setup-v1.1.0-win64.exe**](https://github.com/chenyan825/SmartGCS/releases/download/v1.1.0/SmartGCS-Setup-v1.1.0-win64.exe) | 101.48 MB · Windows 10/11 64 位 · 内置 VC++ 运行库、中英文向导与完整卸载 |
| 校验文件 | [SmartGCS-Setup-v1.1.0-win64.exe.sha256](https://github.com/chenyan825/SmartGCS/releases/download/v1.1.0/SmartGCS-Setup-v1.1.0-win64.exe.sha256) | SHA-256: `017900a6afa1e8f81f0e3ce991de4d56f3943e4ad4be5bfeca33fd3a0cd1987a` |

> *注：当前仓库源码包含 v1.1.0 之后的 AI 导航高亮、1,836 参数离线汉化、PX4 10x 仿真与性能优化更新，可按下方「源码构建」自行编译体验最新特性。*

### 常用对话示例

> 「帮我找到电子围栏越界后动作在哪里设置，只带我跳过去，不要修改参数。」
>
> 「帮我找出和电池告警有关的参数，解释当前值、单位和作用，先给建议。」
>
> 「现在为什么无法解锁？结合飞控告警和相关参数，列出排查步骤。」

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
<summary><b>展开查看：Windows 10/11 源码编译、NSIS 打包与宣传视频重渲</b></summary>

<br>

**环境要求**：Git、MSVC 2022 Build Tools、Qt **6.10.3**（`msvc2022_64`）、CMake 3.28+、Ninja、Python、uv，打包需 NSIS 3.x，重渲演示视频需 FFmpeg + Pillow + NumPy。

```powershell
git clone https://github.com/chenyan825/SmartGCS.git
cd SmartGCS

# 安装代码生成脚本依赖
uv sync --frozen --project tools --group scripts

# 编译并部署到 build/staging/
.\custom\tools\build_windows_c.cmd

# 打包 Windows 11 安装包与 SHA-256 校验文件到 build/installer/
.\custom\tools\build_windows_installer.cmd 1.1.0

# 一键重渲 README Animated WebP 与 1080p 带配乐宣传片（需已采集帧目录）
python .\custom\tools\record_demo_video.py --compose-only --frames-dir <frames_dir> --out-dir .\custom\docs\media
```

</details>

---

## 项目结构

| 路径 | 说明 |
| :--- | :--- |
| [`custom/src/AiAssistant/`](custom/src/AiAssistant/) | 内置 AI 对话管理、UI 导航编排（`AiUiChoreographer`）、参数快解缓存与语音输入（STT） |
| [`custom/src/Simulation/`](custom/src/Simulation/) | PX4 实时仿真管理器（`SimulationManager`） |
| [`custom/src/McpBridge/`](custom/src/McpBridge/) | 内置 MCP 网关（HTTP / SSE / 安全策略 / 离屏 UI 自动化） |
| [`custom/res/`](custom/res/) | 品牌图标、AI 侧边栏、悬浮快捷条、高亮聚光层、仿真胶囊与 Markdown 渲染器 |
| [`custom/docs/media/`](custom/docs/media/) | README 自动循环 Animated WebP、1080p 带配乐宣传片与封面图 |
| [`custom/tools/`](custom/tools/) | Windows 构建脚本、NSIS 打包脚本、图标校验与自动化演示视频合成工具 |
| [`src/QmlControls/ParameterLocalization.*`](src/QmlControls/) | `O(1)` 缓存的离线中文参数 Overlay 与 `enHash` 漂移检测 |
| [`src/FirmwarePlugin/PX4/PX4ParameterFactMetaData.zh_CN.json`](src/FirmwarePlugin/PX4/) | 全量 1,836 项 PX4 参数中文元数据 Overlay |
| [`src/MissionManager/KmlMissionConverter.*`](src/MissionManager/) | `.kml` 航线解析、转换与无损导出模块 |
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
