# Windows CH9329 HID Clipboard Helper

A single-file, **user-mode** Windows companion tray utility for **Universal Control KVM v1.9.0** that enables **2-way UTF-8 / Vietnamese clipboard synchronization** and **automatic multi-monitor topology detection** directly over your **CH340 + CH9329 USB cable**.

- **Zero Admin Rights / Zero `.sys` Kernel Driver:** Uses built-in Windows `hidclass.sys` via `SetupAPI` and `hid.dll`.
- **Per-Monitor DPI-Aware Display Sync:** Reads true physical pixel bounds across all connected Windows monitors (`Screen.AllScreens` + `SystemInformation.VirtualScreen`) and updates macOS live whenever displays change.
- **Zero LAN / Wi-Fi Required:** All data travels straight through the USB HID cable — works offline and behind strict corporate VPNs or firewalls.
- **No Compilation Required:** Pure PowerShell 5.1+ with built-in .NET WinForms & C# P/Invoke.

---

## Quick Start

1. From the **Universal Control KVM** menu bar popover on macOS, click **Windows Helper (.ps1)** to reveal the bundled files (or copy the `WindowsHelper/` folder from this repository).
2. Copy both files to a folder on your Windows PC (for example, `C:\Tools\UniversalControlKVM\`):
   - `UniversalControlKVM-HIDHelper.ps1`
   - `Start-HIDHelper.bat`
3. Double-click **`Start-HIDHelper.bat`**.
4. A tray icon appears in the Windows taskbar notification area:
   - Right-click the tray icon to inspect connection state (`2-Way CH9329 HID Connected`), **Ping Mac over CH9329 HID**, **Reconnect HID Device**, or **Exit**.

---

## Command-Line Options

You can also launch the script directly from PowerShell with optional flags:

```powershell
# Default VID 0x1A86, PID 0xE129
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\UniversalControlKVM-HIDHelper.ps1

# Show console diagnostics while testing
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\UniversalControlKVM-HIDHelper.ps1 -VerboseLog

# Match a CH9329 configured with custom USB VID/PID
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\UniversalControlKVM-HIDHelper.ps1 -Vid 0x1234 -Pid 0x5678
```

---

## Optional: Auto-Start on Windows Login

1. Press `Win + R`, type `shell:startup`, and press **Enter**.
2. Create a shortcut pointing to `Start-HIDHelper.bat` (or copy `Start-HIDHelper.bat` / a shortcut to it into the Startup folder).

---

## Security & Privacy Notes

- **Local USB Hardware Only:** Opens no TCP/UDP ports, makes no internet requests, and never binds to any network adapter.
- **Plain-Text Auditable Source:** `UniversalControlKVM-HIDHelper.ps1` contains 100% readable PowerShell and C# source code licensed under GPL-3.0.
- **Text Clipboard Scope:** Transfers UTF-8 text up to **12,000 bytes** per copy and suppresses echo loops automatically.

---

## Troubleshooting

| Symptom | Cause & Fix |
| :--- | :--- |
| Tray shows `Waiting for CH9329 Custom HID (Mode 0)` | The **CH9329 end** of the cable is either not plugged into Windows or the chip is configured in **Mode 2** (Keyboard+Mouse only) instead of **Mode 0** (Keyboard+Mouse+Custom HID). Check the status line inside **Clipboard Sync** on macOS. |
| PowerShell blocks running `.ps1` directly | Use `Start-HIDHelper.bat` (which passes `-ExecutionPolicy Bypass`), or run `Unblock-File .\UniversalControlKVM-HIDHelper.ps1`. |
| Helper shows `CH9329 Custom HID open (waiting Mac)` | Right-click the tray icon and choose **Ping Mac over CH9329 HID**, or make sure **Universal Control KVM** on macOS is connected to the CH340 port. |
