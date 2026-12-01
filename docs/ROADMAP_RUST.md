# Cross-Platform Rust Roadmap (Linux & Windows)

This roadmap outlines the plan to build a **cross-platform Rust edition (`universal-control-kvm-rs`)** alongside the native macOS Swift app (`v1.8.0`). The goal is to allow **Linux** and **Windows** machines to act as both **Host controllers** (plugged into the **CH340** UART end) and **Target helpers** (plugged into the **CH9329** USB HID end), while remaining **100% wire-compatible** with the existing CH9329 and `UC-HID` protocols.

---

## 1. Vision & Design Principles

- **Wire-Compatible with macOS Swift App:** Shares exact **CH9329 Mode 0** framing (`0x57 0xAB`) and **`UC-HID`** framing (`0x55 0x43`) so any combination of macOS, Linux, and Windows hosts/targets interoperates cleanly.
- **Zero Target-OS Driver / Zero LAN Dependency:** Keyboard and mouse continue using standard USB HID (`kbdhid.sys` / `mouhid.sys` on Windows, `usbhid` on Linux, `IOHIDFamily` on macOS). Clipboard 2-way sync travels strictly over the CH9329 **Custom HID (`UsagePage 0xFF00`)** endpoint.
- **Single Static Core Crate:** All framing, pacing math, keymap translation, display snapping, and `MachineProfile` JSON schemas live in one shared pure-Rust crate (`uckvm-core`).
- **Modular OS Backends:** Separate Linux (`evdev` + X11/Wayland) and Windows (Win32 Raw Input + low-level hooks) backends share the same core state machine.

---

## 2. Cargo Workspace Architecture

```mermaid
flowchart TD
    CORE["crates/uckvm-core<br/>CH9329 • UC-HID • KeyMap • EdgeNavigator • MachineProfile"]
    GUI["crates/uckvm-gui<br/>System Tray + Interactive Arrangement Canvas (egui/eframe)"]
    LINUX["crates/uckvm-host-linux<br/>serialport + evdev EVIOCGRAB + XRandR / Wayland"]
    WINHOST["crates/uckvm-host-windows<br/>serialport + Win32 Hooks + Raw Input + EnumDisplayMonitors"]
    HELPER["crates/uckvm-helper<br/>Single-Binary User-Mode CH9329 HID Clipboard Bridge"]

    GUI --> CORE
    LINUX --> CORE
    WINHOST --> CORE
    HELPER --> CORE
    GUI -.-> LINUX
    GUI -.-> WINHOST
```

| Crate | Target OS | Key Dependencies | Responsibility |
| :--- | :--- | :--- | :--- |
| **`uckvm-core`** | All (`no_std`-friendly logic) | `serde`, `serde_json`, `thiserror` | CH9329 encoder/decoder (`0x01..0x08`, `0x87`, `0x88`), wire-rate mouse coalescing planner, `UCHIDFrame` fragmentation/reassembly, HID scancode tables, `EdgeNavigator` multi-monitor crossing math, `MachineProfile` persistence codec |
| **`uckvm-host-linux`** | Linux | `serialport`, `evdev`, `x11rb`, `arboard`, `wl-clipboard-rs` | Opens `/dev/ttyUSB*`, captures keyboard/mouse globally via `evdev` (`EVIOCGRAB`), queries X11 `XRandR` + pointer coordinates for seamless edge crossing (or hotkeys/IPC on Wayland), separates touchpad (`ABS_MT_*` / `BTN_TOUCH`) vs discrete wheel scroll |
| **`uckvm-host-windows`** | Windows 10/11 | `serialport`, `windows-rs` (`Win32::UI::Input`, `Graphics::Gdi`, `DataTransfer`) | Opens `COMx`, intercepts input with `WH_KEYBOARD_LL` / `WH_MOUSE_LL` + Raw Input (`WM_INPUT`) to distinguish Precision Touchpad vs Mouse wheel, reads monitor layout via `EnumDisplayMonitors`, watches `WM_CLIPBOARDUPDATE` |
| **`uckvm-helper`** | Linux & Windows | `hidapi`, `arboard`, `tray-icon` | Single portable user-mode binary replacing OS-specific scripts: opens CH9329 Custom HID (`VID 0x1A86`, `UsagePage >= 0xFF00` via `/dev/hidraw*` on Linux or `hid.dll` on Windows) for 2-way UTF-8 clipboard + display topology reporting; supports `--daemon` headless CLI or System Tray |
| **`uckvm-gui`** | Linux & Windows | `eframe` (`egui`), `tray-icon`, `winit` | Lightweight tray menu & interactive display arrangement canvas, profile selector, live `Tap / RX` diagnostics, and bundled `uckvm-helper` exporter |

---

## 3. Host × Target Compatibility Matrix

| Host Controller (CH340) → Target (CH9329) | Windows Target | Linux Target (X11 / Wayland / TTY) | macOS Target |
| :--- | :--- | :--- | :--- |
| **macOS Host** *(Swift v1.8.0, Ready)* | Edge crossing + 2-way HID clipboard (`WindowsHelper`) | Edge crossing + zero-install KM *(2-way clipboard ready once `uckvm-helper` lands)* | Edge crossing + zero-install KM |
| **Linux Host (X11)** *(Rust Phase 3)* | Edge crossing + 2-way HID clipboard | Edge crossing + 2-way HID clipboard | Edge crossing + zero-install KM |
| **Linux Host (Wayland)** *(Rust Phase 3)* | Hotkey / compositor-IPC edge crossing + 2-way HID clipboard | Hotkey / compositor-IPC + 2-way HID clipboard | Hotkey / compositor-IPC + zero-install KM |
| **Windows Host** *(Rust Phase 4)* | Edge crossing + 2-way HID clipboard | Edge crossing + 2-way HID clipboard | Edge crossing + zero-install KM |

---

## 4. Phased Delivery Plan

### Phase 1 — `uckvm-core` & Protocol Parity Tests
- Port `CH9329Protocol`, `HIDClipboardProtocol`, `KeyMap`, `EdgeNavigator`, `ScrollDirectionHelper`, and `MachineProfile` to pure Rust (`uckvm-core`).
- Match all **23 unit tests** from `UniversalControlKVMTestRunner` as `cargo test` golden-vector tests.
- Share `MachineProfile` JSON field names (`camelCase` via `#[serde(rename_all = "camelCase")]`) so exported profiles can be shared directly with macOS.

### Phase 2 — `uckvm-helper` (Unified 2-Way HID Clipboard Binary)
- Build `uckvm-helper` using `hidapi` targeting `VID 0x1A86` (`UsagePage >= 0xFF00`, chunked 64-byte `UC-HID` reports).
- **Linux support:** Works across both **Wayland** (`wl-clipboard-rs` / `wlr-data-control`) and **X11** (`x11rb` / `arboard`), plus a ready-to-install `99-ch9329-hid.rules` `udev` rule granting unprivileged `/dev/hidraw*` access.
- **Windows support:** Single unsigned/portable `uckvm-helper.exe` (~2–4 MB) as an optional compiled alternative to `WindowsHelper/UniversalControlKVM-HIDHelper.ps1` with instant startup and System Tray UI.
- Immediate win: **macOS v1.8.0 ↔ Linux** gets full **2-way UTF-8/Vietnamese clipboard** without modifying the macOS app.

### Phase 3 — `uckvm-host-linux` (Linux Controlling Windows / Mac / Linux)
- **Serial Engine:** `serialport` crate driving `/dev/ttyUSB*` (`ch341` built-in Linux kernel driver) with dedicated TX coalescer thread and RX `UC-HID` listener thread.
- **Global Input Capture (`evdev`):** Open `/dev/input/event*` keyboard and mouse devices, issue `EVIOCGRAB` when controlling the target, and release grab cleanly on return (`⌃⌥Esc` emergency unlock always honored at `evdev` level).
- **Separate Touchpad vs Mouse Scroll:** Naturally separated at the Linux kernel level by device capabilities (`INPUT_PROP_POINTER` / `ABS_MT_POSITION_X` vs `REL_WHEEL` without touchpad properties).
- **Seamless Crossing:**
  - **X11:** Query screen rects via `XRandR`, poll/watch cursor borders, warp/confine X11 cursor while `evdev` feeds target deltas.
  - **Wayland:** Start with `⌃⌥W` toggle + optional compositor adapters (Hyprland `hyprctl`, Sway IPC, KDE KWin script, GNOME Shell extension) for edge crossing.
- Ship `systemd --user` service unit + `udev` rules (`dialout` + `input` + `hidraw` groups).

### Phase 4 — `uckvm-host-windows` (Windows Controlling Linux / Mac / Windows)
- **Display Discovery:** `EnumDisplayMonitors` + DPI-aware physical/logical rect mapping matching `EdgeNavigator` semantics.
- **Input Capture & Device Distinction:** Combine `WH_KEYBOARD_LL` / `WH_MOUSE_LL` (swallowing events when remote-controlling) with Win32 **Raw Input (`WM_INPUT`)** to detect **Windows Precision Touchpad (`HID_USAGE_PAGE_DIGITIZER`, `Usage 0x05`)** vs external **Mouse wheel**, enabling exact trackpad vs mouse scroll inversion parity with macOS.
- **Cursor Hiding on Windows Host:** Clip/park cursor to corner and use transparent layered cursor-parking overlay or `SetSystemCursor` blank cursor while remote-controlling.

### Phase 5 — `uckvm-gui`, Packaging & CI Releases
- Unified lightweight `eframe` (`egui`) GUI + `tray-icon` mirroring the macOS popover: Machine Profile switcher, visual multi-monitor snap canvas, CH9329 Mode 0/Mode 2 indicator, Clipboard Sync panel, and `Tap / Serial` telemetry.
- GitHub Actions release matrix building:
  - Linux: `.deb`, `.rpm`, `.AppImage`, `tar.gz` (x86_64 & aarch64)
  - Windows: `.msi` installer & portable `.exe` (`x86_64-pc-windows-msvc`)

---

## 5. Planned `UC-HID` v2 Extensions (Backward-Compatible)

Future additions to `HIDFrameType` inside `UC-HID` (`0x55 0x43`) will let **macOS Swift**, **Linux Rust**, and **Windows Rust** hosts query rich target metadata dynamically without breaking `v1.7/v1.8` peers:

| Frame Type | Code | Payload | Purpose |
| :--- | :--- | :--- | :--- |
| **`displayTopology`** | `0x20` | Compact binary or JSON list of target monitor rects `(x, y, w, h, primary)` + virtual bounds | Auto-draws multi-monitor target clusters on the Host's Display Arrangement canvas and aligns `0...4095` aspect ratios across 2–3 Windows/Linux monitors |
| **`targetIdentity`** | `0x21` | `hostname`, `osType` (`win`/`linux`/`mac`) | Enables automatic **Machine Profile** switching when hot-plugging the CH9329 cable between different target PCs |
| **`clipboardImageMeta` / `Chunk`** | `0x30..0x31` | Compressed PNG/JPEG preview header + slices *(optional at `115200+ bps`)* | Future low-res screenshot / snippet image sync when running CH9329 at `115200 bps` or higher |

---

## 6. Key OS Engineering Challenges & Mitigations

| Platform | Challenge | Planned Mitigation |
| :--- | :--- | :--- |
| **Linux** | Non-root access to `/dev/ttyUSB*`, `/dev/input/event*`, and `/dev/hidraw*` | Package `udev` rules (`SUBSYSTEM=="hidraw"`, `TAG+="uaccess"`) and post-install setup check for `dialout`/`input` groups |
| **Linux (Wayland)** | Wayland prevents arbitrary apps from reading global pointer position or warping cursor | Rely cleanly on `evdev` for KM forwarding + offer toggle hotkey & opt-in compositor IPC plugins (Hyprland / Sway / KWin / GNOME) for edge crossing |
| **Windows Host** | Distinguishing laptop Precision Touchpad scroll from USB mouse wheel | Register `RIDEV_INPUTSINK` Raw Input for HID Digitizer Touchpad (`0x0D/0x05`) alongside mouse devices to track active scroll source per event |
| **Windows Binaries** | Unsigned `.exe` SmartScreen warnings | Sign release binaries via OSS code signing (e.g., SignPath) or provide reproducible GitHub Actions builds alongside the open PowerShell helper |
