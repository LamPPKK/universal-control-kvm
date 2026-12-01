# Architecture & Protocol Guide

## Overview

**Universal Control KVM** bridges macOS input events (`CoreGraphics` / `CGEventTap`) to a **WCH CH9329** USB HID emulator chip over a **CH340** USB-UART serial link. Windows sees a standard composite USB HID keyboard and mouse with zero host software installed.

```text
┌───────────────────────────┐        UART (9600/115200)        ┌──────────────┐       USB HID       ┌──────────────┐
│           macOS           │ ─────── /dev/cu.usbserial ─────▶ │ CH340+CH9329 │ ──────────────────▶ │  Windows PC  │
│  CGEventTap + EdgeNav     │                                  │  Hardware    │  Keyboard & Mouse   │ (Zero Agent) │
└───────────────────────────┘                                  └──────────────┘                     └──────────────┘
```

---

## Module Structure

| Target | Files | Responsibility |
| :--- | :--- | :--- |
| `UniversalControlKVMCore` | `SerialPort.swift`, `CH9329Protocol.swift`, `KeyMap.swift`, `EdgeNavigator.swift` | POSIX `termios` serial I/O, CH9329 framing/pacing, macOS-to-HID keymap, multi-display geometry & snapping |
| `UniversalControlKVM` | `InputInterceptor.swift`, `AppState.swift`, `PopoverView.swift`, `DisplayArrangementView.swift`, `EdgeIndicatorOverlay.swift`, `HUDOverlay.swift`, `InputSourceManager.swift`, `MacCursorHider.swift`, `main.swift` | Menu Bar app, `CGEventTap` interception, interactive arrangement canvas, cursor hiding, TIS input switching |
| `UniversalControlKVMTestRunner` | `main.swift` | Standalone unit test suite covering protocol packets, keymap, multi-display crossing, and pointer acceleration |

---

## CH9329 Serial Protocol (`CH9329Protocol.swift`)

All packets sent from macOS to the CH9329 use Mode 0 Protocol Transmission framing:

```text
[0x57] [0xAB] [ADDR=0x00] [CMD] [LEN] [DATA (LEN bytes)] [SUM]
```

Where `SUM = (sum of all preceding bytes) & 0xFF`.

| Command | Code | Data Length | Purpose |
| :--- | :--- | :--- | :--- |
| `CMD_GET_INFO` | `0x01` | `0` | Probes chip firmware version, USB host connection status, and LED lock states (`0x81` reply) |
| `CMD_SEND_KB_GENERAL_DATA` | `0x02` | `8` | `[modifier_mask, 0x00, key1..key6]` standard 6-key rollover HID keyboard report |
| `CMD_SEND_MS_ABS_DATA` | `0x04` | `7` | `[0x02, buttons, xLo, xHi, yLo, yHi, wheel]` absolute mouse coordinates in `0...4095` |
| `CMD_SEND_MS_REL_DATA` | `0x05` | `5` | `[0x01, buttons, dx, dy, wheel]` signed 8-bit (`-127...127`) relative mouse delta |

### Wire-Rate Serial Pacing (`CH9329Controller.drainLoop`)

High-refresh mice and Apple Trackpads emit `mouseMoved` events at 120+ Hz, whereas a `9600 bps` UART link can only transmit roughly 70–85 packets per second. Writing every event blindly overflows the OS/CH340 TX buffer and introduces seconds of cursor lag.

`CH9329Controller` solves this via **pace-before-dequeue coalescing**:
1. Input callbacks update shared latest state (`absX`, `absY`, or accumulated `dx`/`dy`/`wheel`) under an `NSLock` and wake a dedicated `.userInteractive` serial `DispatchQueue`.
2. Before dequeuing a continuous mouse move, `drainLoop()` paces to the wire time of the previous packet (`(packetBytes * 10 / baudrate) + 1 ms`), waking in `<= 2 ms` slices if an urgent keyboard or mouse button event arrives.
3. Once ready, `drainLoop()` dequeues the **single freshest** coalesced packet and writes it immediately, periodically flushing unread CH9329 ACK bytes (`TCIFLUSH`).

---

## Multi-Display Universal Control Geometry (`EdgeNavigator.swift`)

All display coordinates use CoreGraphics top-left Y-down space (`CGDisplayBounds`).

1. **Snapping & Shared Seams:** `snapWindowsRect()` snaps the `Windows` display cleanly against any edge of any connected Mac display without interior overlap.
2. **Entry Crossing (`findEntryCrossing`):** Detects when the Mac cursor touches or flicks across an active crossing edge (including across stepped multi-monitor setups when `fullSideCrossing` is enabled, and trackpad edge-clamped `dx == 0` arrivals when `instantTouch` is active). Any overshoot past the border carries continuously into `(winX, winY)`.
3. **Return Crossing (`advanceWindowsCursorInLayout`):** In `universalAbsolute` mode, macOS tracks normalized Windows coordinates `(winX, winY) ∈ [0, 1]²`. Moving past the Windows border facing Mac warps the Mac cursor back onto the corresponding Mac display with overshoot-adjusted inset (`16...44 pt`) to avoid bounce.

---

## macOS UX Polish

- **Cursor Hiding (`MacCursorHider.swift`):** Parks the Mac cursor, displays a tiny borderless `6×6` transparent shield window at `.screenSaver` level, calls balanced `NSCursor.hide()`, and restores both `NSCursor.unhide()` and the previously frontmost macOS app upon return or app termination.
- **Keyboard Input Source Switching (`InputSourceManager.swift`):** Saves the active `TISInputSource` ID on entry, selects an English/ASCII layout (`ABC` / `US`) while controlling Windows so macOS IMEs (such as Vietnamese Telex) never interfere with HID keycodes, and restores the original layout upon return.
- **Mac → Windows Clipboard (`ClipboardManager.swift` & `CH9329Controller`):** Because CH9329 is a unidirectional Mac → Windows USB HID device, clipboard paste works without any Windows agent:
  - **Smart & Direct ASCII Typing:** `KeyMap.hidKeystroke(for:)` maps printable US QWERTY ASCII characters (plus `Tab` and `Enter`) to CH9329 keyboard packets paced cleanly for 9600 or 115200 baud. `ClipboardManager` tracks `NSPasteboard.general.changeCount` on Mac→Windows entry so the first `Ctrl+V` (or swapped `⌘V`) consumes fresh Mac text cleanly and falls back to native Windows `Ctrl+V` thereafter or after `Ctrl+C` / `Ctrl+X` on Windows.
  - **UTF-8 / Unicode Clipboard Sync:** `KeyMap.buildWindowsSetClipboardCommand(for:)` encodes arbitrary UTF-8 payloads into Base64 inside an ASCII-only `powershell -WindowStyle Hidden` `Set-Clipboard` command triggered via `Win+R`, allowing native `Ctrl+V` paste of Vietnamese text and emoji on Windows.
  - **Cancellation:** `CH9329Controller.cancelTyping()` (triggered by `⌃⌥Esc` or the popover **Stop** button) aborts mid-stream and clears held modifiers immediately.
