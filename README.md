<p align="center">
  <img src="custom/res/icons/SmartGCS.png" alt="SmartGCS Logo" width="160">
</p>

<h1 align="center">SmartGCS</h1>

<p align="center">
  <strong>Smarter Ground Control Station · AI 智能无人机地面站</strong><br>
  连接飞控、飞手与 AI，让地面站成为智能助手的实时工作台。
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
  <a href="https://github.com/gz82570636/SmartGCS/releases">下载与发布</a> ·
  <a href="#致谢">致谢 QGC</a>
</p>

---

## 关于 SmartGCS

**SmartGCS** 是基于 [QGroundControl（QGC）](https://github.com/mavlink/qgroundcontrol) 开发的 AI 智能无人机地面站，面向 PX4、ArduPilot 等 MAVLink 飞控平台。

在 QGC 飞行监控、航线规划和设备配置能力的基础上，SmartGCS 内置 **MCP（Model Context Protocol）服务**，让外部 AI 客户端能够读取实时遥测、分析飞控告警、查询参数，并按照地面站的操作策略发起控制请求。AI 的建议和待确认操作可以直接呈现在飞行界面的助手浮层中。

*SmartGCS is an AI-enabled ground control station built on QGroundControl. Its embedded MCP server connects AI clients to live vehicle data, parameters, mission state, and supported control actions.*

> 感谢 QGroundControl 开发团队和所有贡献者。SmartGCS 的地面站核心能力建立在 QGC 的开源成果之上，自定义品牌与 AI 扩展主要位于 [`custom/`](custom/) 目录。

## 功能亮点

### AI 与地面站协同

| 能力 | 说明 |
| --- | --- |
| 🔌 内置 MCP 服务 | 支持 Streamable HTTP、Legacy SSE 和 stdio 代理，供兼容的 AI 客户端接入 |
| 📡 实时状态读取 | 获取活动无人机状态、遥测分组、电池、GPS、飞控告警与任务航点 |
| ⚙️ 飞控参数助手 | 搜索参数、查看元数据、刷新参数，并通过 QGC Fact System 请求修改 |
| 🧭 飞行与云台控制 | 提供模式切换、解锁/上锁、起飞、降落、返航及云台等控制工具；具体可用操作取决于飞控与设备支持 |
| 💬 飞手交互 | 在飞行页展示 AI 提示、操作建议和待确认卡片；默认使用 `confirm_write` 确认策略 |
| 🛠️ 配套 Agent Skill | 提供本地 Python CLI，自动发现连接配置，方便 Agent 查询和调用地面站能力 |

### 来自 QGroundControl 的地面站基础

- **飞行监控**：地图、仪表和实时遥测，多机连接与监控。
- **任务规划**：航点编辑、测绘与结构扫描等任务。
- **设备配置**：传感器校准、遥控器、飞行模式与电源配置。
- **视频与调试**：基于 GStreamer 的视频流、录像，以及 MAVLink Inspector、控制台和日志工具。

## 快速开始

### 1. 启动地面站

已发布的软件包请查看 [Releases](https://github.com/gz82570636/SmartGCS/releases)。如需从源码构建，参见下方的 [Windows 构建](#windows-构建)。

运行 `SmartGCS.exe`，连接飞控或仿真环境，然后进入 **设置 → AI MCP**，查看服务状态、监听地址和操作策略。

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

### 3. 使用配套 Skill / CLI

仓库附带 [`smartgcs` Agent Skill](custom/skills/smartgcs/SKILL.md)。在地面站运行时，从源码根目录执行：

```powershell
# 自动发现服务并检查连通性
python custom/skills/smartgcs/scripts/smartgcs.py health

# 查看当前无人机状态
python custom/skills/smartgcs/scripts/smartgcs.py status

# 按需读取遥测与告警
python custom/skills/smartgcs/scripts/smartgcs.py telemetry --groups vehicle,gps,battery
python custom/skills/smartgcs/scripts/smartgcs.py alerts --limit 30
```

默认 `confirm_write` 策略下，参数写入和飞行控制请求需要飞手在地面站内确认。完整命令和工作流见 [Skill 说明](custom/skills/smartgcs/SKILL.md)。

## Windows 构建

SmartGCS 已有 Windows 构建产物，当前自定义脚本使用 **MSVC 2022 + Qt 6.10.3**。QGroundControl 上游支持其他桌面和移动平台；SmartGCS 自定义功能在这些平台上的构建与验证仍需分别完成。

### 准备环境

- Git、MSVC 2022 Build Tools（C++ 工具链）。
- Qt 6.10.3，使用 `msvc2022_64` 套件，并安装上游构建指南要求的模块。
- CMake 3.28 或更高版本、Ninja、Python，以及项目工具所需的 Python 依赖。
- 完整依赖与配置方式参见 [QGC 构建指南](docs/en/qgc-dev-guide/getting_started/index.md) 和 [项目工具说明](tools/README.md)。

### 获取源码并编译

```powershell
git clone https://github.com/gz82570636/SmartGCS.git
cd SmartGCS

.\custom\tools\build_windows_c.cmd
```

脚本默认使用 `C:\Qt\6.10.3\msvc2022_64`，自动查找 MSVC，并从 `PATH` 查找 CMake、Ninja 和 Python。需要调整工具路径时，可设置 `QT_ROOT`、`VCVARS`、`CMAKE_EXE`、`NINJA_EXE` 或 `SMARTGCS_PYTHON`，详见 [构建脚本](custom/tools/build_windows_c.cmd)。

构建完成后，部署目录为：

```text
build/staging/
├── bin/SmartGCS.exe
├── lib/
└── libexec/
```

运行和分发时请保留完整部署目录，确保 Qt、QML 与 GStreamer 运行时可被找到。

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

欢迎通过 [Issues](https://github.com/gz82570636/SmartGCS/issues) 反馈问题、提出建议，或提交 Pull Request。反馈时请附上系统环境、版本、复现步骤及相关日志；界面问题也可以附截图。

开发前请阅读 [AGENTS.md](AGENTS.md)、[代码风格](CODING_STYLE.md) 和 [贡献指南](.github/CONTRIBUTING.md)。构建、测试和检查命令见 [tools/README.md](tools/README.md)。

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

[![Star History Chart](https://star-history.dera.page/svg?repos=gz82570636/SmartGCS&type=date&legend=top-left)](https://star-history.dera.page/#gz82570636/SmartGCS&type=date&legend=top-left)
