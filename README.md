<p align="center">
  <img src="custom/res/icons/SmartGCS.png" alt="SmartGCS Logo" width="192">
</p>

# SmartGCS

**SmartGCS (Smarter Ground Control Station)** is an AI-enabled ground control station based on
[QGroundControl](https://github.com/mavlink/qgroundcontrol). It integrates a local Model Context Protocol (MCP)
server so AI agents can inspect MAVLink telemetry, parameters and mission state, communicate with the operator,
and request supported control actions according to the configured safety policy.

SmartGCS 是基于 QGroundControl 的 AI 智能无人机地面站，面向 PX4、ArduPilot 等 MAVLink 飞控平台。
通过内置 MCP 服务，AI 客户端可以获取实时数据、协助任务规划并请求受安全策略约束的控制操作。

## Features

- **Mission planning** — plan, edit, and fly autonomous waypoint, survey, and structure-scan missions.
- **Live Fly View** — real-time flight display with map, instruments, and full vehicle telemetry.
- **Vehicle setup** — guided wizards for sensor calibration, radio, flight modes, and power.
- **Parameter tuning** — inspect and edit every vehicle parameter through the Fact System.
- **Video streaming** — GStreamer-based UDP RTP / RTSP video with recording in the Flight Display.
- **Multi-vehicle** — connect to and monitor multiple vehicles simultaneously.
- **MAVLink tooling** — built-in MAVLink Inspector, console, and log download/analysis.
- **AI MCP integration** — local Streamable HTTP, legacy SSE and stdio proxy access, with an operator approval workflow.
- **Cross-platform foundation** — the QGroundControl source supports desktop and mobile targets; SmartGCS has been built on Windows.

## Build and usage

The Windows build script is [custom/tools/build_windows_c.cmd](custom/tools/build_windows_c.cmd). It builds
the Release executable and deploys Qt and GStreamer under `build/staging/bin/SmartGCS.exe`.
Install MSVC 2022 Build Tools, Qt, CMake, Ninja and Python with the dependencies listed in the
[upstream build guide](https://docs.qgroundcontrol.com/master/en/qgc-dev-guide/getting_started/).
The script detects the tools on `PATH`. Set `QT_ROOT`, `VCVARS`, `CMAKE_EXE`, `NINJA_EXE` or
`SMARTGCS_PYTHON` to override their locations. The Windows configuration was tested with Qt 6.10.3.
For MCP client configuration, see [MCP 接入说明](custom/docs/MCP接入说明.md).

Published builds will be available on the [SmartGCS releases page](https://github.com/gz82570636/SmartGCS/releases).

## Upstream QGroundControl resources

- [Official Website](https://qgroundcontrol.com)
- [User Manual](https://docs.qgroundcontrol.com/master/en/qgc-user-guide/)
- [Developer Guide](https://docs.qgroundcontrol.com/master/en/qgc-dev-guide/) / [Build Instructions](https://docs.qgroundcontrol.com/master/en/qgc-dev-guide/getting_started/)
- [Discussion & Support](https://docs.qgroundcontrol.com/master/en/qgc-user-guide/support/support.html)
- [Dronecode Discord](https://discord.com/channels/1022170275984457759/1022185820683255908)
- [Security Policy](.github/SECURITY.md)
- [Code of Conduct](.github/CODE_OF_CONDUCT.md)
- [License](https://github.com/mavlink/qgroundcontrol/blob/master/.github/COPYING.md)

## Contributing

SmartGCS welcomes contributions. See [AGENTS.md](AGENTS.md) for build/test/lint
commands and coding conventions, and [.github/CONTRIBUTING.md](.github/CONTRIBUTING.md) for
architecture patterns and the contribution workflow.

QGroundControl's interface is translated by the upstream community — help translate it into your language on
[Crowdin](https://crowdin.com/project/qgroundcontrol).

## License

SmartGCS additions use the repository's [Apache 2.0 license](LICENSE). Upstream QGroundControl
files retain their existing [Apache 2.0/GPL v3 license terms](.github/COPYING.md), and third-party
components retain their own notices. See the upstream license information for builds using open-source Qt.

## Star History

[![Star History Chart](https://star-history.dera.page/svg?repos=gz82570636/SmartGCS&type=date&legend=top-left)](https://star-history.dera.page/#gz82570636/SmartGCS&type=date&legend=top-left)
