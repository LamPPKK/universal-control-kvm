# Architecture & Protocol Guide

This document describes the internal architecture, threading model, serial hardware protocol, `UC-HID` framing, and multi-display geometry of **Universal Control KVM v1.9.0**.

---

## System & Threading Architecture

**Universal Control KVM** bridges macOS input events (`CGEventTap`) to a **WCH CH9329** USB HID emulator chip over a **CH340** USB-UART serial link, while optionally hosting a full-duplex **Custom HID** clipboard channel (`Mode 0`) with a user-mode Windows tray helper.

```mermaid
flowchart TD
    subgraph MAC["macOS Host (UniversalControlKVM.app)"]
        TAP["CGEventTap (Main RunLoop)<br/>Global Key / Mouse / Edge Intercept"]
        NAV["EdgeNavigator<br/>Display Geometry & Crossing Math"]
        APP["AppState & ClipboardManager<br/>(@MainActor + NSPasteboard)"]
        TXQ["CH9329Controller.serialQueue<br/>(.userInteractive Coalesced TX)"]
        RXQ["CH9329Controller.rxQueue<br/>(.utility Async UART Reader)"]
        PARSER["HIDSerialStreamParser<br/>0x87 Extractor & Chunk Reassembler"]

        TAP --> NAV
        TAP --> APP
        NAV --> TXQ
        APP --> TXQ
        RXQ --> PARSER
        PARSER --> APP
    end

    SERIAL["/dev/cu.usbserial-*<br/>CH340 UART (9600 / 115200 bps)"]
    TXQ -->|"CH9329 Frames<br/>0x02 KB / 0x04 Abs / 0x05 Rel / 0x06 HID"| SERIAL
    SERIAL -->|"0x81..0x88 Replies +<br/>Unsolicited 0x87 Custom HID"| RXQ

    subgraph CHIP["WCH CH9329 USB HID Bridge"]
        HID_KB["USB Keyboard Interface"]
        HID_MS["USB Mouse Interface"]
        HID_CU["Vendor Custom HID Interface<br/>(UsagePage 0xFF00, Mode 0)"]
    end

    SERIAL <--> CHIP

    subgraph WIN["Windows PC"]
        OS_HID["Built-in Windows HID Drivers<br/>kbdhid.sys / mouhid.sys / hidclass.sys"]
        HELPER["Optional 1-File User-Mode Helper<br/>UniversalControlKVM-HIDHelper.ps1<br/>(WM_CLIPBOARDUPDATE <-> Overlapped HID I/O)"]
        OS_HID <--> HELPER
    end

    HID_KB --> OS_HID
    HID_MS --> OS_HID
    HID_CU <--> OS_HID
```

---

## Repository & Target Structure

| Target / Folder | File | Responsibility |
| :--- | :--- | :--- |
| **`UniversalControlKVMCore`** | [`SerialPort.swift`](../Sources/UniversalControlKVMCore/SerialPort.swift) | Non-blocking POSIX `termios` UART open, `poll`-guarded read/write, port priority discovery (`/dev/cu.usbserial-*`, `wchusbserial`) |
| | [`CH9329Protocol.swift`](../Sources/UniversalControlKVMCore/CH9329Protocol.swift) | Binary frame encoder/decoder (`0x01..0x08`, `0x81`, `0x87`, `0x88`), wire-rate coalescing `drainLoop`, async `rxQueue`, ASCII typing & PowerShell Base64 runner |
| | [`HIDClipboardProtocol.swift`](../Sources/UniversalControlKVMCore/HIDClipboardProtocol.swift) | `UCHIDFrame` 8-byte framing (`0x55 0x43`), UTF-8 boundary-safe 56-byte fragmentation, `HIDSerialStreamParser` multi-chunk reassembly |
| | [`KeyMap.swift`](../Sources/UniversalControlKVMCore/KeyMap.swift) | macOS virtual keycode → USB HID scancode table, ASCII US QWERTY character → `HIDKeystroke`, `isPureASCII`, Base64 `Set-Clipboard` generator |
| | [`MachineProfile.swift`](../Sources/UniversalControlKVMCore/MachineProfile.swift) | `ScrollDirectionHelper` (trackpad vs external mouse wheel) and `MachineProfile` JSON codec for per-machine settings persistence |
| | [`EdgeNavigator.swift`](../Sources/UniversalControlKVMCore/EdgeNavigator.swift) | `ScreenRect`, display seam snapping, `findEntryCrossing`, `advanceWindowsCursorInLayout`, custom pointer curve vs 1:1 macOS delta sync |
| **`UniversalControlKVM`** | [`main.swift`](../Sources/UniversalControlKVM/main.swift) | `NSStatusItem` (`display.2`) Menu Bar delegate and `NSPopover` lifecycle |
| | [`AppState.swift`](../Sources/UniversalControlKVM/AppState.swift) | `@MainActor` state store, `UserDefaults` persistence, permission/auto-connect timers, HID bridge callbacks, Smart Paste fallback orchestration |
| | [`InputInterceptor.swift`](../Sources/UniversalControlKVM/InputInterceptor.swift) | `CGEventTap` global event interception, `⌃⌥W` / `⌃⌥V` / `⌃⌥Esc` shortcuts, Smart Paste `Ctrl+V` / `⌘V` interception, cursor parking & edge push state |
| | [`ClipboardManager.swift`](../Sources/UniversalControlKVM/ClipboardManager.swift) | `NSPasteboard.general.changeCount` polling and bidirectional echo suppression (`lastReceivedFromWindows`) |
| | [`DisplayArrangementView.swift`](../Sources/UniversalControlKVM/DisplayArrangementView.swift) | Interactive macOS + Windows drag-and-snap display arrangement canvas |
| | [`EdgeIndicatorOverlay.swift`](../Sources/UniversalControlKVM/EdgeIndicatorOverlay.swift) | Borderless overlay highlighting active crossing edges and push threshold progress |
| | [`HUDOverlay.swift`](../Sources/UniversalControlKVM/HUDOverlay.swift) | Optional floating mode-switch notification HUD |
| | [`InputSourceManager.swift`](../Sources/UniversalControlKVM/InputSourceManager.swift) | Carbon `TISInputSource` auto-switch to English/ASCII on Windows entry and restore on exit |
| | [`MacCursorHider.swift`](../Sources/UniversalControlKVM/MacCursorHider.swift) | `6×6` transparent `.screenSaver` shield window + balanced `NSCursor.hide()` / `unhide()` and frontmost app restoration |
| | [`PopoverView.swift`](../Sources/UniversalControlKVM/PopoverView.swift) | SwiftUI Menu Bar control center |
| **`UniversalControlKVMTestRunner`** | [`main.swift`](../Sources/UniversalControlKVMTestRunner/main.swift) | 21-test standalone executable verification suite |
| **`WindowsHelper`** | [`UniversalControlKVM-HIDHelper.ps1`](../WindowsHelper/UniversalControlKVM-HIDHelper.ps1) | 1-file user-mode PowerShell + C# tray agent opening CH9329 Vendor HID (`0xFF00`) |
| | [`Start-HIDHelper.bat`](../WindowsHelper/Start-HIDHelper.bat) | Double-click hidden-window launcher |
| **`scripts`** | [`build_app.sh`](../scripts/build_app.sh) | Release SwiftPM build, `.app` bundle assembly, `WindowsHelper` resource copy, Keychain certificate signing |
| | [`generate_icon.swift`](../scripts/generate_icon.swift) | Procedural Universal Control-style `.icns` generator |

---

## CH9329 Serial Protocol (`CH9329Protocol.swift`)

All packets transmitted between macOS and the CH9329 over UART use Mode 0 Protocol framing:

```text
┌────────┬────────┬───────────┬─────┬─────┬──────────────────┬─────┐
│ HEAD_1 │ HEAD_2 │   ADDR    │ CMD │ LEN │ DATA (0..64 B)   │ SUM │
│  0x57  │  0xAB  │   0x00    │  1B │  1B │   LEN bytes      │  1B │
└────────┴────────┴───────────┴─────┴─────┴──────────────────┴─────┘
```

`SUM = (HEAD_1 + HEAD_2 + ADDR + CMD + LEN + sum(DATA)) & 0xFF`.

| Command | Code | Data Len | Direction | Description |
| :--- | :--- | :--- | :--- | :--- |
| `CMD_GET_INFO` | `0x01` | `0` | Mac → Chip (`0x81` reply) | Reads chip firmware version, USB enumeration state, and keyboard LED lock bits |
| `CMD_SEND_KB_GENERAL_DATA` | `0x02` | `8` | Mac → Chip (`0x82` reply) | `[modifier_mask, 0x00, key1..key6]` standard 6KRO USB keyboard report |
| `CMD_SEND_MS_ABS_DATA` | `0x04` | `7` | Mac → Chip (`0x84` reply) | `[0x02, buttons, xLo, xHi, yLo, yHi, wheel]` 12-bit absolute coordinates (`0...4095`) |
| `CMD_SEND_MS_REL_DATA` | `0x05` | `5` | Mac → Chip (`0x85` reply) | `[0x01, buttons, dx, dy, wheel]` signed 8-bit (`-127...127`) relative mouse deltas |
| `CMD_SEND_MY_HID_DATA` | `0x06` | `0...64` | Mac → Chip (`0x86` reply) | Writes raw Custom HID Input Report bytes to Windows (`UsagePage 0xFF00`) |
| `CMD_READ_MY_HID_DATA` | `0x87` | `0...64` | Chip → Mac (unsolicited) | Pushes raw Custom HID Output Report bytes written by the Windows helper |
| `CMD_GET_PARA_CFG` | `0x08` | `0` | Mac → Chip (`0x88` reply) | Queries the 50-byte (`0x32`) chip parameter block |

### Chip Parameter Block (`0x88`, 50 Bytes)

`CH9329Protocol.parseParaCfgResponse(_:)` validates the 56-byte `0x88` response and inspects:
- **Byte `0` (`workMode = data[0] & 0x0F`):**
  - `0` → **Mode 0 (KB + Mouse + Custom HID)** (`supportsCustomHID == true`)
  - `1` → Mode 1 (Keyboard only)
  - `2` → Mode 2 (Keyboard + Mouse only, `supportsCustomHID == false`)
  - `3` → Mode 3 (Custom HID only, `supportsCustomHID == true`)
- **Byte `1` (`serialMode = data[1] & 0x0F`):** Protocol (`0`), ASCII (`1`), or Transparent (`2`).
- **Bytes `11..12` (`vid`) & `13..14` (`pid`):** Little-endian 16-bit USB Vendor/Product IDs (default `0x1A86:0xE129`).

---

## Wire-Rate Serial Pacing & Full-Duplex RX Loop

### Pace-Before-Dequeue Mouse Coalescing (`drainLoop`)
High-refresh pointing devices and Apple Trackpads emit `mouseMoved` events at 120+ Hz, whereas a `9600 bps` UART link carries roughly 70–85 packets/second. `CH9329Controller` prevents serial buffer bloat by coalescing rather than queueing:
1. Input callbacks update the latest target (`absX`/`absY` or accumulated `dx`/`dy`/`wheel`) under `NSLock` and signal `serialQueue` (`.userInteractive`).
2. Before dequeuing a continuous move, `drainLoop()` sleeps up to the wire time of the previous packet (`max(2 ms, (packetLen * 10 / baudrate) + 1 ms)`), waking in `<= 2 ms` slices whenever urgent keyboard or button state changes.
3. Only the **freshest** coalesced coordinate/delta is serialized and written.

### Continuous Full-Duplex RX Loop (`rxQueue`)
- After `connect()` completes its synchronous `CMD_GET_INFO` and `CMD_GET_PARA_CFG` probes, `startRXLoop()` runs on a dedicated `.utility` `rxQueue` calling `port.read(maxBytes: 256, timeoutMs: 100)`.
- Unlike TX-only implementations that call `tcflush(..., TCIFLUSH)` periodically, `drainLoop()` **never flushes RX**, ensuring incoming `0x87` Windows clipboard chunks are never dropped mid-packet while moving the mouse.
- `disconnect()` sets `rxRunning = false`, drains `serialQueue.sync`, waits for `rxQueue.sync` (`<= 100 ms` poll wakeup), and only then calls `port.close()`.

---

## `UC-HID` Custom HID Clipboard Protocol (`HIDClipboardProtocol.swift`)

To reliably pass variable-length UTF-8 text inside CH9329's 64-byte Custom HID reports (`0x06` / `0x87`), `UCHIDFrame` encapsulates every transfer with an 8-byte header and up to 56 bytes of payload (`<= 64` bytes total):

```text
┌──────┬──────┬──────┬───────┬────────────┬────────────┬────────────┬──────────┬─────────────────┐
│  0   │  1   │  2   │   3   │     4      │     5      │     6      │    7     │   8 .. 8+len    │
│ 0x55 │ 0x43 │ TYPE │ MSGID │ CHUNK_IDX  │ CHUNK_CNT  │ PAYLOADLEN │ CHECKSUM │ UTF-8 PAYLOAD   │
│ 'U'  │ 'C'  │  1B  │  1B   │    1B      │    1B      │  (0..56)   │    1B    │  (up to 56 B)   │
└──────┴──────┴──────┴───────┴────────────┴────────────┴────────────┴──────────┴─────────────────┘
```

- **Frame Types (`HIDFrameType`):**
  - `0x01` (`hello`): Announces presence + metadata (e.g. `"mac-1.7"` or `"win-2m-3840x1080"`).
  - `0x02` (`helloAck`): Confirms live 2-way link without needing manual configuration.
  - `0x10` (`clipChunk`): Carries one UTF-8 slice (capped at **12,000 bytes** on UTF-8 scalar boundaries so multi-byte Vietnamese/emoji sequences are never split mid-character).
  - `0x11` (`clipAck`): Confirms receipt of reassembled clipboard `msgId`.
  - `0x20` (`displayTopology`): Pushes normalized compact Windows monitor geometry (`"<vW>x<vH>|<x>,<y>,<w>,<h>,<isPrimary>;..."`) using separate reassembly buffers (`pendingTopo*`) so multi-monitor updates never interfere with clipboard transfers.
  - **Dead-Corner Clamping (`WindowsDisplayTopology.clampNormalizedPoint`):** On uneven dual-monitor Windows setups (e.g., `1080p + 1440p`), points falling inside empty corners of the bounding rectangle clamp cleanly onto the nearest physical monitor edge.
- **Padding & Noise Resilience:**
  - USB HID reports on CH9329 and Windows are fixed-size (64-byte report / 65-byte Windows buffer with leading Report ID `0x00`). `UCHIDFrame.decode(_:)` reads `payloadLen` bytes cleanly and ignores trailing zero padding.
  - `HIDSerialStreamParser` recovers across partial `read()` splits, ignores regular `0x81..0x88` ACKs and line noise, and reassembles chunks by `(msgId, chunkCount)`.
- **Pacing & Cancellation:**
  - Multi-chunk sends on Mac (`sendHIDClipboardText`) pace chunks (`75 ms` at `9600 bps`, `12 ms` at `115200 bps`) and check `typingCancelFlag` before every chunk so `⌃⌥Esc` or **Stop** cancels cleanly.
- **Echo Prevention:**
  - `ClipboardManager` stores `lastReceivedFromWindows` so Mac-side polling ignores clipboard writes arriving from Windows.
  - `BridgeApplication` on Windows stores `lastFromMac` before invoking `Clipboard.SetText`, ignoring the resulting `WM_CLIPBOARDUPDATE` event.

---

## Multi-Display Universal Control Geometry (`EdgeNavigator.swift`)

All coordinates operate in CoreGraphics top-left Y-down space (`CGDisplayBounds`).

1. **Snapping & Topology (`snapWindowsRect`):** Keeps the virtual `Windows` rectangle flush against any edge of any connected macOS display without interior overlap.
2. **Entry Crossing (`findEntryCrossing`):** Detects border crossings along shared horizontal/vertical segments (supporting `fullSideCrossing` across stepped multi-display setups and trackpad edge-clamped `dx == 0` arrivals when `instantTouch` is active), carrying overshoot distance into initial `(winX, winY)`.
3. **Return Crossing (`advanceWindowsCursorInLayout`):** Tracks normalized Windows cursor state `(winX, winY) ∈ [0, 1]²` in `universalAbsolute` mode. Crossing back over a Mac-facing edge warps the Mac cursor onto the matching display with an overshoot-proportional inset (`16...44 pt`) to prevent border bounce.

---

## macOS UX & Security Internals

- **Cursor Hiding (`MacCursorHider.swift`):** Captures the frontmost macOS app, parks the cursor near the entry edge, shows a borderless `6×6` transparent shield window at `.screenSaver` level, calls balanced `NSCursor.hide()`, and restores cursor + window focus on exit.
- **Input Source Switching (`InputSourceManager.swift`):** Captures the active Carbon `TISInputSource` ID on entry, selects an ASCII-capable layout (`ABC` / `US`) during Windows control, and restores the original IME on exit.
- **TCC Permission Stability (`scripts/build_app.sh`):** Ad-hoc code signing (`-`) changes the binary CDHash on every rebuild and invalidates macOS Accessibility approval. `build_app.sh` signs with an available Keychain certificate (`identifier "com.lamppkk.UniversalControlKVM" and certificate root = ...`), keeping Accessibility/Input Monitoring grants intact across updates.

---

## Windows User-Mode HID Helper Internals (`WindowsHelper/`)

`UniversalControlKVM-HIDHelper.ps1` compiles embedded C# at runtime via `Add-Type` (requiring only built-in PowerShell 5.1+ / .NET Framework — no Visual Studio or external packages):
1. **Single-Instance Guard:** Acquires `Local\UniversalControlKVM_HIDHelper` named `Mutex`.
2. **HID Discovery (`SetupAPI` + `hid.dll`):** Enumerates `GUID_DEVINTERFACE_HID`, checks `HidD_GetAttributes` for `VID 0x1A86` (`PID 0xE129` preferred, falling back to any matching vendor Custom HID collection), and filters `HidP_GetCaps` for `UsagePage >= 0xFF00` and `OutputReportByteLength >= 64`. Standard Keyboard/Mouse collections stay owned exclusively by Windows while Custom HID opens cleanly in user mode (`GENERIC_READ | GENERIC_WRITE | FILE_FLAG_OVERLAPPED`).
3. **Report ID Prefix Handling:** Prepends Report ID `0x00` on `WriteFile` (`OutputReportByteLength` bytes) and accepts reports with or without leading `0x00` on `ReadFile`.
4. **Clipboard Listener:** Subclasses `System.Windows.Forms.NativeWindow` with `AddClipboardFormatListener` (`WM_CLIPBOARDUPDATE = 0x031D`) and performs retry-guarded STA clipboard reads/writes (up to 4–5 retries with 20–25 ms backoff) to avoid transient `OpenClipboard` lock contention with other Windows apps.

---

## Unit Test Coverage (`UniversalControlKVMTestRunner`)

Run all 26 standalone tests via `swift run UniversalControlKVMTestRunner`:

| Group | Tests Included |
| :--- | :--- |
| **CH9329 Protocol & Config** | `testKeyboardPacketChecksumAndPadding`, `testKeyboardPacketTruncatesMoreThanSixKeys`, `testRelativeMousePacketNegativeDeltaClamping`, `testAbsoluteMousePacketScalingAndDirectClamping`, `testParseGetInfoResponseValidAndInvalid`, `testCustomHIDPacketEncoding`, `testParseParaCfgResponse` |
| **`UC-HID` Clipboard & Topology** | `testUCHIDClipboardFragmentationAndReassembly`, `testUCHIDHelloAndBadChecksumRejection`, `testWindowsTopologyEncodeDecodeAndMultiMonitorStream` |
| **Keymap & PowerShell Sync** | `testKeyMapBasics`, `testASCIIKeystrokeMapping`, `testIsPureASCII`, `testBuildWindowsSetClipboardCommandBase64` |
| **Scroll & Machine Profiles** | `testSeparateTrackpadAndMouseScrollDirection`, `testMachineProfilePersistenceAndRoundTrip` |
| **Display Geometry & Acceleration** | `testStackedTwoMacDisplaysWithWindowsBesideTopDisplay`, `testWindowsSpanningTwoStackedMacDisplaysAndSharedSeams`, `testPointerAccelerationCurve`, `testFastFlickCrossingAndOvershootCarryover`, `testInstantTouchWithClampedZeroDelta`, `testSteppedTwoMonitorsBothCrossAndReturn`, `testFullSideCrossingAcrossBothStackedMacMonitors`, `testSyncWithMacOSPointerSpeed`, `testUnevenDualMonitorDeadCornerClamping`, `testDualWindowsPresetCrossingAspectRatio` |
