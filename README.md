# Universal Control KVM

**Universal Control KVM** is a native macOS Menu Bar application (Swift + AppKit + SwiftUI) that lets you seamlessly share your Mac's keyboard, mouse, and trackpad with a Windows PC over an inexpensive **CH340 + CH9329 USB-to-HID cable** — **no software or drivers required on Windows**, and **no manual toggle shortcut needed**.

Move your cursor across the screen edge between your Mac displays and Windows just like Apple Universal Control.

---

## Features

- **Zero-Barrier Seamless KM:** Glide the cursor across any configured screen border to switch keyboard & mouse control between macOS and Windows automatically (with fast-flick overshoot carryover).
- **Multi-Monitor Mac Arrangement Canvas:** Reads all connected macOS displays with their true positions and resolutions, lets you drag and snap the `Windows` display to any edge (even across stepped multi-monitor setups), and highlights active crossing seams.
- **1:1 macOS Pointer Speed Sync:** Uses macOS's native `kCGMouseEventDeltaX/Y` tracking speed and acceleration directly by default, or lets you switch to custom scaling/acceleration.
- **Auto-Switch Keyboard Input Source:** Automatically switches macOS to an English/ASCII keyboard layout when entering Windows (preventing local IME/Telex interference) and restores your previous input source upon returning.
- **Auto-Hide macOS Cursor:** Hides the macOS cursor while controlling Windows and restores both cursor visibility and the active macOS app when returning.
- **Hardware-Level Emulation (CH9329):** Emulates standard USB HID keyboard (`0x02`) and absolute/relative mouse (`0x04` / `0x05`) with wire-rate serial pacing to eliminate TX buffer lag.
- **Relative Mouse Mode (Games / 3D):** Optional relative delta mode for 3D apps and games, plus quick Windows shortcuts (`Win+R`, `Win+L`, `Ctrl+Alt+Del`) and emergency hotkey return (`⌃⌥Esc`).

---

## Hardware Wiring

Plug the **CH340 + CH9329** USB-to-HID cable in the correct direction:

| Cable End | Connect To | Role |
| :--- | :--- | :--- |
| **CH340 port** | **Mac** | Serial UART bridge (`/dev/cu.usbserial-*`) receiving commands from Universal Control KVM |
| **CH9329 port** | **Windows** | Emulates plug-and-play USB HID keyboard & mouse (no Windows software needed) |

*(Modern macOS versions include built-in CH340 drivers. If no `/dev/cu.usbserial-*` port appears, install the WCH `CH34xVCPDriver`.)*

---

## Build & Run

Requires macOS 13+ and Xcode Command Line Tools (`swift`).

```bash
# Run unit tests
swift run UniversalControlKVMTestRunner

# Build and sign dist/Universal Control KVM.app
chmod +x scripts/build_app.sh
./scripts/build_app.sh

# Launch the app
open "dist/Universal Control KVM.app"
```

### Persistent Code Signing Identity (Automatic / Optional)

`./scripts/build_app.sh` automatically selects an available valid code-signing certificate from your macOS Keychain (preserving Accessibility & Input Monitoring permissions across rebuilds), and falls back to ad-hoc signing (`-`) if none is installed. You can also specify a certificate explicitly:

```bash
SIGN_IDENTITY="Your Signing Certificate Name" ./scripts/build_app.sh
```

---

## macOS Permissions Setup

Global keyboard and mouse interception (`CGEventTap`) requires explicit macOS privacy permissions:

1. Open **Universal Control KVM** from the Menu Bar and click **Accessibility** (and **Input** if needed) or open **System Settings → Privacy & Security → Accessibility** / **Device Control and Data Access**.
2. Enable **Universal Control KVM.app** in both **Accessibility** and **Input Monitoring** (if listed).
3. Click **Relaunch** inside the popover if `Tap: OFF` still appears after toggling permission.
4. Once the bottom status line shows `Tap: ON` and `Cursor: (x, y)` updates as you move your mouse, seamless edge crossing is live.

---

## Usage

1. Plug in the CH340 + CH9329 cable (CH340 → Mac, CH9329 → Windows). **Auto-connect** opens the serial port automatically on launch (or click **Auto-Detect**).
2. In **Display Arrangement & Universal Control**, drag the blue **Windows** screen next to any Mac display edge. The glowing cyan border marks where the cursor will cross.
3. Simply move your cursor across the cyan edge to control Windows, and glide back across the facing edge to return to macOS.
4. **Shortcuts:**
   - `⌃⌥W` (configurable to `⌃⌥Space` or `⌃⌥Tab`): Manual toggle between Mac and Windows.
   - `⌃⌥V`: Type the current Mac ASCII clipboard directly into the focused Windows field.
   - `⌃⌥Esc`: Emergency return to macOS (always cancels active typing, releases all held keys, unhides the Mac cursor, and restores input source).
5. **Clipboard Sync (`CH9329 HID`):**
   - **2-Way Hardware HID Bridge (Recommended, no LAN/Wi-Fi required, VPN-safe):**
     - Click **Windows Helper (.ps1)** in the menu bar popover to reveal [WindowsHelper/UniversalControlKVM-HIDHelper.ps1](WindowsHelper/UniversalControlKVM-HIDHelper.ps1) and [WindowsHelper/Start-HIDHelper.bat](WindowsHelper/Start-HIDHelper.bat).
     - Copy both files to your Windows PC and double-click `Start-HIDHelper.bat` (pure user-mode PowerShell, no admin rights or `.sys` driver needed). Requires CH9329 in **Mode 0** (Keyboard + Mouse + Custom HID).
     - Copying text (ASCII, Vietnamese UTF-8, emoji) on Windows pushes it straight to macOS over the USB HID cable; crossing from Mac to Windows automatically pushes fresh Mac text to Windows so standard `Ctrl+V` / `⌘V` works seamlessly both ways.
   - **1-Way Zero-Install Fallback (Mac → Windows):** When the Windows HID Helper is not running:
     - **Smart Paste:** Copy ASCII text on Mac, move onto Windows, and press `Ctrl+V` (or `⌘V` with **Swap Command ↔ Ctrl**). Universal Control KVM types the fresh Mac clipboard once, then returns `Ctrl+V` to Windows native paste.
     - **Unicode / Vietnamese Sync:** Click **Sync Unicode** in the menu bar popover to push UTF-8 text into the Windows clipboard via a Base64-encoded PowerShell `Set-Clipboard` command (`Win+R`).

---

## Documentation

- [Architecture & CH9329 Protocol Guide](docs/ARCHITECTURE.md)

---

## License

This project is licensed under the **GNU General Public License v3.0 (GPL-3.0)** — see [LICENSE](LICENSE) for full terms.
