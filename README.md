<div align="center">

<img src="docs/assets/app-icon.png" width="112" height="112" alt="Universal Control KVM Icon" />

# Universal Control KVM

**Apple Universal Control experience between macOS and Windows — powered by a \$5 USB HID cable.**

[![Platform](https://img.shields.io/badge/macOS-13%2B-000000?logo=apple&logoColor=white)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-5.9-F05138?logo=swift&logoColor=white)](https://swift.org/)
[![Hardware](https://img.shields.io/badge/Hardware-CH340%20%2B%20CH9329-0EA5E9)](#hardware-requirements--wiring)
[![Version](https://img.shields.io/badge/Version-1.9.0-22C55E)](https://github.com/LamPPKK/universal-control-kvm)
[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-blue.svg)](LICENSE)

[Features](#features) • [Comparison](#why-universal-control-kvm) • [Hardware](#hardware-requirements--wiring) • [Build & Run](#build-code-signing--launch) • [Permissions](#macos-permissions-setup) • [Clipboard Sync](#usage--clipboard-sync-guide) • [Shortcuts](#keyboard-shortcuts--controls) • [Troubleshooting](#troubleshooting--faq) • [Architecture](docs/ARCHITECTURE.md) • [Rust Roadmap](docs/ROADMAP_RUST.md)

</div>

---

**Universal Control KVM** is a native macOS Menu Bar utility (Swift + AppKit + SwiftUI) that lets your Mac's keyboard, mouse, trackpad, and clipboard flow seamlessly onto a Windows PC over an inexpensive **CH340 + CH9329 USB-to-HID cable**.

To Windows, the cable appears as a genuine **plug-and-play USB composite Keyboard, Mouse, and Custom HID device** — so keyboard & mouse sharing works with **zero Windows software**, **zero kernel drivers**, and **even through Lock Screens, UAC prompts, BIOS, corporate VPNs, and VDI sessions**. Add the optional **1-file user-mode PowerShell helper** on Windows and you also unlock **2-way UTF-8 / Vietnamese clipboard sync** straight over the same USB cable without Wi-Fi or LAN.

---

## Why Universal Control KVM?

| Capability | Universal Control KVM (`CH9329` + Optional Helper) | Software KM (`Synergy` / `Deskflow` / `Input Leap`) | Physical USB KVM Switch Button |
| :--- | :---: | :---: | :---: |
| **Works on Windows Lock Screen / UAC / `Ctrl+Alt+Del` / BIOS** | **Yes** (real USB HID hardware) | No (blocked by Session 0 / UAC) | Yes |
| **Immune to Corporate VPNs & Firewalls** | **Yes** (100% USB hardware path) | Often breaks on VPN / isolated subnets | Yes |
| **Zero-Barrier Cursor Crossing Between Displays** | **Yes** (multi-monitor edge canvas) | Yes | No (requires hardware button) |
| **Keyboard & Mouse Without Windows Software** | **Yes** | No (requires daemon on both OSes) | Yes |
| **1:1 macOS Trackpad Speed & Auto Cursor Hide** | **Yes** | Varies | Hardware-dependent |
| **2-Way UTF-8 Clipboard Sync Over USB** | **Yes** (with 1-file user-mode helper; 1-way fallback without it) | LAN only | No |

---

## Features

### Seamless Multi-Display Universal Control
- **Interactive Display Arrangement Canvas:** Automatically reads all connected macOS displays (`CGDisplayBounds`) with their true coordinates and resolutions. Drag and snap the virtual `Windows` screen — or multi-monitor **Windows clusters** (`Win 1`, `Win 2`, …) — to any edge of any Mac display, including stepped multi-monitor stacks (`fullSideCrossing`).
- **Windows Multi-Monitor Auto-Detection & Presets:** When [WindowsHelper/UniversalControlKVM-HIDHelper.ps1](WindowsHelper/UniversalControlKVM-HIDHelper.ps1) is active, it detects all physical Windows monitors (`Screen.AllScreens`, Per-Monitor DPI-Aware) and syncs the exact multi-monitor layout over CH9329 Custom HID (`0x20`), preventing horizontal speed stretching and L-corner dead zones. Built-in dual-monitor presets (`Dual 1080p`, `Dual 1080p Stacked`, `Dual 1440p`, `1080p + 1440p`) are also available without installing anything on Windows.
- **Glowing Crossing Edge Indicator:** Highlights the exact shared border in cyan and renders progressive edge-push feedback when an optional resistance threshold is enabled.
- **Fast-Flick Overshoot Carryover:** Overshoot velocity across the seam translates directly into initial cursor travel on the target display for natural Continuity-like motion.

### Native macOS Ergonomics
- **1:1 macOS Pointer Speed Sync:** Passes macOS's native `kCGMouseEventDeltaX/Y` tracking speed and acceleration directly by default, or lets you switch to a custom sensitivity slider (`0.5x–5.0x`) and pointer curve.
- **Separate Trackpad & Mouse Scroll Directions:** Independently toggle natural scroll inversion for your Apple Trackpad (`scrollWheelEventIsContinuous`) versus an external mouse scroll wheel.
- **Per-Machine Settings Profiles:** Save distinct display arrangements, scroll directions, mouse speed/mode, hotkeys, and serial settings per Windows PC — switch profiles from the popover in one click when moving your Mac between desks.
- **Auto-Hide macOS Cursor:** Parks the Mac cursor cleanly at the entry point, conceals it behind a balanced `NSCursor.hide()` + transparent `.screenSaver` shield window, and restores both cursor visibility and the previously focused macOS window on return.
- **Auto-Switch Keyboard Input Source:** Automatically switches macOS to an English/ASCII input source (`ABC` / `US`) upon entering Windows so local IMEs (such as Vietnamese Telex/VNI) never corrupt HID scancodes, and restores your previous macOS layout when you glide back.
- **Native Menu Bar Polish:** Custom Universal Control-inspired app icon, `display.2` menu bar indicator reflecting connection & active Windows control state, and automatic CH340 USB cable connection on launch.

### Bidirectional Clipboard Sync (`CH9329 HID`)
- **2-Way USB HID Bridge (Recommended, Zero LAN / VPN-Safe):** Using CH9329 **Mode 0** (`CMD_SEND_MY_HID_DATA` `0x06` / `CMD_READ_MY_HID_DATA` `0x87`) plus [WindowsHelper/UniversalControlKVM-HIDHelper.ps1](WindowsHelper/UniversalControlKVM-HIDHelper.ps1), UTF-8 text (including Vietnamese diacritics and emoji, up to 12 KB) syncs **Windows ↔ Mac** directly over the USB cable with no admin privileges or network socket.
- **1-Way Zero-Install Fallback (Mac → Windows):** When no helper is running on Windows (or if the chip is configured in Mode 2):
  - **Smart Paste (`Ctrl+V` / `⌘V`):** Automatically types fresh Mac ASCII text once when pasted on Windows, then returns subsequent `Ctrl+V` presses (or anything after `Ctrl+C` / `Ctrl+X` on Windows) to native Windows paste.
  - **Direct Type (`⌃⌥V`):** Types the current Mac ASCII clipboard immediately into the active Windows field.
  - **Sync Unicode (`Win+R` PowerShell):** Encodes arbitrary UTF-8 text into ASCII-safe Base64 and runs a hidden `Set-Clipboard` command on Windows.
  - **Instant Cancel:** Press `⌃⌥Esc` or click **Stop** in the popover to abort typing or HID transfers immediately and release all modifier keys.

### Hardware HID Engine
- **Absolute & Relative/3D Mouse Modes:** Uses 12-bit USB HID absolute positioning (`0...4095`) for seamless edge alignment, or switch to relative delta mode (`0x05`) for 3D viewports and games.
- **Wire-Rate Coalescing (`CH9329Controller`):** Merges high-frequency 120+ Hz mouse/trackpad deltas and paces UART writes to match `9600` or `115200 bps` wire bandwidth — eliminating TX buffer lag.
- **Windows Quick Actions:** One-click `Win + R`, `Win + L`, `Ctrl+Alt+Del`, and `Release Keys` in the popover.

---

## Topology Diagram

```mermaid
flowchart LR
    MAC["macOS App<br/>CGEventTap + EdgeNavigator"] -->|"UART Serial<br/>9600 / 115200 bps"| CH340["CH340 USB-UART"]
    CH340 <-->|"TX/RX Pins"| CH9329["CH9329 USB HID Chip"]
    CH9329 -->|"USB Keyboard & Mouse<br/>(Zero Agent)"| WIN_HID["Windows OS<br/>kbdhid.sys / mouhid.sys"]
    CH9329 <-->|"USB Custom HID 0xFF00<br/>(Optional 2-Way Clipboard)"| WIN_HELPER["WindowsHelper (.ps1)<br/>User-Mode System Tray"]
```

---

## Hardware Requirements & Wiring

Plug your **CH340 + CH9329** USB-to-HID cable in the right direction:

| Cable End | Connect To | Function |
| :--- | :--- | :--- |
| **CH340 end** | **Mac** | Creates `/dev/cu.usbserial-*` UART serial interface driven by Universal Control KVM |
| **CH9329 end** | **Windows PC** | Enumerates as standard USB HID Keyboard + Mouse + Custom HID (`VID 0x1A86`, `PID 0xE129`) |

- **CH340 Driver on macOS:** Modern macOS versions include built-in AppleUSBCHCOM drivers. If no `/dev/cu.usbserial-*` device appears, install WCH's `CH34xVCPDriver`.
- **Chip Mode (`Mode 0` vs `Mode 2`):** When connecting, Universal Control KVM queries `CMD_GET_PARA_CFG` (`0x08`) and displays the chip mode in the Clipboard Sync status row:
  - **Mode 0 (Default):** Keyboard + Mouse + Custom HID (`0xFF00`) — supports both **2-way USB HID clipboard** and keyboard/mouse.
  - **Mode 2:** Keyboard + Mouse only — automatically uses the **1-way zero-install clipboard fallback**.
- **Baudrate:** Defaults to `9600 bps` (standard factory CH9329 baud). If your cable is configured for `115200 bps`, click **Auto-Detect** — the app probes both `9600` and `115200 bps` and clipboard/mouse pacing scales automatically.

---

## Build, Code Signing & Launch

Requires **macOS 13+** and **Xcode Command Line Tools** (`swift`).

```bash
# 1. Run the 21-test standalone verification suite
swift run UniversalControlKVMTestRunner

# 2. Build and sign dist/Universal Control KVM.app (bundles WindowsHelper inside Resources)
chmod +x scripts/build_app.sh
./scripts/build_app.sh

# 3. Launch the app
open "dist/Universal Control KVM.app"
```

### Persistent Code Signing Identity (Recommended for TCC Permissions)

`./scripts/build_app.sh` automatically selects the first valid code-signing certificate in your macOS Keychain (falling back to ad-hoc `-` only if none is found). Using a persistent local certificate preserves your **Accessibility** and **Input Monitoring** grants across rebuilds so you do not have to re-approve permissions every time you compile.

To specify a certificate explicitly:

```bash
SIGN_IDENTITY="Your Signing Certificate Name" ./scripts/build_app.sh
```

---

## macOS Permissions Setup

Global keyboard and mouse interception (`CGEventTap`) requires macOS privacy approval:

1. Launch **Universal Control KVM** from the Menu Bar and click **Accessibility** (and **Input** if shown) in the warning banner, or open **System Settings → Privacy & Security → Accessibility** / **Input Monitoring**.
2. Enable **Universal Control KVM.app**.
3. If the bottom telemetry line still reads `Tap: OFF` after granting access, click **Relaunch** directly inside the popover banner.
4. Once `Tap: ON` appears and `Cursor: (x, y)` updates as you move your pointer, edge crossing is ready.

---

## Usage & Clipboard Sync Guide

### Basic Control
1. Plug the cable in (**CH340 → Mac**, **CH9329 → Windows**). With **Auto-connect cable on launch** enabled, the port connects automatically (or click **Auto-Detect**).
2. In **Display Arrangement & Universal Control**, drag the blue **Windows** display against whichever Mac screen edge matches your physical desk layout. A **cyan border** highlights active crossing seams.
3. Move your cursor across the cyan edge to control Windows seamlessly, and glide back across the facing edge to return to macOS.

### Option A: 2-Way Clipboard over USB Cable (Recommended)
No LAN, Wi-Fi, admin privileges, or `.sys` kernel driver required:
1. Open the Menu Bar popover and click **Windows Helper (.ps1)** to reveal the helper folder in Finder (also available in [WindowsHelper/](WindowsHelper/)).
2. Copy `UniversalControlKVM-HIDHelper.ps1` and `Start-HIDHelper.bat` onto your Windows PC.
3. Double-click **`Start-HIDHelper.bat`** on Windows (see [WindowsHelper/README.md](WindowsHelper/README.md) for auto-start on login).
4. Once the status indicator turns green (**`● 2-Way CH9329 HID Bridge Active`**):
   - **Windows → Mac:** Copy any text on Windows — it immediately updates the macOS clipboard over USB.
   - **Mac → Windows:** Copy text on Mac and glide your cursor onto Windows (or click **Send via HID**) — it is pushed directly into Windows's real clipboard so `Ctrl+V` / `⌘V` works natively with full Unicode/Vietnamese support.

### Option B: 1-Way Zero-Install Fallback (No Software on Windows)
When the Windows helper is not running:
- **Smart Paste (`Ctrl+V` / `⌘V`):** Copy ASCII text on Mac, move onto Windows, and press `Ctrl+V` (or `⌘V` with **Swap Command (⌘) ↔ Ctrl**). Universal Control KVM types the fresh Mac clipboard once, then passes later `Ctrl+V` presses directly to Windows.
- **Direct Type (`⌃⌥V` / `Type (⌃⌥V)` button):** Types the current Mac ASCII clipboard immediately at the Windows cursor.
- **Sync Unicode button:** Click **Sync Unicode** in the popover to push UTF-8 / Vietnamese text into Windows via a hidden `Win+R` PowerShell `Set-Clipboard` command.

---

## Keyboard Shortcuts & Controls

| Shortcut / Control | Action |
| :--- | :--- |
| **Cursor across cyan edge** | Seamless switch between macOS and Windows (`Universal` mode) |
| **`⌃⌥W`** *(or `⌃⌥Space` / `⌃⌥Tab`)* | Manual toggle between macOS and Windows control |
| **`⌃⌥V`** | Direct-type current Mac ASCII clipboard into focused Windows field |
| **`⌃⌥Esc`** | **Emergency return:** aborts typing/HID transfers, releases all keys, unhides Mac cursor, restores input source |
| **Popover Quick Actions** | Send `Win + R`, `Win + L`, `Ctrl+Alt+Del`, or `Release Keys` |

---

## Troubleshooting & FAQ

<details>
<summary><strong>Status bar shows <code>Tap: OFF</code> even though Accessibility is enabled in System Settings</strong></summary>

1. If you previously ran an ad-hoc build or replaced the `.app`, remove the stale entry (`-` button) in **System Settings → Privacy & Security → Accessibility** and re-add `dist/Universal Control KVM.app`, then click **Relaunch**.
2. Make sure `./scripts/build_app.sh` signed with a real Keychain certificate (`designated => ... certificate root`) rather than ad-hoc `-`.

</details>

<details>
<summary><strong>Windows HID Helper says <code>Waiting for CH9329 Custom HID (Mode 0)</code></strong></summary>

1. Check the **Clipboard Sync** status inside the macOS popover: if it reads **`Mode 2 (KB+Mouse) — Custom HID disabled`**, your CH9329 cable was flashed in Mode 2 instead of Mode 0. Reconfigure the chip to **Mode 0** using WCH's CH9329 configuration tool (or continue using the built-in **1-Way Zero-Install Fallback**).
2. Confirm the **CH9329 end** of the cable is plugged directly into the Windows PC (not reversed).

</details>

<details>
<summary><strong>Mouse cursor jumps or misses Windows screen corners (or feels stretched on 2 Windows monitors)</strong></summary>

1. If you use **2 or more monitors on Windows**, either run [WindowsHelper/Start-HIDHelper.bat](WindowsHelper/Start-HIDHelper.bat) for **automatic physical monitor detection** (rendered as `Win 1`, `Win 2` in Display Arrangement), or select a matching dual-monitor preset such as **Dual 1080p (3840×1080)** or **1080p + 1440p (4480×1440)** in the resolution dropdown.
2. For single-monitor setups, match the Windows resolution preset to your desktop resolution (or use `Relative (Games / 3D)` mode for FPS camera-lock apps).

</details>

<details>
<summary><strong>Typing on Windows produces garbled accented letters when macOS uses Vietnamese Telex/VNI</strong></summary>

Enable **Switch keyboard to English on Windows** inside **Input & Controls** (enabled by default). Universal Control KVM automatically saves your `TISInputSource` on entry, switches to `ABC`/`US` while on Windows, and restores Vietnamese Telex/VNI when returning to macOS.

</details>

<details>
<summary><strong>No <code>/dev/cu.usbserial-*</code> port appears on macOS</strong></summary>

Verify the **CH340 end** is connected to your Mac (not Windows). Try another USB port/adapter, and if macOS still does not enumerate the USB-UART bridge, install WCH's official `CH34xVCPDriver` for macOS and click **Auto-Detect**.

</details>

---

## Documentation

- [Architecture & Protocol Guide](docs/ARCHITECTURE.md) — Threading model, full CH9329 binary protocol, wire-rate coalescing, `UC-HID` clipboard framing, and display crossing math.
- [Windows HID Helper Guide](WindowsHelper/README.md) — Setup, CLI flags, auto-start on login, and user-mode HID details.
- [Cross-Platform Rust Roadmap (Linux & Windows)](docs/ROADMAP_RUST.md) — Planned Cargo workspace, Linux `evdev` / Windows Raw Input host engines, and unified Rust HID helper.

---

## License

This project is licensed under the **GNU General Public License v3.0 (GPL-3.0)** — see [LICENSE](LICENSE) for full terms.
