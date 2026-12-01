import Foundation

public struct CH9329ChipInfo: Equatable {
    public let versionRaw: UInt8
    public let versionString: String
    public let usbConnected: Bool
    public let numLock: Bool
    public let capsLock: Bool
    public let scrollLock: Bool

    public init(
        versionRaw: UInt8,
        versionString: String,
        usbConnected: Bool,
        numLock: Bool,
        capsLock: Bool,
        scrollLock: Bool
    ) {
        self.versionRaw = versionRaw
        self.versionString = versionString
        self.usbConnected = usbConnected
        self.numLock = numLock
        self.capsLock = capsLock
        self.scrollLock = scrollLock
    }
}

public struct CH9329ChipConfig: Equatable {
    public let workMode: UInt8
    public let serialMode: UInt8
    public let vid: UInt16
    public let pid: UInt16

    public var supportsCustomHID: Bool {
        workMode == 0 || workMode == 3
    }

    public var modeLabel: String {
        switch workMode {
        case 0: return "Mode 0 (KB+Mouse+Custom HID)"
        case 1: return "Mode 1 (Keyboard)"
        case 2: return "Mode 2 (KB+Mouse)"
        case 3: return "Mode 3 (Custom HID)"
        default: return "Mode \(workMode)"
        }
    }

    public init(workMode: UInt8, serialMode: UInt8, vid: UInt16, pid: UInt16) {
        self.workMode = workMode
        self.serialMode = serialMode
        self.vid = vid
        self.pid = pid
    }
}

public enum CH9329Protocol {
    public static let head1: UInt8 = 0x57
    public static let head2: UInt8 = 0xAB
    public static let cmdGetInfo: UInt8 = 0x01
    public static let cmdSendKeyboard: UInt8 = 0x02
    public static let cmdSendMouseAbs: UInt8 = 0x04
    public static let cmdSendMouseRel: UInt8 = 0x05
    public static let cmdSendCustomHID: UInt8 = 0x06
    public static let cmdReadCustomHID: UInt8 = 0x87
    public static let cmdGetParaCfg: UInt8 = 0x08

    public static func buildPacket(cmd: UInt8, data: [UInt8], addr: UInt8 = 0x00) -> [UInt8] {
        var packet: [UInt8] = [head1, head2, addr, cmd, UInt8(data.count)]
        packet.append(contentsOf: data)
        let checksum = UInt8(packet.reduce(0) { ($0 + Int($1)) & 0xFF })
        packet.append(checksum)
        return packet
    }

    public static func getInfoPacket(addr: UInt8 = 0x00) -> [UInt8] {
        buildPacket(cmd: cmdGetInfo, data: [], addr: addr)
    }

    public static func customHIDPacket(payload: [UInt8], addr: UInt8 = 0x00) -> [UInt8] {
        let trimmed = payload.count > 64 ? Array(payload.prefix(64)) : payload
        return buildPacket(cmd: cmdSendCustomHID, data: trimmed, addr: addr)
    }

    public static func getParaCfgPacket(addr: UInt8 = 0x00) -> [UInt8] {
        buildPacket(cmd: cmdGetParaCfg, data: [], addr: addr)
    }

    public static func keyboardPacket(modifier: UInt8, keys: [UInt8], addr: UInt8 = 0x00) -> [UInt8] {
        var padded = [UInt8](repeating: 0x00, count: 6)
        for i in 0..<min(6, keys.count) {
            padded[i] = keys[i]
        }
        return buildPacket(cmd: cmdSendKeyboard, data: [modifier, 0x00] + padded, addr: addr)
    }

    public static func relativeMousePacket(
        buttons: UInt8,
        dx: Int,
        dy: Int,
        wheel: Int,
        addr: UInt8 = 0x00
    ) -> [UInt8] {
        let data: [UInt8] = [
            0x01,
            buttons,
            signedByte(dx),
            signedByte(dy),
            signedByte(wheel)
        ]
        return buildPacket(cmd: cmdSendMouseRel, data: data, addr: addr)
    }

    public static func absoluteMousePacket(
        buttons: UInt8,
        absX: Int,
        absY: Int,
        wheel: Int,
        addr: UInt8 = 0x00
    ) -> [UInt8] {
        let clampedX = max(0, min(4095, absX))
        let clampedY = max(0, min(4095, absY))
        let data: [UInt8] = [
            0x02,
            buttons,
            UInt8(clampedX & 0xFF),
            UInt8((clampedX >> 8) & 0xFF),
            UInt8(clampedY & 0xFF),
            UInt8((clampedY >> 8) & 0xFF),
            signedByte(wheel)
        ]
        return buildPacket(cmd: cmdSendMouseAbs, data: data, addr: addr)
    }

    public static func absoluteMousePacket(
        buttons: UInt8,
        x: Int,
        y: Int,
        screenW: Int,
        screenH: Int,
        wheel: Int,
        addr: UInt8 = 0x00
    ) -> [UInt8] {
        let safeW = max(1, screenW)
        let safeH = max(1, screenH)
        let absX = max(0, min(4095, (x * 4096) / safeW))
        let absY = max(0, min(4095, (y * 4096) / safeH))
        return absoluteMousePacket(buttons: buttons, absX: absX, absY: absY, wheel: wheel, addr: addr)
    }

    public static func parseGetInfoResponse(_ bytes: [UInt8]) -> CH9329ChipInfo? {
        guard bytes.count >= 14 else { return nil }

        for i in 0...(bytes.count - 14) {
            guard bytes[i] == head1,
                  bytes[i + 1] == head2,
                  bytes[i + 3] == 0x81,
                  bytes[i + 4] == 0x08
            else {
                continue
            }

            let slice = bytes[i..<(i + 13)]
            let expectedChecksum = UInt8(slice.reduce(0) { ($0 + Int($1)) & 0xFF })
            guard bytes[i + 13] == expectedChecksum else {
                continue
            }

            let version = bytes[i + 5]
            let usbStatus = bytes[i + 6]
            let ledStatus = bytes[i + 7]

            let versionText: String
            if version >= 0x30 {
                let minor = version - 0x30
                versionText = "V1.\(minor)"
            } else {
                versionText = String(format: "0x%02X", version)
            }

            return CH9329ChipInfo(
                versionRaw: version,
                versionString: versionText,
                usbConnected: usbStatus == 0x01,
                numLock: (ledStatus & 0x01) != 0,
                capsLock: (ledStatus & 0x02) != 0,
                scrollLock: (ledStatus & 0x04) != 0
            )
        }

        return nil
    }

    public static func parseParaCfgResponse(_ bytes: [UInt8]) -> CH9329ChipConfig? {
        guard bytes.count >= 56 else { return nil }

        for i in 0...(bytes.count - 56) {
            guard bytes[i] == head1,
                  bytes[i + 1] == head2,
                  bytes[i + 3] == 0x88,
                  bytes[i + 4] == 0x32
            else {
                continue
            }

            let slice = bytes[i..<(i + 55)]
            let expectedChecksum = UInt8(slice.reduce(0) { ($0 + Int($1)) & 0xFF })
            guard bytes[i + 55] == expectedChecksum else {
                continue
            }

            let dataStart = i + 5
            let workMode = bytes[dataStart] & 0x0F
            let serialMode = bytes[dataStart + 1] & 0x0F
            let vid = UInt16(bytes[dataStart + 11]) | (UInt16(bytes[dataStart + 12]) << 8)
            let pid = UInt16(bytes[dataStart + 13]) | (UInt16(bytes[dataStart + 14]) << 8)
            return CH9329ChipConfig(workMode: workMode, serialMode: serialMode, vid: vid, pid: pid)
        }

        return nil
    }

    private static func signedByte(_ value: Int) -> UInt8 {
        let clamped = max(-127, min(127, value))
        return UInt8(bitPattern: Int8(clamped))
    }
}

public final class CH9329Controller {
    private let port = SerialPort()
    private let lock = NSLock()
    private let serialQueue = DispatchQueue(label: "com.lamppkk.UniversalControlKVM.serial", qos: .userInteractive)
    private let rxQueue = DispatchQueue(label: "com.lamppkk.UniversalControlKVM.rx", qos: .utility)

    private var modifiers: UInt8 = 0x00
    private var pressedKeys: [UInt8] = []
    private var kbDirty = false

    private var buttons: UInt8 = 0x00
    private var dx: Double = 0.0
    private var dy: Double = 0.0
    private var wheel: Int = 0
    private var msDirty = false

    private var _mouseMode: MouseTrackingMode = .universalAbsolute
    private var absX: Int = 2048
    private var absY: Int = 2048
    private var absWheel: Int = 0
    private var absDirty = false

    private var activeBaudrate: Int = 9600
    private var buttonsChanged = false
    private var lastMouseWriteTime: TimeInterval = 0
    private var writeCounter: Int = 0

    private var isScheduled = false
    private var connected = false
    private var rxRunning = false
    private var _isTyping = false
    private var typingCancelFlag = false
    private var nextHIDMsgId: UInt8 = 1
    private var streamParser = HIDSerialStreamParser()

    public private(set) var chipConfig: CH9329ChipConfig?

    public var isTyping: Bool {
        lock.lock()
        defer { lock.unlock() }
        return _isTyping
    }

    public var mouseMode: MouseTrackingMode {
        get {
            lock.lock()
            defer { lock.unlock() }
            return _mouseMode
        }
        set {
            lock.lock()
            _mouseMode = newValue
            lock.unlock()
        }
    }

    public var isPortNodePresent: Bool {
        lock.lock()
        defer { lock.unlock() }
        return connected && port.isDeviceNodePresent()
    }

    public var onWriteError: ((Error) -> Void)?
    public var onDisconnected: ((String) -> Void)?
    public var onTypingStateChanged: ((Bool) -> Void)?
    public var onHIDHelperDetected: ((String) -> Void)?
    public var onHIDClipboardReceived: ((String) -> Void)?
    public var onHIDDisplayTopologyReceived: ((WindowsDisplayTopology) -> Void)?

    public init() {}

    public func connect(port path: String, baudrate: Int) throws -> CH9329ChipInfo? {
        disconnect()
        try port.open(path: path, baudrate: baudrate)

        lock.lock()
        connected = true
        _isTyping = false
        typingCancelFlag = false
        activeBaudrate = max(9600, baudrate)
        buttonsChanged = false
        lastMouseWriteTime = 0
        writeCounter = 0
        modifiers = 0
        pressedKeys.removeAll()
        kbDirty = false
        buttons = 0
        dx = 0
        dy = 0
        wheel = 0
        msDirty = false
        absWheel = 0
        absDirty = false
        lock.unlock()

        try port.write(CH9329Protocol.getInfoPacket())
        let response = port.read(maxBytes: 32, timeoutMs: 180)
        let info = CH9329Protocol.parseGetInfoResponse(response)

        try? port.write(CH9329Protocol.getParaCfgPacket())
        let cfgBytes = port.read(maxBytes: 80, timeoutMs: 180)
        let parsedCfg = CH9329Protocol.parseParaCfgResponse(cfgBytes)

        lock.lock()
        chipConfig = parsedCfg
        streamParser = HIDSerialStreamParser()
        rxRunning = true
        lock.unlock()

        startRXLoop()
        return info
    }

    public static func probe(
        port path: String,
        baudrates: [Int] = [9600, 115200]
    ) -> (baudrate: Int, info: CH9329ChipInfo)? {
        for baud in baudrates {
            let tempPort = SerialPort()
            do {
                try tempPort.open(path: path, baudrate: baud)
                try tempPort.write(CH9329Protocol.getInfoPacket())
                let response = tempPort.read(maxBytes: 32, timeoutMs: 200)
                tempPort.close()
                if let info = CH9329Protocol.parseGetInfoResponse(response) {
                    return (baud, info)
                }
            } catch {
                tempPort.close()
            }
        }
        return nil
    }

    public func disconnect() {
        cancelTyping()

        lock.lock()
        let wasConnected = connected
        let wasPortOpen = port.isOpen
        rxRunning = false
        lock.unlock()

        if wasConnected {
            releaseAll()
            serialQueue.sync {
                self.flushPending()
                usleep(25_000)
            }
        } else if wasPortOpen {
            serialQueue.sync {}
        }
        if wasPortOpen {
            rxQueue.sync {}
        }

        lock.lock()
        connected = false
        chipConfig = nil
        _isTyping = false
        typingCancelFlag = false
        modifiers = 0
        pressedKeys.removeAll()
        kbDirty = false
        buttons = 0
        dx = 0
        dy = 0
        wheel = 0
        msDirty = false
        absWheel = 0
        absDirty = false
        lock.unlock()

        port.close()
    }

    public func setModifiers(_ mod: UInt8) {
        lock.lock()
        guard connected else { lock.unlock(); return }
        if mod != modifiers {
            modifiers = mod
            kbDirty = true
            scheduleDrainLocked()
        }
        lock.unlock()
    }

    public func keyDown(_ hid: UInt8, modifiers mod: UInt8? = nil) {
        lock.lock()
        guard connected else { lock.unlock(); return }
        if let mod = mod, mod != modifiers {
            modifiers = mod
            kbDirty = true
        }
        if !pressedKeys.contains(hid) {
            pressedKeys.append(hid)
            kbDirty = true
        }
        if kbDirty {
            scheduleDrainLocked()
        }
        lock.unlock()
    }

    public func keyUp(_ hid: UInt8, modifiers mod: UInt8? = nil) {
        lock.lock()
        guard connected else { lock.unlock(); return }
        if let mod = mod, mod != modifiers {
            modifiers = mod
            kbDirty = true
        }
        if let idx = pressedKeys.firstIndex(of: hid) {
            pressedKeys.remove(at: idx)
            kbDirty = true
        }
        if kbDirty {
            scheduleDrainLocked()
        }
        lock.unlock()
    }

    public func tapKey(_ hid: UInt8, modifier: UInt8 = 0x00, holdMs: Int = 40) {
        lock.lock()
        guard connected else { lock.unlock(); return }
        lock.unlock()

        serialQueue.async { [weak self] in
            guard let self = self else { return }
            let downPkt = CH9329Protocol.keyboardPacket(modifier: modifier, keys: [hid])
            let upPkt = CH9329Protocol.keyboardPacket(modifier: 0x00, keys: [])
            do {
                try self.port.write(downPkt)
                usleep(useconds_t(max(5, holdMs) * 1000))
                try self.port.write(upPkt)
            } catch {
                self.handleWriteFailure(error)
            }
        }
    }

    public func mouseMove(dx deltaX: Double, dy deltaY: Double) {
        lock.lock()
        guard connected else { lock.unlock(); return }
        dx += deltaX
        dy += deltaY
        if Int(dx) != 0 || Int(dy) != 0 {
            scheduleDrainLocked()
        }
        lock.unlock()
    }

    public func mouseMoveAbsolute(normX: Double, normY: Double) {
        lock.lock()
        guard connected else { lock.unlock(); return }
        let clampedX = max(0.0, min(1.0, normX))
        let clampedY = max(0.0, min(1.0, normY))
        absX = max(0, min(4095, Int((clampedX * 4095.0).rounded())))
        absY = max(0, min(4095, Int((clampedY * 4095.0).rounded())))
        absDirty = true
        scheduleDrainLocked()
        lock.unlock()
    }

    public func mouseButton(mask: UInt8, pressed: Bool) {
        lock.lock()
        guard connected else { lock.unlock(); return }
        let updated = pressed ? (buttons | mask) : (buttons & ~mask)
        if updated != buttons {
            buttons = updated
            buttonsChanged = true
            if _mouseMode == .universalAbsolute {
                absDirty = true
            } else {
                msDirty = true
            }
            scheduleDrainLocked()
        }
        lock.unlock()
    }

    public func mouseScroll(delta: Int) {
        guard delta != 0 else { return }
        lock.lock()
        guard connected else { lock.unlock(); return }
        if _mouseMode == .universalAbsolute {
            absWheel += delta
            absDirty = true
        } else {
            wheel += delta
        }
        scheduleDrainLocked()
        lock.unlock()
    }

    public func releaseAll() {
        lock.lock()
        guard connected else { lock.unlock(); return }
        modifiers = 0x00
        pressedKeys.removeAll()
        buttons = 0x00
        buttonsChanged = true
        dx = 0.0
        dy = 0.0
        wheel = 0
        absWheel = 0
        kbDirty = true
        if _mouseMode == .universalAbsolute {
            absDirty = true
        } else {
            msDirty = true
        }
        scheduleDrainLocked()
        lock.unlock()
    }

    public func sendWinR() {
        tapKey(0x15, modifier: 0x08, holdMs: 50)
    }

    public func sendWinL() {
        tapKey(0x0F, modifier: 0x08, holdMs: 50)
    }

    public func sendCtrlAltDel() {
        tapKey(0x4C, modifier: 0x01 | 0x04, holdMs: 60)
    }

    /// Cancels an active clipboard typing or Unicode sync operation.
    public func cancelTyping() {
        lock.lock()
        typingCancelFlag = true
        lock.unlock()
    }

    /// Types printable ASCII text (plus Tab and Enter) to Windows as USB HID keystrokes.
    /// Runs asynchronously on `serialQueue` and reports `(completedWithoutCancel, typedCount, totalCount)`.
    public func typeText(_ text: String, onComplete: ((Bool, Int, Int) -> Void)? = nil) {
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
        let keystrokes = normalized.compactMap { KeyMap.hidKeystroke(for: $0) }
        guard !keystrokes.isEmpty else {
            onComplete?(true, 0, 0)
            return
        }

        lock.lock()
        guard connected, !_isTyping else {
            lock.unlock()
            onComplete?(false, 0, keystrokes.count)
            return
        }
        _isTyping = true
        typingCancelFlag = false
        modifiers = 0
        pressedKeys.removeAll()
        kbDirty = false
        let baud = activeBaudrate
        lock.unlock()

        onTypingStateChanged?(true)

        serialQueue.async { [weak self] in
            guard let self = self else { return }
            let (completed, typed) = self.writeKeystrokesSync(keystrokes, baudrate: baud)
            self.finishTypingState()
            onComplete?(completed, typed, keystrokes.count)
        }
    }

    /// Pushes arbitrary UTF-8 text (Vietnamese, emoji, symbols) into the real Windows clipboard
    /// by invoking `Win+R` and executing a Base64-encoded PowerShell `Set-Clipboard` command.
    public func syncUnicodeClipboardToWindows(_ text: String, onComplete: ((Bool) -> Void)? = nil) {
        guard !text.isEmpty else {
            onComplete?(false)
            return
        }
        let command = KeyMap.buildWindowsSetClipboardCommand(for: text) + "\n"
        let keystrokes = command.compactMap { KeyMap.hidKeystroke(for: $0) }
        guard !keystrokes.isEmpty else {
            onComplete?(false)
            return
        }

        lock.lock()
        guard connected, !_isTyping else {
            lock.unlock()
            onComplete?(false)
            return
        }
        _isTyping = true
        typingCancelFlag = false
        modifiers = 0
        pressedKeys.removeAll()
        kbDirty = false
        let baud = activeBaudrate
        lock.unlock()

        onTypingStateChanged?(true)

        serialQueue.async { [weak self] in
            guard let self = self else { return }
            defer { self.finishTypingState() }

            do {
                let clearPkt = CH9329Protocol.keyboardPacket(modifier: 0x00, keys: [])
                try self.port.write(clearPkt)
                usleep(20_000)

                // Open Windows Run dialog (Win + R)
                try self.port.write(CH9329Protocol.keyboardPacket(modifier: 0x08, keys: [0x15]))
                usleep(50_000)
                try self.port.write(clearPkt)

                // Wait ~420ms in short slices so Ctrl+Opt+Esc cancels immediately if pressed
                for _ in 0..<11 {
                    if self.shouldAbortTyping() {
                        onComplete?(false)
                        return
                    }
                    usleep(38_000)
                }

                // Ensure any pre-filled Run text is selected before typing
                try self.port.write(CH9329Protocol.keyboardPacket(modifier: 0x01, keys: [0x04])) // Ctrl+A
                usleep(30_000)
                try self.port.write(clearPkt)
                usleep(30_000)
            } catch {
                self.handleWriteFailure(error)
                onComplete?(false)
                return
            }

            let (completed, _) = self.writeKeystrokesSync(keystrokes, baudrate: baud)
            onComplete?(completed)
        }
    }

    private func shouldAbortTyping() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return typingCancelFlag || !connected
    }

    private func finishTypingState() {
        lock.lock()
        _isTyping = false
        typingCancelFlag = false
        lock.unlock()
        onTypingStateChanged?(false)
    }

    private func writeKeystrokesSync(_ keystrokes: [KeyMap.HIDKeystroke], baudrate: Int) -> (Bool, Int) {
        let holdUs: useconds_t = (baudrate >= 115200) ? 5_000 : 16_000
        let gapUs: useconds_t = (baudrate >= 115200) ? 7_000 : 18_000
        let clearPkt = CH9329Protocol.keyboardPacket(modifier: 0x00, keys: [])

        do {
            try port.write(clearPkt)
            usleep(15_000)
        } catch {
            handleWriteFailure(error)
            return (false, 0)
        }

        var typed = 0
        for stroke in keystrokes {
            if shouldAbortTyping() {
                try? port.write(clearPkt)
                return (false, typed)
            }
            let downPkt = CH9329Protocol.keyboardPacket(modifier: stroke.modifier, keys: [stroke.keycode])
            do {
                try port.write(downPkt)
                usleep(holdUs)
                try port.write(clearPkt)
                usleep(gapUs)
                typed += 1
            } catch {
                try? port.write(clearPkt)
                handleWriteFailure(error)
                return (false, typed)
            }
        }
        return (true, typed)
    }

    public func sendHIDHello(ack: Bool = false) {
        lock.lock()
        guard connected else { lock.unlock(); return }
        lock.unlock()

        let frame = HIDClipboardCodec.encodeHello(ack: ack)
        let packet = CH9329Protocol.customHIDPacket(payload: frame.encode())
        serialQueue.async { [weak self] in
            guard let self = self else { return }
            do {
                try self.port.write(packet)
            } catch {
                self.handleWriteFailure(error)
            }
        }
    }

    private func sendHIDClipboardAck(msgId: UInt8) {
        lock.lock()
        guard connected else { lock.unlock(); return }
        lock.unlock()

        let frame = UCHIDFrame(type: .clipAck, msgId: msgId)
        let packet = CH9329Protocol.customHIDPacket(payload: frame.encode())
        serialQueue.async { [weak self] in
            try? self?.port.write(packet)
        }
    }

    public func sendHIDClipboardText(_ text: String, onComplete: ((Bool, Int) -> Void)? = nil) {
        guard !text.isEmpty else {
            onComplete?(false, 0)
            return
        }

        lock.lock()
        guard connected, !_isTyping else {
            lock.unlock()
            onComplete?(false, 0)
            return
        }
        let msgId = nextHIDMsgId
        nextHIDMsgId = (nextHIDMsgId == 255) ? 1 : (nextHIDMsgId &+ 1)
        let frames = HIDClipboardCodec.encodeText(text, msgId: msgId)
        let totalBytes = frames.reduce(0) { $0 + $1.payload.count }
        _isTyping = true
        typingCancelFlag = false
        let baud = activeBaudrate
        lock.unlock()

        onTypingStateChanged?(true)

        serialQueue.async { [weak self] in
            guard let self = self else { return }
            defer { self.finishTypingState() }

            let pacingUs: useconds_t = (baud >= 115200) ? 12_000 : 75_000
            for (idx, frame) in frames.enumerated() {
                if self.shouldAbortTyping() {
                    onComplete?(false, 0)
                    return
                }
                let packet = CH9329Protocol.customHIDPacket(payload: frame.encode())
                do {
                    try self.port.write(packet)
                } catch {
                    self.handleWriteFailure(error)
                    onComplete?(false, 0)
                    return
                }
                if idx + 1 < frames.count {
                    usleep(pacingUs)
                }
            }
            onComplete?(true, totalBytes)
        }
    }

    private func triggerHardwareDisconnect(reason: String) {
        lock.lock()
        guard connected else {
            lock.unlock()
            return
        }
        let wasTyping = _isTyping
        connected = false
        rxRunning = false
        _isTyping = false
        typingCancelFlag = true
        isScheduled = false
        lock.unlock()

        if wasTyping {
            onTypingStateChanged?(false)
        }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            self?.onDisconnected?(reason)
        }
    }

    private func handleWriteFailure(_ error: Error) {
        if case SerialPortError.writeFailed(let code) = error,
           SerialPort.isFatalDisconnectErrno(code) {
            triggerHardwareDisconnect(reason: "USB cable disconnected (errno \(code))")
        } else {
            onWriteError?(error)
        }
    }

    private func startRXLoop() {
        rxQueue.async { [weak self] in
            guard let self = self else { return }
            var idleTicks = 0
            while true {
                self.lock.lock()
                let shouldRun = self.connected && self.rxRunning
                self.lock.unlock()
                if !shouldRun { break }

                switch self.port.readEvent(maxBytes: 256, timeoutMs: 100) {
                case .disconnected(let code):
                    self.triggerHardwareDisconnect(reason: "USB cable unplugged (errno \(code))")
                    return

                case .timeout:
                    idleTicks += 1
                    if idleTicks >= 8 {
                        idleTicks = 0
                        if !self.port.isDeviceNodePresent() {
                            self.triggerHardwareDisconnect(reason: "USB cable unplugged")
                            return
                        }
                    }

                case .data(let chunk):
                    idleTicks = 0
                    self.lock.lock()
                    let events = self.streamParser.feed(chunk)
                    let completedMsgId = self.streamParser.lastCompletedMsgId
                    self.lock.unlock()

                    for event in events {
                        switch event {
                        case .hello(let info):
                            self.sendHIDHello(ack: true)
                            self.onHIDHelperDetected?(info)
                        case .helloAck(let info):
                            self.onHIDHelperDetected?(info)
                        case .clipboardText(let text):
                            self.sendHIDClipboardAck(msgId: completedMsgId)
                            self.onHIDClipboardReceived?(text)
                        case .displayTopology(let topo):
                            self.onHIDDisplayTopologyReceived?(topo)
                        case .clipboardAck:
                            break
                        }
                    }
                }
            }
        }
    }

    private func scheduleDrainLocked() {
        guard !isScheduled else { return }
        isScheduled = true
        serialQueue.async { [weak self] in
            self?.drainLoop()
        }
    }

    private func peekPendingState() -> (connected: Bool, hasUrgent: Bool, hasMouse: Bool, packetLen: Int, baud: Int) {
        lock.lock()
        defer { lock.unlock() }
        guard connected else {
            isScheduled = false
            return (false, false, false, 13, activeBaudrate)
        }
        let hasUrgent = kbDirty || buttonsChanged
        let hasMouse = absDirty || absWheel != 0 || msDirty || Int(dx) != 0 || Int(dy) != 0 || wheel != 0
        if !hasUrgent && !hasMouse {
            isScheduled = false
        }
        let packetLen = (_mouseMode == .universalAbsolute) ? 13 : 11
        return (true, hasUrgent, hasMouse, packetLen, activeBaudrate)
    }

    private func drainLoop() {
        while true {
            let state = peekPendingState()
            guard state.connected, state.hasUrgent || state.hasMouse else {
                break
            }

            if !state.hasUrgent && state.hasMouse {
                let wireInterval = max(0.002, (Double(state.packetLen * 10) / Double(max(9600, state.baud))) + 0.001)
                while true {
                    let now = ProcessInfo.processInfo.systemUptime
                    let remaining = wireInterval - (now - lastMouseWriteTime)
                    if remaining <= 0.0005 {
                        break
                    }
                    usleep(useconds_t(min(remaining, 0.002) * 1_000_000))
                    let check = peekPendingState()
                    if !check.connected || check.hasUrgent {
                        break
                    }
                }
            }

            let (kbPacket, msPacket, _, _, hasMore) = dequeueNextPackets(includeMouse: true)
            if let kbPacket = kbPacket {
                do {
                    try port.write(kbPacket)
                } catch {
                    handleWriteFailure(error)
                }
            }
            if let msPacket = msPacket {
                do {
                    try port.write(msPacket)
                    lastMouseWriteTime = ProcessInfo.processInfo.systemUptime
                } catch {
                    handleWriteFailure(error)
                }
            }

            if !hasMore && !hasPendingWork() {
                break
            }
        }
    }

    private func flushPending() {
        drainLoop()
    }

    private func hasPendingWork() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard connected else { return false }
        let more = kbDirty || absDirty || absWheel != 0 || msDirty || Int(dx) != 0 || Int(dy) != 0 || wheel != 0
        if !more {
            isScheduled = false
        }
        return more
    }

    private func dequeueNextPackets(includeMouse: Bool) -> ([UInt8]?, [UInt8]?, Bool, Int, Bool) {
        lock.lock()
        defer { lock.unlock() }

        guard connected else {
            isScheduled = false
            return (nil, nil, false, activeBaudrate, false)
        }

        var kbPacket: [UInt8]?
        var msPacket: [UInt8]?
        var urgent = false

        if kbDirty {
            kbPacket = CH9329Protocol.keyboardPacket(modifier: modifiers, keys: pressedKeys)
            kbDirty = false
        }

        if includeMouse {
            let stepW = max(-127, min(127, absWheel))
            if _mouseMode == .universalAbsolute && (absDirty || stepW != 0) {
                absWheel -= stepW
                absDirty = false
                urgent = buttonsChanged
                buttonsChanged = false
                msPacket = CH9329Protocol.absoluteMousePacket(
                    buttons: buttons,
                    absX: absX,
                    absY: absY,
                    wheel: stepW
                )
            } else {
                let stepX = max(-127, min(127, Int(dx)))
                let stepY = max(-127, min(127, Int(dy)))
                let relW = max(-127, min(127, wheel))

                if msDirty || stepX != 0 || stepY != 0 || relW != 0 {
                    dx -= Double(stepX)
                    dy -= Double(stepY)
                    wheel -= relW
                    msDirty = false
                    urgent = buttonsChanged
                    buttonsChanged = false
                    msPacket = CH9329Protocol.relativeMousePacket(
                        buttons: buttons,
                        dx: stepX,
                        dy: stepY,
                        wheel: relW
                    )
                }
            }
        }

        let more = kbDirty || absDirty || absWheel != 0 || msDirty || Int(dx) != 0 || Int(dy) != 0 || wheel != 0
        if !more {
            isScheduled = false
        }
        return (kbPacket, msPacket, urgent, activeBaudrate, more)
    }
}
