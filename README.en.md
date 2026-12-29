<p align="center">
  <img src="custom/docs/media/hero-ai-demo.webp" alt="SmartGCS — Next-Gen AI Ground Control Station Demo" width="840">
</p>

<h1 align="center">SmartGCS</h1>

<p align="center">
  <strong>Next-Generation AI Ground Control Station · Natural-Language Tuning, UI Navigation & PX4 Simulation</strong>
</p>

<p align="center">
  <a href="README.md">简体中文</a> · <strong>English</strong>
</p>

<p align="center">
  <a href="https://github.com/chenyan825/SmartGCS/releases/latest"><img src="https://img.shields.io/github/v/release/chenyan825/SmartGCS?style=for-the-badge&color=0BB4D3&label=RELEASE" alt="Latest Release"></a>
  <a href="https://github.com/chenyan825/SmartGCS/releases/download/v1.1.0/SmartGCS-Setup-v1.1.0-win64.exe"><img src="https://img.shields.io/badge/Windows_10%2F11-Download_Installer-0078D4?style=for-the-badge&logo=windows&logoColor=white" alt="Download Windows Installer"></a>
  <a href="custom/docs/media/smartgcs-showcase-1080p.mp4"><img src="https://img.shields.io/badge/1080p_Showcase-With_Music_30s-8B5CF6?style=for-the-badge" alt="1080p Showcase Video"></a>
  <a href="https://github.com/mavlink/qgroundcontrol"><img src="https://img.shields.io/badge/Based_on-QGroundControl-1E293B?style=for-the-badge" alt="Based on QGroundControl"></a>
  <img src="https://img.shields.io/badge/Qt_6-C%2B%2B20-41CD52?style=for-the-badge&logo=qt&logoColor=white" alt="Qt 6 / C++20">
</p>

<p align="center">
  <a href="#live-feature-demos"><strong>Live Demos</strong></a> ·
  <a href="#screenshots">Screenshots</a> ·
  <a href="#key-capabilities">Capabilities</a> ·
  <a href="#design-philosophy">Philosophy</a> ·
  <a href="#quick-start">Download</a> ·
  <a href="#architecture">Architecture</a> ·
  <a href="custom/docs/MCP接入说明.md">MCP Guide (中文)</a> ·
  <a href="#build--packaging">Build from Source</a>
</p>

---

## Overview

**SmartGCS** builds on [QGroundControl (QGC)](https://github.com/mavlink/qgroundcontrol), integrating a **built-in AI assistant (streaming chat + voice STT + guided UI navigation spotlight)** and a **standard MCP gateway** alongside **1,836 offline-localized PX4 parameters with customer-API AI explanations**, **real-time `10x` PX4 simulation**, one-click map switching, lossless `.kml` route conversion, and systematic memory/performance engineering.

---

## Live Feature Demos

<table>
  <tr>
    <td width="33.3%" align="center" valign="top">
      <img src="custom/docs/media/demo-ai-navigate.webp" alt="AI natural-language navigation and spotlight"><br>
      <sub><b>① AI Guided Navigation</b><br>Ask where geofence action lives; <code>navigate_gcs_ui (99ms)</code> jumps straight to and spotlights <code>GF_ACTION</code></sub>
    </td>
    <td width="33.3%" align="center" valign="top">
      <img src="custom/docs/media/demo-param-ai-explain.webp" alt="Offline localized parameters and AI explainer"><br>
      <sub><b>② Offline Localization + AI Explain</b><br>Instant <code>ZH | EN | Bilingual</code> toggle across 1,836 params plus fast single-shot AI breakdown using your own API</sub>
    </td>
    <td width="33.3%" align="center" valign="top">
      <img src="custom/docs/media/demo-sim-flight.webp" alt="Map layer switcher and 10x PX4 simulation"><br>
      <sub><b>③ Map Switch & 10x PX4 Sim</b><br>Instant <code>Road / Satellite / Hybrid</code> switching plus real simulated climb (40 m), turn leg, and RTL</sub>
    </td>
  </tr>
</table>

<p align="center">
  <a href="custom/docs/media/smartgcs-showcase-1080p.mp4">
    <img src="custom/docs/media/showcase-poster.jpg" alt="SmartGCS 1080p Showcase Video with Logo and Soundtrack" width="760">
  </a><br>
  <sub>🎬 Click poster to view/download <b><a href="custom/docs/media/smartgcs-showcase-1080p.mp4">smartgcs-showcase-1080p.mp4</a></b> (1920×1080 · 30fps · Brand logo intro & royalty-free synthesized soundtrack · reproducible via <a href="custom/tools/record_demo_video.py"><code>record_demo_video.py</code></a>)</sub>
</p>

---

## Screenshots

<table>
  <tr>
    <td width="50%" align="center">
      <img src="custom/docs/images/flyview-ai.png" alt="Fly View & AI Assistant"><br>
      <sub><b>Fly View & Built-in AI Sidebar</b> · <code>Ctrl+L</code> · Floating Quick Bar · 4-Tier Safety Policy</sub>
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
      <sub><b>Deep Localization</b> · Guided Setup Order · Contextual TianDiTu Settings</sub>
    </td>
  </tr>
</table>

---

## Key Capabilities

| Module | Highlights |
| :--- | :--- |
| **AI Sidebar & Quick Bar** | Lazy-loaded sidebar via `Ctrl+L` or right-edge handle; movable floating `AiQuickBar` for zero-drawer commands; streaming SSE, Markdown/tables, 4-tier safety picker (`Read-Only / Confirm / Auto / Unrestricted`), OpenAI-compatible (DeepSeek, Qwen, OpenAI, Ollama). |
| **Guided UI Navigation** | `navigate_gcs_ui` + `AiUiChoreographer` / `AiUiSpotlightOverlay` automatically navigate to the exact setup page or parameter table and highlight target controls with a subtle spotlight. |
| **Offline ZH Overlay & AI Explain** | Bundled `PX4ParameterFactMetaData.zh_CN.json` (74 groups, 1,836 params, 3,335 enums, 191 bitmasks) with `enHash` drift protection; instant `ZH / EN / Bilingual` switch and bilingual search; cached single-shot **`AI Explain`** powered by your own API (with optional fast dedicated model). |
| **PX4 Simulation Mode** | `SimulationManager` + floating `SimControlPill` with `1x / 2x / 5x / 10x` time scaling, takeoff, hold, goto, RTL, land, and reset without real hardware. |
| **Voice Input (STT)** | In-memory 16 kHz PCM → WAV recording with live waveform level; OpenAI `/audio/transcriptions` compatible (SiliconFlow SenseVoice, Whisper, Groq). |
| **Encrypted Secrets** | API, STT, and dedicated explain keys are encrypted at rest via Windows **DPAPI (`crypt32`)**, never exposed in plaintext in the UI. |
| **Embedded MCP Gateway** | Streamable HTTP (`/mcp`), Legacy SSE (`/sse`), and stdio proxy with the bundled `smartgcs` Skill for Antigravity, Cursor, and Claude Desktop. |
| **`.kml` & Map Workflow** | Lossless `.kml` / `.txt` mission import/export (`qgc_plan` round-trip); one-click **`Road | Satellite | Hybrid`** switcher; TianDiTu key fields appear only when selected. |
| **Modern UX & Performance** | Cohesive rounded-card UI and unified reduced-motion-aware animations; guided setup order with enlarged `3×2` sensor calibration cards; `O(1)` cached localization lookup, 2,000-point bounded flight trail, streaming buffer squeezing, idle GC, and visibility-gated animations (~75 MB lower sim working set, zero leak over 6-cycle soak). |

---

## Design Philosophy

Open-source autopilots like PX4 and ArduPilot are extraordinarily capable, yet parameter tuning remains daunting for newcomers and application developers alike. SmartGCS upgrades that workflow into **natural-language collaboration with a human-in-the-loop safety net**:

1. **Read live context** — telemetry, alerts, and parameters straight from the connected vehicle.
2. **Navigate directly** — jump straight to the exact settings page and spotlight the target parameter.
3. **Explain clearly** — grounded in real autopilot metadata (units, ranges, enums, reboot notes).
4. **Approve safely** — defaults to `confirm_write` and reads back values to verify results.

---

## Architecture

```mermaid
flowchart LR
    FC["PX4 / ArduPilot"] <-->|MAVLink| CORE["SmartGCS Core\n(QGC + Simulation + KML)"]
    CORE <--> UI["Modern QML UI\n(Fly · Plan · Analyze · Setup · Settings)"]
    CORE <--> AI["Built-in AI Sidebar\n(SSE · Spotlight Nav · AI Explain · STT)"]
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
<summary><b>Expand: Build, Packaging & Demo Video Regeneration (Windows 10/11)</b></summary>

<br>

Prerequisites: Git, MSVC 2022 Build Tools, Qt **6.10.3** (`msvc2022_64`), CMake 3.28+, Ninja, Python, uv, NSIS 3.x for installers, and FFmpeg + Pillow + NumPy for regenerating demo media.

```powershell
git clone https://github.com/chenyan825/SmartGCS.git
cd SmartGCS
uv sync --frozen --project tools --group scripts
.\custom\tools\build_windows_c.cmd
.\custom\tools\build_windows_installer.cmd 1.1.0
python .\custom\tools\record_demo_video.py --compose-only --frames-dir <frames_dir> --out-dir .\custom\docs\media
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
