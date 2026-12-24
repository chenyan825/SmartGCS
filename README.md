<p align="center">
  <img src="custom/res/icons/SmartGCS.png" alt="SmartGCS Logo" width="160">
</p>

<h1 align="center">SmartGCS</h1>

<p align="center">
  <strong>简体中文</strong> | <a href="README.en.md">English</a>
</p>

<p align="center">
  <strong>Smarter Ground Control Station · 面向 PX4 / ArduPilot 的 AI 调参助手</strong><br>
  让 AI 帮你读懂飞控参数、排查问题，让无人机调试更方便。
</p>

<p align="center">
  <a href="https://github.com/mavlink/qgroundcontrol"><img src="https://img.shields.io/badge/Based_on-QGroundControl-168BFF?style=flat-square" alt="Based on QGroundControl"></a>
  <img src="https://img.shields.io/badge/C%2B%2B-20-00599C?style=flat-square" alt="C++20">
  <img src="https://img.shields.io/badge/Qt-6-41CD52?style=flat-square" alt="Qt 6">
  <img src="https://img.shields.io/badge/AI-MCP-8B5CF6?style=flat-square" alt="AI MCP">
  <img src="https://img.shields.io/badge/Build-Windows-0078D4?style=flat-square" alt="Windows build">
</p>

<p align="center">
  <a href="#功能亮点">功能亮点</a> ·
  <a href="#快速开始">快速开始</a> ·
  <a href="custom/docs/MCP接入说明.md">MCP 接入文档</a> ·
  <a href="https://github.com/chenyan825/SmartGCS/releases">下载与发布</a> ·
  <a href="#致谢">致谢 QGC</a>
</p>

---

## 关于 SmartGCS

**SmartGCS** 希望让使用 **PX4 或 ArduPilot（APM）** 的用户，通过 AI 更方便地查询、理解和调试无人机飞控参数。

项目基于 [QGroundControl（QGC）](https://github.com/mavlink/qgroundcontrol)，通过内置 **MCP（Model Context Protocol）服务**，把地面站里的真实参数、参数说明、遥测和告警提供给外部 AI 客户端。你可以用自然语言描述问题，让 AI 结合当前连接的飞控数据查找相关参数、解释含义、提出修改建议，并在确认后执行支持的参数修改。

**核心目标是缩短从「发现问题」到「找到参数、理解参数、验证修改」的路径。** 飞行监控、任务规划等 QGC 基础功能，为这个调试过程提供实时上下文。

AI 交互既可以通过**内置 AI 对话侧边栏**（按 `Ctrl+L` 打开，或点击右边缘 `AI ‹` 把手，支持流式对话、Markdown 渲染与安全确认）直接使用，也可以通过内置 **MCP 服务**接入 Antigravity、Claude Desktop、Cursor 等外部 AI 客户端；SmartGCS 负责连接地面站数据与操作工具，具体参数和可用功能以当前飞控、固件及参数元数据为准。

> 感谢 QGroundControl 开发团队和所有贡献者。SmartGCS 的地面站核心能力建立在 QGC 的开源成果之上，自定义品牌与 AI 扩展主要位于 [`custom/`](custom/) 目录。

## 为什么做 SmartGCS（心路历程）

接触 PX4 / ArduPilot 开源飞控的人，几乎都踩过同一个坑：**功能极其强大，但参数门槛太高了。**

动辄上千个英文缩写参数（比如 `BAT_LOW_THR`、`MPC_Z_VEL_MAX_UP`、`COM_ARM_*`、`EKF2_*`），对于刚入门的新手或者专注业务应用、并不擅长底层调参的开发者来说，每次飞控报一个 Prearm 错误、或者想微调一下悬停手感与低电返航策略，都要在文档、论坛和参数表之间反复横跳——**查参数难、看懂参数难、敢不敢改更难。**

这正是 **PX4 等开源飞控长期以来的一大体验短板**：飞控本身很专业，但人与飞控之间的交互依然停留在“记忆参数名 + 手动填数字”的时代。

于是我就萌生了一个想法：**能不能把 AI 直接放进地面站里，让不懂调参的人也能用自然语言直接跟无人机“对话”？**

不需要背诵参数名，不需要自己翻英文手册：
- 直接说“*现在为什么不能解锁？*”，AI 就帮你结合实时告警和相关参数排查原因；
- 直接说“*帮我把低电返航阈值调高一点，先告诉我影响再改*”，AI 就去查真实参数元数据、解释含义、生成确认卡片，等你点同意后再安全写入并回读核对；
- 同时保留完整的 **内置 AI 侧边栏 + MCP 网关**，无论你是想开箱即用直接聊天调参，还是想接入自己的 Agent 工作流，都可以一套地面站搞定。

SmartGCS 还在持续迭代中，希望它能真正降低开源无人机的上手门槛，让更多人把精力放在创造和飞行本身，而不是被参数表劝退。

## 界面预览

| 飞行视图 & 内置 AI 助手（含语音输入） | 规划视图（KML 导入 / 可拖拽钉住面板 / 一键切图） |
| :---: | :---: |
| ![SmartGCS 飞行视图与 AI 助手](custom/docs/images/flyview-ai.png) | ![SmartGCS 规划视图](custom/docs/images/planview.png) |

| 分析工具（统一圆角布局） | 应用程序设置（深度中文化） |
| :---: | :---: |
| ![SmartGCS 分析工具](custom/docs/images/analyze.png) | ![SmartGCS 应用程序设置](custom/docs/images/settings.png) |

## 功能亮点

### 地面站体验与航线工作流增强

- **内置 AI 对话侧边栏 + 语音输入（STT）**：按 `Ctrl+L` 或点击右边缘 `AI ‹` 把手展开；支持流式 Markdown、4 档安全策略直选弹窗（`只读 / 需确认 / 自动 / 免确认`）、Windows DPAPI API Key 写入即加密，以及兼容 OpenAI `/audio/transcriptions` 的语音转文字输入。
- **一键切换底图图层**：在飞行 / 规划 / 日志地图左上角直接点击 **`道路 | 卫星 | 混合`** 胶囊切换，无需进入设置页（当前地图源不支持时自动平滑回退到 Bing 对应图层）。
- **可自由拖拽、缩放与钉住的航线编辑面板**：支持拖动标题栏自由浮动、双击复位并重新钉住右侧、多边/角自由调整宽高；内置可折叠圆角 **`航线变换`** 卡片（`偏移 | 重定位 | 旋转` 三段式切换）。
- **`.kml` 航线文件解析转换与无损导出**：在规划视图「打开」或 `≡ → 导入 KML 航线...` 直接导入 `<Point>` / `<LineString>` KML（兼容 `command/cmd/mav_cmd`、`hover_time`、`param2/speed`、`param4`、`altitudeMode` 及 `.txt` 后缀 KML），并支持嵌入 `qgc_plan` 的无损原子导出。
- **全局圆角视觉重构 & 深度中文化**：统一悬浮圆角卡片、柔和暗色遮罩与细边线，消除黑边与刺眼白线，放大舒适小字比例（`0.88`），`qgc_json_zh_CN.qm` 已达成 **100% 完成**。

### 以飞控参数调试为核心

| 能力 | 说明 |
| --- | --- |
| 🔎 帮你找到相关参数 | 按名称、分组或说明搜索参数，也可筛选与默认值不同的参数 |
| 📖 帮你理解参数 | 向 AI 提供参数说明、单位、范围、枚举、默认值和重启要求等已有元数据，辅助解释参数含义 |
| 🩺 结合现场数据排查 | 读取当前无人机遥测、飞控告警与参数，让 AI 结合实际状态提出排查建议 |
| ⚙️ 确认后修改与回读 | 通过 QGC Fact System 请求修改，按操作策略确认后执行，再查询或刷新参数核对结果 |
| 💬 飞手交互 | 在飞行页展示 AI 提示、操作建议和待确认卡片；默认使用 `confirm_write` 确认策略 |
| 🔌 连接你使用的 AI | 内置 MCP 服务，支持 Streamable HTTP、Legacy SSE 和 stdio 代理 |
| 🛠️ 随 MCP 提供操作指南 | 连接时提供内置 Skill，另可通过资源或 `get_skill` 读取；本地 Python CLI 可选 |

此外也提供飞行与云台控制工具，具体可用操作取决于飞控与设备支持。

### 你可以怎样使用

连接飞控并接入 AI 客户端后，可以尝试这样描述需求：

> 「帮我找出和电池告警有关的参数，解释当前值、单位和作用，先给建议。」
>
> 「现在为什么无法解锁？结合飞控告警和相关参数，帮我列出排查步骤。」
>
> 「哪些参数和默认值不同？帮我整理出来，说明它们可能影响什么。」
>
> 「确认这个参数的取值范围和是否需要重启，等我确认修改后，再读取结果核对。」

一次调试可以按下面的流程进行：

1. **读现场**：获取当前飞控、遥测、告警与参数状态。
2. **找参数**：由 AI 搜索相关参数，并结合已有元数据解释含义。
3. **审建议**：查看修改理由、当前值、目标值及影响，在地面站确认需要执行的操作。
4. **验结果**：回读参数，并结合遥测和告警继续验证实际效果。

### 来自 QGroundControl 的地面站基础

- **飞行监控**：地图、仪表和实时遥测，多机连接与监控。
- **任务规划**：航点编辑、测绘与结构扫描等任务。
- **设备配置**：传感器校准、遥控器、飞行模式与电源配置。
- **视频与调试**：基于 GStreamer 的视频流、录像，以及 MAVLink Inspector、控制台和日志工具。

## 快速开始

### 1. 下载 Windows 11 安装包并启动

直接前往 [GitHub Releases](https://github.com/chenyan825/SmartGCS/releases) 下载最新 **`SmartGCS-Setup-v1.1.0-win64.exe`** 安装包（支持 Windows 10/11 64 位，内置 VC++ 运行库自动安装、中英文安装向导、桌面/开始菜单快捷方式及完整卸载）。

如需从源码构建或自行打包安装包，参见下方的 [Windows 构建](#windows-构建)。

运行 `SmartGCS.exe`，连接飞控或仿真环境，按 **`Ctrl+L`** 打开内置 **AI 助手**（在设置 → AI 助手中配置 API Key 与语音输入），或进入 **设置 → AI MCP** 查看 MCP 服务状态、监听地址和操作策略。

### 2. 接入 AI 客户端

默认 Streamable HTTP 地址为：

```text
http://127.0.0.1:19100/mcp
```

对于使用 `mcpServers` 配置且支持 HTTP 的客户端，可参考：

```json
{
  "mcpServers": {
    "smartgcs": {
      "url": "http://127.0.0.1:19100/mcp"
    }
  }
}
```

实际地址以设置页为准。启用 Token 校验后，可以使用设置页的 **复制配置 JSON** 获取包含认证信息的配置。Legacy SSE、stdio 代理及各项设置见 [MCP 接入说明](custom/docs/MCP接入说明.md)。

### 3. 获取操作指南与使用可选 CLI

[`smartgcs` Agent Skill](custom/skills/smartgcs/SKILL.md) 已内置到程序中。MCP 连接初始化时，服务端通过 `instructions` 返回完整操作指南，让支持该字段的客户端可以把参数排查、修改确认和回读验证流程交给 AI，**无需另外下载源码或安装 skill**。

客户端也可以调用只读工具 `get_skill`，或读取资源 `smartgcs://skills/smartgcs` 获取同一份指南。是否自动把连接指引交给模型，取决于 AI 客户端；如果没有自动加载，可以对 AI 说：**「先调用 SmartGCS 的 get_skill，按指南帮我排查参数。」**

如果你在运行地面站的电脑上有源码，也可以选择本地 Python CLI。从源码根目录执行：

```powershell
# 自动发现服务并检查连通性
python custom/skills/smartgcs/scripts/smartgcs.py health

# 查看当前无人机状态
python custom/skills/smartgcs/scripts/smartgcs.py status

# 按需读取遥测与告警
python custom/skills/smartgcs/scripts/smartgcs.py telemetry --groups vehicle,gps,battery
python custom/skills/smartgcs/scripts/smartgcs.py alerts --limit 30

# 搜索电池相关参数，具体结果取决于当前飞控
python custom/skills/smartgcs/scripts/smartgcs.py params --query BAT --limit 30

# 查看与默认值不同的参数
python custom/skills/smartgcs/scripts/smartgcs.py params --changed --limit 50
```

默认 `confirm_write` 策略下，参数写入和飞行控制请求需要飞手在地面站内确认。完整命令和工作流见 [Skill 说明](custom/skills/smartgcs/SKILL.md)。

## Windows 构建

SmartGCS 已有 Windows 构建产物，当前自定义脚本使用 **MSVC 2022 + Qt 6.10.3**。QGroundControl 上游支持其他桌面和移动平台；SmartGCS 自定义功能在这些平台上的构建与验证仍需分别完成。

### 准备环境

- Git、MSVC 2022 Build Tools（C++ 工具链）。
- Qt 6.10.3，使用 `msvc2022_64` 套件，并安装上游构建指南要求的模块。
- CMake 3.28 或更高版本、Ninja、Python，以及用于安装锁定 Python 依赖的 uv。
- 完整依赖与配置方式参见 [QGC 构建指南](docs/en/qgc-dev-guide/getting_started/index.md) 和 [项目工具说明](tools/README.md)。

### 获取源码并编译

```powershell
git clone https://github.com/chenyan825/SmartGCS.git
cd SmartGCS

# 安装代码生成脚本所需的锁定依赖
uv sync --frozen --project tools --group scripts

.\custom\tools\build_windows_c.cmd
```

脚本默认使用 `C:\Qt\6.10.3\msvc2022_64`，自动查找 MSVC，并从 `PATH` 查找 CMake、Ninja。Python 优先使用 `tools/.venv` 中的项目环境，再尝试已有构建缓存与 `PATH`。需要调整工具路径时，可设置 `QT_ROOT`、`VCVARS`、`CMAKE_EXE`、`NINJA_EXE` 或 `SMARTGCS_PYTHON`，详见 [构建脚本](custom/tools/build_windows_c.cmd)。

构建完成后，部署目录为：

```text
build/staging/
├── bin/SmartGCS.exe
├── lib/
└── libexec/
```

运行和分发时请保留完整部署目录，确保 Qt、QML 与 GStreamer 运行时可被找到。

构建脚本还会生成 **`build/SmartGCS.lnk` 启动快捷方式**，并检查构建目录与部署目录中程序的所有 Windows 图标帧是否与 SmartGCS 图标一致。旧构建残留的 `build/Release/QGroundControl.exe` 会归档到 `build/previous-release/`，避免混淆启动入口。

### 打包 Windows 11 安装包（NSIS）

安装 NSIS 3.x 后，在构建完成的基础上执行：

```powershell
.\custom\tools\build_windows_installer.cmd 1.1.0
```

生成的安装包与校验文件位于 `build/installer/SmartGCS-Setup-v1.1.0-win64.exe` 与 `.sha256`（已被 `.gitignore` 忽略，发布时上传至 GitHub Releases）。

## 项目结构

| 路径 | 内容 |
| --- | --- |
| [`custom/src/`](custom/src/) | SmartGCS 插件、飞行页扩展与 MCP Bridge 实现 |
| [`custom/res/`](custom/res/) | SmartGCS 图标、AI MCP 设置页与助手浮层 |
| [`custom/skills/smartgcs/`](custom/skills/smartgcs/) | Agent Skill 与本地 CLI |
| [`custom/docs/`](custom/docs/) | MCP 接入文档 |
| [`custom/tools/`](custom/tools/) | Windows 编译脚本与 stdio 代理 |
| [`src/`](src/) | QGroundControl 核心模块及项目内的相关调整 |
| [`test/`](test/) · [`tools/`](tools/) | 测试、开发工具与质量检查 |
| [`docs/`](docs/) · [`translations/`](translations/) | 文档与多语言资源 |

## 参与贡献

欢迎通过 [Issues](https://github.com/chenyan825/SmartGCS/issues) 反馈问题、提出建议，或提交 Pull Request。反馈时请附上系统环境、版本、复现步骤及相关日志；界面问题也可以附截图。

开发前请阅读 [AGENTS.md](AGENTS.md)、[代码风格](CODING_STYLE.md) 和 [贡献指南](.github/CONTRIBUTING.md)。构建、测试和检查命令见 [tools/README.md](tools/README.md)。

提交内容应包含源码、必要品牌资源、文档及共享工程配置。构建产物、运行日志、缓存和个人 IDE / AI 工具状态由 `.gitignore` 排除；发布软件包通过 Releases 分发。

## 致谢

**特别感谢 [QGroundControl](https://github.com/mavlink/qgroundcontrol) 开发团队、维护者和每一位贡献者。**

QGC 提供了 SmartGCS 所依托的地面站架构、飞控通信、任务规划、参数系统和跨平台界面。正是这些长期积累的开源成果，让 SmartGCS 能够在此基础上探索 AI 与无人机地面站的协作方式。

同时感谢 MAVLink、PX4、ArduPilot、Qt、GStreamer 等项目及其社区，为协议、飞控、界面和视频能力提供支持。

- [QGroundControl 源码](https://github.com/mavlink/qgroundcontrol)
- [QGC 用户手册](https://docs.qgroundcontrol.com/master/en/qgc-user-guide/)
- [QGC 开发文档](https://docs.qgroundcontrol.com/master/en/qgc-dev-guide/)
- [MAVLink 协议文档](https://mavlink.io/)

## 许可证

SmartGCS 新增代码使用仓库中的 [Apache 2.0 许可证](LICENSE)。上游 QGroundControl 文件保留原有的 [Apache 2.0](LICENSE-APACHE) / [GPL v3](LICENSE-GPL) 许可说明，第三方组件保留各自的许可证与版权声明。有关 Qt 构建和分发的许可说明，请参阅仓库内的 [QGroundControl 许可证信息](.github/COPYING.md)。

## Star History

[![Star History Chart](https://star-history.dera.page/svg?repos=chenyan825/SmartGCS&type=date&legend=top-left)](https://star-history.dera.page/#chenyan825/SmartGCS&type=date&legend=top-left)
