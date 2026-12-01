import AppKit
import SwiftUI
import UniversalControlKVMCore

public struct PopoverView: View {
    @ObservedObject var state: AppState

    private let baudrates = [9600, 19200, 38400, 57600, 115200]

    public init(state: AppState) {
        self.state = state
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 11) {
                headerSection

                if !state.isEventTapActive {
                    permissionBanner
                }

                primaryModeButton

                machineProfileSection

                universalControlSection

                connectionSection

                controlsSection

                clipboardSection

                quickActionsSection

                footerSection
            }
            .padding(14)
        }
        .frame(width: 416, height: 640)
    }

    private var headerSection: some View {
        HStack(spacing: 10) {
            Image(systemName: state.isControllingWindows ? "desktopcomputer" : "keyboard")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(state.isControllingWindows ? Color.accentColor : Color.primary)

            VStack(alignment: .leading, spacing: 1) {
                Text("Universal Control KVM")
                    .font(.headline)
                Text("Seamless Hardware KM • No hotkey required")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            statusPill
        }
    }

    private var statusPill: some View {
        let label: String
        let color: Color

        if state.isControllingWindows {
            label = "Windows"
            color = .blue
        } else if state.isConnected {
            label = "Ready (Mac)"
            color = .green
        } else {
            label = "Disconnected"
            color = .secondary
        }

        return HStack(spacing: 5) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
            Text(label)
                .font(.caption.weight(.medium))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(color.opacity(0.14), in: Capsule())
    }

    private var permissionBanner: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Accessibility & Input Monitoring Required", systemImage: "exclamationmark.triangle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.orange)

            Text("macOS requires permission to capture global keyboard/mouse input. Enable Universal Control KVM in Settings, then click Relaunch if Tap stays OFF.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 5) {
                Button("Accessibility") {
                    state.openAccessibilitySettings()
                }
                .controlSize(.small)

                Button("Input") {
                    state.openInputMonitoringSettings()
                }
                .controlSize(.small)

                Button("Relaunch") {
                    state.relaunchApp()
                }
                .controlSize(.small)

                Spacer()

                Button("Recheck") {
                    state.recheckPermissions()
                }
                .controlSize(.small)
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(10)
        .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
    }

    @ViewBuilder
    private var primaryModeButton: some View {
        if state.universalControlEnabled && state.mouseMode == .universalAbsolute {
            if state.isConnected && state.isEventTapActive {
                HStack(spacing: 8) {
                    Image(systemName: state.isControllingWindows ? "desktopcomputer" : "cursorarrow.motionlines")
                        .foregroundStyle(state.isControllingWindows ? .blue : .green)

                    Text(state.isControllingWindows
                        ? "Controlling Windows — glide back to return to Mac"
                        : "Seamless mode active — glide across the cyan edge")
                        .font(.caption.weight(.medium))
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer()

                    Button(state.isControllingWindows ? "To Mac" : "Switch") {
                        state.toggleWindowsMode()
                    }
                    .controlSize(.small)
                }
                .padding(10)
                .background((state.isControllingWindows ? Color.blue : Color.green).opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
            } else if state.isConnected && !state.isEventTapActive {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text("Global input capture inactive — grant Accessibility permission")
                        .font(.caption)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button("Open Settings") {
                        state.openAccessibilitySettings()
                    }
                    .controlSize(.small)
                }
                .padding(10)
                .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
            } else {
                HStack(spacing: 8) {
                    Image(systemName: "cable.connector")
                        .foregroundStyle(.secondary)
                    Text("CH340 cable not connected — click Connect or Auto-Detect below")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(10)
                .background(Color.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
            }
        } else {
            Button {
                state.toggleWindowsMode()
            } label: {
                HStack {
                    Image(systemName: state.isControllingWindows ? "laptopcomputer" : "desktopcomputer")
                    Text(state.isControllingWindows
                        ? "Return to Mac (\(state.hotkeyPreset.label))"
                        : "Switch to Windows (\(state.hotkeyPreset.label))")
                        .fontWeight(.semibold)
                    Spacer()
                }
                .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .tint(state.isControllingWindows ? .orange : .accentColor)
            .disabled(!state.isConnected)
        }
    }

    private var machineProfileSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 6) {
                if state.isEditingProfileName {
                    HStack(spacing: 6) {
                        TextField("Machine name", text: $state.draftProfileName)
                            .textFieldStyle(.roundedBorder)
                            .onSubmit {
                                state.commitRenameActiveProfile()
                            }

                        Button("Save") {
                            state.commitRenameActiveProfile()
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)

                        Button("Cancel") {
                            state.cancelRenameActiveProfile()
                        }
                        .controlSize(.small)
                    }
                } else {
                    HStack(spacing: 6) {
                        Picker("", selection: $state.activeProfileID) {
                            ForEach(state.profiles) { profile in
                                Text(profile.name).tag(profile.id)
                            }
                        }
                        .labelsHidden()

                        Button {
                            state.addMachineProfile()
                        } label: {
                            Image(systemName: "plus")
                        }
                        .help("Add a new Windows machine profile")

                        Button {
                            state.beginRenameActiveProfile()
                        } label: {
                            Image(systemName: "pencil")
                        }
                        .help("Rename current machine profile")

                        Button {
                            state.deleteActiveProfile()
                        } label: {
                            Image(systemName: "trash")
                        }
                        .disabled(state.profiles.count <= 1)
                        .help("Delete current machine profile")
                    }
                    .controlSize(.small)
                }

                Text("Each machine saves its own screen layout, scroll directions, mouse & hotkey settings.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 2)
        } label: {
            Text("Machine Profile")
                .font(.caption.weight(.semibold))
        }
    }

    private var universalControlSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 8) {
                Toggle("Enable Screen-Edge Crossing (Universal Control)", isOn: $state.universalControlEnabled)
                    .font(.callout)

                if state.universalControlEnabled {
                    HStack {
                        Text("Drag Windows display next to Mac (\(state.macDisplays.count) displays):")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button {
                            state.refreshDisplays()
                        } label: {
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .font(.caption)
                        }
                        .buttonStyle(.borderless)
                        .help("Refresh macOS display layout")
                    }

                    DisplayArrangementView(
                        macDisplays: state.macDisplays,
                        windowsRect: state.windowsRect,
                        windowsTopology: state.effectiveWindowsTopology,
                        isAutoDetected: state.isWindowsTopologyAutoDetected,
                        fullSideCrossing: state.fullSideCrossing,
                        windowsResolution: $state.windowsResolution,
                        dragModel: state.arrangementDragModel,
                        onCommitWindowsRect: { state.updateWindowsRect($0) },
                        onSnapEdge: { state.snapWindows(to: $0) }
                    )

                    Toggle("Cross along entire outer edge (all Mac displays)", isOn: $state.fullSideCrossing)
                        .font(.caption)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text("Edge push barrier")
                                .font(.caption)
                            Spacer()
                            Text(state.edgePushThreshold <= 1 ? "Instant (Seamless)" : "\(Int(state.edgePushThreshold)) px")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: $state.edgePushThreshold, in: 0...120, step: 5)
                    }

                    Toggle("Show floating HUD on switch", isOn: $state.showModeHUD)
                        .font(.caption)
                }

                HStack {
                    Text("Mouse mode")
                        .font(.callout)
                    Spacer()
                    Picker("", selection: $state.mouseMode) {
                        ForEach(MouseTrackingMode.allCases) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 196)
                }
            }
            .padding(.vertical, 2)
        } label: {
            Text("Display Arrangement & Universal Control")
                .font(.caption.weight(.semibold))
        }
    }

    private var connectionSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Picker("Port", selection: $state.selectedPort) {
                        if state.availablePorts.isEmpty {
                            Text("No ports found").tag("")
                        } else {
                            ForEach(state.availablePorts, id: \.self) { port in
                                Text(port.replacingOccurrences(of: "/dev/", with: "")).tag(port)
                            }
                        }
                    }
                    .labelsHidden()
                    .disabled(state.isConnected || state.isProbing)

                    Button {
                        state.refreshPorts()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .help("Refresh serial ports")
                    .disabled(state.isConnected || state.isProbing)
                }

                HStack(spacing: 8) {
                    Picker("Baudrate", selection: $state.baudrate) {
                        ForEach(baudrates, id: \.self) { baud in
                            Text("\(baud) bps").tag(baud)
                        }
                    }
                    .frame(width: 120)
                    .labelsHidden()
                    .disabled(state.isConnected || state.isProbing)

                    if state.isConnected {
                        Button("Disconnect") {
                            state.disconnect()
                        }
                        .frame(maxWidth: .infinity)
                    } else {
                        Button("Connect") {
                            state.connect()
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(state.selectedPort.isEmpty || state.isProbing)
                        .frame(maxWidth: .infinity)
                    }

                    Button {
                        state.autoDetect()
                    } label: {
                        if state.isProbing {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Text("Auto-Detect")
                        }
                    }
                    .help("Probe CH340 port and 9600/115200 baudrates")
                    .disabled(state.isProbing)
                }

                Toggle("Auto-connect cable on launch", isOn: $state.autoConnect)
                    .font(.caption)

                if let status = state.statusMessage {
                    Text(status)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if let error = state.errorMessage {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.vertical, 2)
        } label: {
            Text("Hardware Connection")
                .font(.caption.weight(.semibold))
        }
    }

    private var controlsSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text("Toggle shortcut")
                        .font(.callout)
                    Spacer()
                    Picker("", selection: $state.hotkeyPreset) {
                        ForEach(HotkeyPreset.allCases) { preset in
                            Text(preset.label).tag(preset)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 110)
                }

                Toggle("Swap Command (⌘) ↔ Ctrl on Windows", isOn: $state.swapCmdCtrl)
                    .font(.callout)

                Toggle("Switch keyboard to English on Windows", isOn: $state.autoSwitchEnglishOnWindows)
                    .font(.callout)

                Toggle("Hide macOS cursor on Windows", isOn: $state.hideMacCursorOnWindows)
                    .font(.callout)

                Toggle("Invert Trackpad scroll (Natural Scroll)", isOn: $state.trackpadScrollInvert)
                    .font(.callout)

                Toggle("Invert Mouse wheel scroll", isOn: $state.mouseScrollInvert)
                    .font(.callout)

                Toggle("Sync pointer speed with macOS (1:1)", isOn: $state.syncMacMouseSpeed)
                    .font(.callout)

                if !state.syncMacMouseSpeed {
                    Toggle("Custom pointer acceleration", isOn: $state.pointerAcceleration)
                        .font(.callout)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text("Mouse speed")
                                .font(.callout)
                            Spacer()
                            Text(String(format: "%.1fx", state.mouseSpeed))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: $state.mouseSpeed, in: 0.5...5.0, step: 0.1)
                    }
                }
            }
            .padding(.vertical, 2)
        } label: {
            Text("Input & Controls")
                .font(.caption.weight(.semibold))
        }
    }

    private var clipboardSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(
                            state.isHIDHelperConnected
                                ? Color.green
                                : ((state.chipConfig?.supportsCustomHID == false) ? Color.orange : Color.secondary.opacity(0.6))
                        )
                        .frame(width: 7, height: 7)

                    if state.isHIDHelperConnected {
                        let extra = (state.hidHelperInfo?.isEmpty == false) ? " • \(state.hidHelperInfo!)" : ""
                        Text("2-Way CH9329 HID Bridge Active\(extra)")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.green)
                    } else if let cfg = state.chipConfig, !cfg.supportsCustomHID {
                        Text("\(cfg.modeLabel) — Custom HID disabled (1-Way fallback)")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    } else {
                        Text("Windows HID Helper not detected (1-Way fallback)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }

                Toggle(
                    state.isHIDHelperConnected
                        ? "Auto-sync Mac clipboard on edge crossing (HID)"
                        : "Smart Paste (auto-type Mac ASCII on Ctrl+V / ⌘V)",
                    isOn: $state.smartClipboardPaste
                )
                .font(.callout)

                HStack(spacing: 6) {
                    if state.clipboardPreview.isEmpty {
                        Text("Mac clipboard is empty")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text(state.clipboardPreview)
                            .font(.caption.monospaced())
                            .lineLimit(1)
                            .truncationMode(.tail)
                            .foregroundStyle(.primary)
                        Spacer(minLength: 4)
                        Text(state.clipboardIsASCII ? "ASCII" : "Unicode")
                            .font(.system(size: 10, weight: .semibold))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(state.clipboardIsASCII ? Color.green.opacity(0.18) : Color.blue.opacity(0.18))
                            )
                            .foregroundStyle(state.clipboardIsASCII ? Color.green : Color.blue)
                    }
                }

                HStack(spacing: 6) {
                    if state.isHIDHelperConnected {
                        Button("Send via HID") {
                            state.sendClipboardViaHID()
                        }
                        .disabled(!state.isConnected || state.clipboardPreview.isEmpty || state.isTypingClipboard)
                        .help("Push Mac clipboard (ASCII or Unicode) directly to Windows via CH9329 Custom HID")

                        Button("Ping") {
                            state.pingHIDHelper()
                        }
                        .disabled(!state.isConnected || state.isTypingClipboard)
                        .help("Check Windows HID Helper connection over CH9329")
                    } else {
                        Button("Type (⌃⌥V)") {
                            state.pasteClipboardToWindows()
                        }
                        .disabled(!state.isConnected || state.clipboardPreview.isEmpty || !state.clipboardIsASCII || state.isTypingClipboard)
                        .help("Type Mac ASCII clipboard directly into the active Windows field")

                        Button("Sync Unicode") {
                            state.syncUnicodeClipboardToWindows()
                        }
                        .disabled(!state.isConnected || state.clipboardPreview.isEmpty || state.isTypingClipboard)
                        .help("Push UTF-8 / Vietnamese text to Windows clipboard via Win+R PowerShell")

                        Button("Ping HID") {
                            state.pingHIDHelper()
                        }
                        .disabled(!state.isConnected || state.isTypingClipboard)
                        .help("Probe Windows HID Helper over CH9329 Custom HID")
                    }

                    if state.isTypingClipboard {
                        Spacer()
                        Button("Stop") {
                            state.stopClipboardTyping()
                        }
                        .tint(.red)
                    } else {
                        Spacer()
                        Button {
                            state.refreshClipboardPreview()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .help("Refresh Mac clipboard preview")
                    }
                }
                .controlSize(.small)

                HStack {
                    Button("Windows Helper (.ps1)") {
                        state.revealWindowsHelperInFinder()
                    }
                    .buttonStyle(.link)
                    .font(.caption)
                    .help("Reveal the 1-file user-mode Windows HID Helper script in Finder")
                    Spacer()
                }
            }
            .padding(.vertical, 2)
        } label: {
            Text("Clipboard Sync (CH9329 HID)")
                .font(.caption.weight(.semibold))
        }
    }

    private var quickActionsSection: some View {
        GroupBox {
            HStack(spacing: 6) {
                Button("Win + R") { state.sendWinR() }
                Button("Win + L") { state.sendWinL() }
                Button("Ctrl+Alt+Del") { state.sendCtrlAltDel() }
                Spacer()
                Button("Release Keys") { state.releaseAllKeys() }
            }
            .controlSize(.small)
            .disabled(!state.isConnected)
            .padding(.vertical, 2)
        } label: {
            Text("Windows Quick Actions")
                .font(.caption.weight(.semibold))
        }
    }

    private var footerSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Tap: \(state.isEventTapActive ? "ON" : "OFF") • AX: \(state.hasAccessibilityPermission ? "YES" : "NO") • Input: \(state.hasInputMonitoringPermission ? "YES" : "NO") • Cursor: \(state.debugCursorText)")
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(state.isEventTapActive ? Color.secondary : Color.orange)

            HStack {
                Text("v1.9.0 • Emergency return: ⌃⌥Esc")
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                Spacer()

                Button("Quit") {
                    NSApp.terminate(nil)
                }
                .controlSize(.small)
            }
        }
    }
}
