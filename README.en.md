<p align="center">
  <img src="custom/res/icons/SmartGCS.png" alt="SmartGCS Logo" width="160">
</p>

<h1 align="center">SmartGCS</h1>

<p align="center">
  <a href="README.md">简体中文</a> | <strong>English</strong>
</p>

<p align="center">
  <strong>Smarter Ground Control Station · AI-Assisted Parameter Setup for PX4 / ArduPilot</strong><br>
  Let AI help you understand flight controller parameters and troubleshoot your drone.
</p>

<p align="center">
  <a href="https://github.com/mavlink/qgroundcontrol"><img src="https://img.shields.io/badge/Based_on-QGroundControl-168BFF?style=flat-square" alt="Based on QGroundControl"></a>
  <img src="https://img.shields.io/badge/C%2B%2B-20-00599C?style=flat-square" alt="C++20">
  <img src="https://img.shields.io/badge/Qt-6-41CD52?style=flat-square" alt="Qt 6">
  <img src="https://img.shields.io/badge/AI-MCP-8B5CF6?style=flat-square" alt="AI MCP">
  <img src="https://img.shields.io/badge/Build-Windows-0078D4?style=flat-square" alt="Windows build">
</p>

<p align="center">
  <a href="#features">Features</a> ·
  <a href="#quick-start">Quick Start</a> ·
  <a href="custom/docs/MCP接入说明.md">MCP Guide (中文)</a> ·
  <a href="https://github.com/chenyan825/SmartGCS/releases">Downloads &amp; Releases</a> ·
  <a href="#acknowledgments">Thanks to QGC</a>
</p>

---

## About SmartGCS

**SmartGCS** aims to make querying, understanding, and adjusting drone flight controller parameters easier for **PX4 and ArduPilot (APM)** users through AI assistance.

Built on [QGroundControl (QGC)](https://github.com/mavlink/qgroundcontrol), SmartGCS embeds an **MCP (Model Context Protocol) server** that gives external AI clients access to actual parameters, parameter descriptions, telemetry, and alerts from the ground station. Describe a problem in natural language, and your AI client can use the connected flight controller's data to find relevant parameters, explain their purpose, suggest changes, and request supported writes after approval.

**The goal is to shorten the path from noticing a problem to finding the right parameters, understanding them, and verifying a change.** QGC's flight monitoring and mission planning capabilities provide live context for that process.

AI interaction is provided by the external AI client you connect. SmartGCS supplies ground station data and tools; available parameters and capabilities depend on the connected flight controller, firmware, and parameter metadata.

> Thank you to the QGroundControl team and every contributor. SmartGCS builds its core ground station capabilities on QGC's open-source work. Custom branding and AI extensions are primarily located in [`custom/`](custom/).

## Screenshots

| Fly View & Built-in AI Assistant (with Voice Input) | Plan View (KML Import / Draggable Panel / Map Switcher) |
| :---: | :---: |
| ![SmartGCS Fly View & AI Assistant](custom/docs/images/flyview-ai.png) | ![SmartGCS Plan View](custom/docs/images/planview.png) |

| Analyze Tools (Cohesive Rounded UI) | Application Settings (Chinese Localization) |
| :---: | :---: |
| ![SmartGCS Analyze Tools](custom/docs/images/analyze.png) | ![SmartGCS Settings](custom/docs/images/settings.png) |

## Features

### Flight controller parameter troubleshooting first

| Capability | Description |
| --- | --- |
| 🔎 Find relevant parameters | Search by name, group, or description, and filter parameters that differ from their defaults |
| 📖 Understand parameter settings | Give AI access to available descriptions, units, ranges, enums, defaults, and reboot requirements to help explain each setting |
| 🩺 Troubleshoot with live context | Read current telemetry, flight controller alerts, and parameters so AI can suggest diagnostic steps based on the connected vehicle |
| ⚙️ Approve changes and read back | Request writes through QGC's Fact System, approve them according to the operating policy, then query or refresh parameters to check the result |
| 💬 Operator interaction | AI messages, suggestions, and approval cards in the Fly View; `confirm_write` is the default policy |
| 🔌 Connect your AI client | An embedded MCP server with Streamable HTTP, legacy SSE, and a stdio proxy |
| 🛠️ Skill delivered through MCP | A bundled workflow provided at connection time, also available as a resource or through `get_skill`; local Python CLI access is optional |

Flight and gimbal control tools are also available, depending on the flight controller and connected equipment.

### Example requests

After connecting a flight controller and an AI client, try describing what you need:

> "Find the battery warning parameters. Explain their current values, units, and purpose, and give me recommendations first."
>
> "Why can't this vehicle arm? Use its alerts and relevant parameters to suggest troubleshooting steps."
>
> "Which parameters differ from their defaults? Summarize them and explain what they might affect."
>
> "Check this parameter's range and whether it requires a reboot. Wait for my approval before changing it, then read it back to verify the result."

A troubleshooting session can follow this workflow:

1. **Read the vehicle state**: inspect the flight controller, telemetry, alerts, and parameter readiness.
2. **Find the parameters**: let AI search relevant settings and explain them using available metadata.
3. **Review the proposal**: inspect the reasoning, current value, proposed value, and impact, then approve the desired action in the ground station.
4. **Verify the result**: read back the parameter and use telemetry and alerts to assess the actual effect.

### Ground station capabilities from QGroundControl

- **Flight monitoring**: maps, instruments, live telemetry, and connections to multiple vehicles.
- **Mission planning**: waypoint editing, surveys, and structure scans.
- **Vehicle setup**: sensor calibration, radio, flight modes, and power configuration.
- **Video and diagnostics**: GStreamer video streaming and recording, MAVLink Inspector, console, and log tools.

## Quick Start

### 1. Start the ground station

Check [Releases](https://github.com/chenyan825/SmartGCS/releases) for the Windows 11 installer (`SmartGCS-Setup-v1.1.0-win64.exe`). To build from source, see [Windows Build](#windows-build).

Run `SmartGCS.exe`, connect a flight controller or simulator, and open **Settings → AI MCP** to check the service status, listening address, and operating policy.

### 2. Connect an AI client

The default Streamable HTTP endpoint is:

```text
http://127.0.0.1:19100/mcp
```

For clients that use `mcpServers` configuration and support HTTP, use this example:

```json
{
  "mcpServers": {
    "smartgcs": {
      "url": "http://127.0.0.1:19100/mcp"
    }
  }
}
```

Use the address shown in the settings page. If token authentication is enabled, use **Copy Configuration JSON** on that page to obtain the configuration with authentication headers. For legacy SSE, the stdio proxy, and detailed settings, see the [MCP connection guide (Chinese)](custom/docs/MCP接入说明.md).

### 3. Read the built-in Skill or use the optional CLI

The [`smartgcs` Agent Skill](custom/skills/smartgcs/SKILL.md) is embedded in the application. During MCP initialization, the server returns the complete workflow in `instructions`. Clients that pass these instructions to the model can provide parameter troubleshooting, approval, and readback guidance **without a source checkout or separate skill installation**.

Clients can also call the read-only `get_skill` tool or read `smartgcs://skills/smartgcs` to retrieve the same guide. Automatic inclusion in the model's context depends on the AI client. If it does not load the guide automatically, ask: **"Call SmartGCS get_skill first, then follow its workflow to help troubleshoot my parameters."**

If the source checkout is available on the same machine as the ground station, the local Python CLI is another option. Run these commands from the source root:

```powershell
# Discover the service and check connectivity
python custom/skills/smartgcs/scripts/smartgcs.py health

# Inspect the active vehicle
python custom/skills/smartgcs/scripts/smartgcs.py status

# Read selected telemetry groups and alerts
python custom/skills/smartgcs/scripts/smartgcs.py telemetry --groups vehicle,gps,battery
python custom/skills/smartgcs/scripts/smartgcs.py alerts --limit 30

# Search battery-related parameters on the connected flight controller
python custom/skills/smartgcs/scripts/smartgcs.py params --query BAT --limit 30

# List parameters that differ from their defaults
python custom/skills/smartgcs/scripts/smartgcs.py params --changed --limit 50
```

Under the default `confirm_write` policy, parameter writes and flight control requests require operator approval inside the ground station. See the [Skill guide (Chinese)](custom/skills/smartgcs/SKILL.md) for the complete command reference and workflow.

## Windows Build

SmartGCS has been built on Windows using **MSVC 2022 + Qt 6.10.3** with the custom build script. Upstream QGroundControl supports other desktop and mobile platforms; SmartGCS extensions still need to be built and validated separately on those platforms.

### Prerequisites

- Git and MSVC 2022 Build Tools with the C++ toolchain.
- Qt 6.10.3 with the `msvc2022_64` kit and the modules required by the upstream build guide.
- CMake 3.28 or later, Ninja, Python, and uv for installing the locked Python dependencies.
- For the complete environment setup, see the [QGC build guide](docs/en/qgc-dev-guide/getting_started/index.md) and [development tools guide](tools/README.md).

### Clone and build

```powershell
git clone https://github.com/chenyan825/SmartGCS.git
cd SmartGCS

# Install the locked code-generation dependencies
uv sync --frozen --project tools --group scripts

.\custom\tools\build_windows_c.cmd
```

The script defaults to `C:\Qt\6.10.3\msvc2022_64`, discovers MSVC, and finds CMake and Ninja on `PATH`. For Python, it prefers the project environment in `tools/.venv`, then tries the existing build cache and `PATH`. Override tool locations with `QT_ROOT`, `VCVARS`, `CMAKE_EXE`, `NINJA_EXE`, or `SMARTGCS_PYTHON`. See the [build script](custom/tools/build_windows_c.cmd) for details.

The deployed runtime is placed in:

```text
build/staging/
├── bin/SmartGCS.exe
├── lib/
└── libexec/
```

Keep the complete deployment directory when running or distributing the application so it can locate the Qt, QML, and GStreamer runtime files.

The build script also creates a **`build/SmartGCS.lnk` launcher** and checks every Windows icon frame in both the build and deployed executables against the SmartGCS icon. A legacy `build/Release/QGroundControl.exe` is archived under `build/previous-release/` to keep the launch targets clear.

## Project Structure

| Path | Contents |
| --- | --- |
| [`custom/src/`](custom/src/) | SmartGCS plugin, Fly View extensions, and MCP Bridge implementation |
| [`custom/res/`](custom/res/) | Branding, AI MCP settings page, and assistant overlay |
| [`custom/skills/smartgcs/`](custom/skills/smartgcs/) | Agent Skill and local CLI |
| [`custom/docs/`](custom/docs/) | MCP connection documentation |
| [`custom/tools/`](custom/tools/) | Windows build script and stdio proxy |
| [`src/`](src/) | QGroundControl core modules and related project changes |
| [`test/`](test/) · [`tools/`](tools/) | Tests, development tools, and quality checks |
| [`docs/`](docs/) · [`translations/`](translations/) | Documentation and translations |

## Contributing

Report problems and suggest improvements through [Issues](https://github.com/chenyan825/SmartGCS/issues), or submit a Pull Request. Include your operating system, application version, steps to reproduce, and relevant logs. Screenshots help with UI issues.

Before contributing, read [AGENTS.md](AGENTS.md), the [coding style guide](CODING_STYLE.md), and the [contributing guide](.github/CONTRIBUTING.md). Build, test, and lint commands are documented in [tools/README.md](tools/README.md).

Commit source code, required branding assets, documentation, and shared project configuration. Build outputs, runtime logs, caches, and personal IDE or AI tool state are excluded by `.gitignore`; distribute release packages through Releases.

## Acknowledgments

**Special thanks to the [QGroundControl](https://github.com/mavlink/qgroundcontrol) team, maintainers, and every contributor.**

QGC provides the ground station architecture, flight controller communication, mission planning, parameter system, and cross-platform interface on which SmartGCS depends. This sustained open-source work makes it possible for SmartGCS to explore collaboration between AI and drone operators.

We also thank MAVLink, PX4, ArduPilot, Qt, GStreamer, and their communities for the protocol, flight control, interface, and video capabilities that support this project.

- [QGroundControl source](https://github.com/mavlink/qgroundcontrol)
- [QGC user manual](https://docs.qgroundcontrol.com/master/en/qgc-user-guide/)
- [QGC developer guide](https://docs.qgroundcontrol.com/master/en/qgc-dev-guide/)
- [MAVLink documentation](https://mavlink.io/)

## License

SmartGCS additions use the repository's [Apache 2.0 license](LICENSE). Upstream QGroundControl files retain their existing [Apache 2.0](LICENSE-APACHE) / [GPL v3](LICENSE-GPL) license notices. Third-party components retain their own licenses and copyright notices. For Qt build and distribution licensing information, see the repository's [QGroundControl license information](.github/COPYING.md).

## Star History

[![Star History Chart](https://star-history.dera.page/svg?repos=chenyan825/SmartGCS&type=date&legend=top-left)](https://star-history.dera.page/#chenyan825/SmartGCS&type=date&legend=top-left)
