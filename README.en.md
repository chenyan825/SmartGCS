<p align="center">
  <img src="custom/docs/images/hero-poster.jpg" alt="SmartGCS — Next-Gen AI Ground Control Station" width="760">
</p>

<h1 align="center">SmartGCS</h1>

<p align="center">
  <strong>Next-Generation AI Ground Control Station · Natural-Language Parameter Tuning for PX4 / ArduPilot</strong>
</p>

<p align="center">
  <a href="README.md">简体中文</a> · <strong>English</strong>
</p>

<p align="center">
  <a href="https://github.com/chenyan825/SmartGCS/releases/latest"><img src="https://img.shields.io/github/v/release/chenyan825/SmartGCS?style=for-the-badge&color=0BB4D3&label=RELEASE" alt="Latest Release"></a>
  <a href="https://github.com/chenyan825/SmartGCS/releases/download/v1.1.0/SmartGCS-Setup-v1.1.0-win64.exe"><img src="https://img.shields.io/badge/Windows_10%2F11-Download_Installer-0078D4?style=for-the-badge&logo=windows&logoColor=white" alt="Download Windows Installer"></a>
  <a href="https://github.com/mavlink/qgroundcontrol"><img src="https://img.shields.io/badge/Based_on-QGroundControl-1E293B?style=for-the-badge" alt="Based on QGroundControl"></a>
  <img src="https://img.shields.io/badge/Qt_6-C%2B%2B20-41CD52?style=for-the-badge&logo=qt&logoColor=white" alt="Qt 6 / C++20">
  <img src="https://img.shields.io/badge/AI-Built--in_%2B_MCP-8B5CF6?style=for-the-badge" alt="AI + MCP">
</p>

<p align="center">
  <a href="#quick-start"><strong>Download</strong></a> ·
  <a href="#screenshots">Screenshots</a> ·
  <a href="#key-capabilities">Capabilities</a> ·
  <a href="#design-philosophy">Philosophy</a> ·
  <a href="#architecture">Architecture</a> ·
  <a href="custom/docs/MCP接入说明.md">MCP Guide (中文)</a> ·
  <a href="#build--packaging">Build from Source</a>
</p>

---

## Overview

**SmartGCS** builds on [QGroundControl (QGC)](https://github.com/mavlink/qgroundcontrol), integrating a **built-in AI chat sidebar (with voice input)** and a **standard MCP gateway** directly into the ground station alongside a refined rounded-card UI, deep Chinese localization, one-click map layer switching, and lossless `.kml` route conversion.

---

## Screenshots

<table>
  <tr>
    <td width="50%" align="center">
      <img src="custom/docs/images/flyview-ai.png" alt="Fly View & AI Assistant"><br>
      <sub><b>Fly View & Built-in AI Sidebar</b> · <code>Ctrl+L</code> · Voice Input (STT) · 4-Tier Safety Policy</sub>
    </td>
    <td width="50%" align="center">
      <img src="custom/docs/images/planview.png" alt="Plan View"><br>
      <sub><b>Plan View</b> · One-Click Road/Satellite/Hybrid Switch · Draggable & Pinnable Route Editor</sub>
    </td>
  </tr>
  <tr>
    <td width="50%" align="center">
      <img src="custom/docs/images/analyze.png" alt="Analyze Tools"><br>
      <sub><b>Analyze Tools</b> · Cohesive Floating Rounded Frame · Log Viewer · Video Recordings</sub>
    </td>
    <td width="50%" align="center">
      <img src="custom/docs/images/settings.png" alt="Application Settings"><br>
      <sub><b>Deep Localization</b> · <code>qgc_json_zh_CN.qm</code> 100% Completed</sub>
    </td>
  </tr>
</table>

---

## Key Capabilities

| Module | Highlights |
| :--- | :--- |
| **Built-in AI Sidebar** | Toggle with `Ctrl+L` or the right-edge `AI ‹` handle; streaming SSE responses, Markdown/table rendering, 4-tier safety picker (`Read-Only / Confirm / Auto / Unrestricted`), compatible with DeepSeek, Qwen, OpenAI, and Ollama. |
| **Voice Input (STT)** | In-memory 16 kHz PCM → WAV recording with live level indicator; OpenAI `/audio/transcriptions` compatible (SiliconFlow SenseVoice, Whisper, Groq, local Whisper). |
| **Encrypted Secrets** | API and STT keys are encrypted at rest via Windows **DPAPI (`crypt32`)**, never exposed in plaintext in the UI. |
| **Embedded MCP Gateway** | Streamable HTTP (`/mcp`), Legacy SSE (`/sse`), and stdio proxy with the bundled `smartgcs` Skill for Antigravity, Cursor, and Claude Desktop. |
| **`.kml` Route Converter** | Open or `≡ → Import KML Route...` supports `<Point>` / `<LineString>`, `command/cmd/mav_cmd`, `hover_time`, `param2/speed`, `param4`, `altitudeMode`, and lossless atomic `qgc_plan` round-trip export. |
| **Modern UX & Map Switcher** | Floating rounded controls, one-click **`Road | Satellite | Hybrid`** map layer switcher, draggable/resizable/pinnable **Route Editor**, and inline collapsible **Transform Mission** card. |

---

## Design Philosophy

Open-source autopilots like PX4 and ArduPilot are extraordinarily capable, yet parameter tuning remains daunting for newcomers and application developers alike. Searching through thousands of abbreviated parameter names (`BAT_LOW_THR`, `MPC_Z_VEL_MAX_UP`, `COM_ARM_*`, `EKF2_*`) just to diagnose a pre-arm alert or adjust battery failsafes slows down real-world flight development.

SmartGCS upgrades that workflow into **natural-language collaboration with a human-in-the-loop safety net**:

1. **Read live context** — telemetry, alerts, and parameters straight from the connected vehicle.
2. **Explain clearly** — grounded in real autopilot metadata (units, ranges, enums, reboot requirements).
3. **Approve safely** — defaults to `confirm_write` so every write requires operator consent.
4. **Verify results** — reads parameters back to confirm changes took effect.

---

## Architecture

```mermaid
flowchart LR
    FC["PX4 / ArduPilot"] <-->|MAVLink| CORE["SmartGCS Core\n(QGC + KmlMissionConverter)"]
    CORE <--> UI["Modern QML UI\n(Fly · Plan · Analyze · Settings)"]
    CORE <--> AI["Built-in AI Sidebar\n(SSE · STT · DPAPI)"]
    CORE <--> MCP["MCP Gateway\n(HTTP / SSE / stdio)"]
    MCP <--> AGENTS["External AI Clients\n(Antigravity · Cursor · Claude)"]
```

---

## Quick Start

| Artifact | Download | Notes |
| :--- | :--- | :--- |
| **`v1.1.0`** | [**SmartGCS-Setup-v1.1.0-win64.exe**](https://github.com/chenyan825/SmartGCS/releases/download/v1.1.0/SmartGCS-Setup-v1.1.0-win64.exe) | 101.48 MB · Windows 10/11 x64 · Bundled VC++ Redistributable, bilingual wizard, clean uninstaller |
| Checksum | [SmartGCS-Setup-v1.1.0-win64.exe.sha256](https://github.com/chenyan825/SmartGCS/releases/download/v1.1.0/SmartGCS-Setup-v1.1.0-win64.exe.sha256) | SHA-256: `017900a6afa1e8f81f0e3ce991de4d56f3943e4ad4be5bfeca33fd3a0cd1987a` |

<details>
<summary><b>Expand: Build & Packaging (Windows 10/11)</b></summary>

<br>

Prerequisites: Git, MSVC 2022 Build Tools, Qt **6.10.3** (`msvc2022_64`), CMake 3.28+, Ninja, Python, uv, and NSIS 3.x for packaging.

```powershell
git clone https://github.com/chenyan825/SmartGCS.git
cd SmartGCS
uv sync --frozen --project tools --group scripts
.\custom\tools\build_windows_c.cmd
.\custom\tools\build_windows_installer.cmd 1.1.0
```

</details>

---

## Acknowledgments & License

Special thanks to the **[QGroundControl](https://github.com/mavlink/qgroundcontrol)** team and the MAVLink, PX4, ArduPilot, Qt, and GStreamer communities.

- SmartGCS additions are licensed under [Apache 2.0](LICENSE); upstream QGroundControl files retain their original [Apache 2.0](LICENSE-APACHE) / [GPL v3](LICENSE-GPL) terms.
- Contributions and bug reports are welcome via [Issues](https://github.com/chenyan825/SmartGCS/issues) and Pull Requests.

---

## Star History

[![Star History Chart](https://star-history.dera.page/svg?repos=chenyan825/SmartGCS&type=date&legend=top-left)](https://star-history.dera.page/#chenyan825/SmartGCS&type=date&legend=top-left)
