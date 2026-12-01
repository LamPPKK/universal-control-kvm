import Foundation
import UniversalControlKVMCore

private var failureCount = 0

private func expect(_ condition: @autoclosure () -> Bool, _ message: String, line: UInt = #line) {
    if !condition() {
        fputs("FAIL (line \(line)): \(message)\n", stderr)
        failureCount += 1
    }
}

private func runTest(_ name: String, _ block: () -> Void) {
    let before = failureCount
    block()
    if failureCount == before {
        print("PASS: \(name)")
    } else {
        print("FAIL: \(name)")
    }
}

runTest("testKeyboardPacketChecksumAndPadding") {
    let packet = CH9329Protocol.keyboardPacket(modifier: 0x01, keys: [0x04])
    expect(packet.count == 14, "Expected 14 bytes, got \(packet.count)")
    expect(Array(packet[0..<5]) == [0x57, 0xAB, 0x00, 0x02, 0x08], "Unexpected packet header")
    expect(Array(packet[5..<13]) == [0x01, 0x00, 0x04, 0x00, 0x00, 0x00, 0x00, 0x00], "Unexpected keyboard payload")
    let expectedSum = UInt8(packet.dropLast().reduce(0) { ($0 + Int($1)) & 0xFF })
    expect(packet.last == expectedSum, "Invalid checksum")
}

runTest("testKeyboardPacketTruncatesMoreThanSixKeys") {
    let packet = CH9329Protocol.keyboardPacket(
        modifier: 0x00,
        keys: [0x04, 0x05, 0x06, 0x07, 0x08, 0x09, 0x0A]
    )
    expect(Array(packet[7..<13]) == [0x04, 0x05, 0x06, 0x07, 0x08, 0x09], "Expected truncation to 6 keys")
}

runTest("testRelativeMousePacketNegativeDeltaClamping") {
    let packet = CH9329Protocol.relativeMousePacket(buttons: 0x01, dx: -200, dy: 250, wheel: -3)
    expect(packet.count == 11, "Expected 11 bytes, got \(packet.count)")
    expect(Array(packet[0..<5]) == [0x57, 0xAB, 0x00, 0x05, 0x05], "Unexpected mouse header")
    expect(packet[5] == 0x01, "Expected relative report ID 0x01")
    expect(packet[6] == 0x01, "Expected left button bit")
    expect(packet[7] == UInt8(bitPattern: Int8(-127)), "Expected dx clamped to -127")
    expect(packet[8] == 127, "Expected dy clamped to 127")
    expect(packet[9] == UInt8(bitPattern: Int8(-3)), "Expected wheel -3")
    let expectedSum = UInt8(packet.dropLast().reduce(0) { ($0 + Int($1)) & 0xFF })
    expect(packet[10] == expectedSum, "Invalid mouse checksum")
}

runTest("testAbsoluteMousePacketScalingAndDirectClamping") {
    let packet = CH9329Protocol.absoluteMousePacket(
        buttons: 0x02,
        x: 960,
        y: 540,
        screenW: 1920,
        screenH: 1080,
        wheel: 0
    )
    expect(packet.count == 13, "Expected 13 bytes, got \(packet.count)")
    expect(Array(packet[0..<5]) == [0x57, 0xAB, 0x00, 0x04, 0x07], "Unexpected abs mouse header")
    expect(packet[5] == 0x02, "Expected absolute report ID 0x02")
    expect(packet[6] == 0x02, "Expected right button bit")
    let xAbs = Int(packet[7]) | (Int(packet[8]) << 8)
    let yAbs = Int(packet[9]) | (Int(packet[10]) << 8)
    expect(xAbs == 2048, "Expected xAbs 2048, got \(xAbs)")
    expect(yAbs == 2048, "Expected yAbs 2048, got \(yAbs)")

    let clamped = CH9329Protocol.absoluteMousePacket(buttons: 0x00, absX: 9999, absY: -10, wheel: 0)
    expect((Int(clamped[7]) | (Int(clamped[8]) << 8)) == 4095, "absX should clamp to 4095")
    expect((Int(clamped[9]) | (Int(clamped[10]) << 8)) == 0, "absY should clamp to 0")
}

runTest("testParseGetInfoResponseValidAndInvalid") {
    var frame: [UInt8] = [0x57, 0xAB, 0x00, 0x81, 0x08, 0x31, 0x01, 0x03, 0, 0, 0, 0, 0]
    let sum = UInt8(frame.reduce(0) { ($0 + Int($1)) & 0xFF })
    frame.append(sum)

    let info = CH9329Protocol.parseGetInfoResponse([0xFF] + frame)
    expect(
        info == CH9329ChipInfo(
            versionRaw: 0x31,
            versionString: "V1.1",
            usbConnected: true,
            numLock: true,
            capsLock: true,
            scrollLock: false
        ),
        "Parsed CH9329ChipInfo mismatch"
    )

    var badFrame = frame
    badFrame[badFrame.count - 1] ^= 0xFF
    expect(CH9329Protocol.parseGetInfoResponse(badFrame) == nil, "Corrupted checksum should return nil")
}

runTest("testKeyMapBasics") {
    expect(KeyMap.hidCode(for: 0x00) == 0x04, "A keycode mismatch")
    expect(KeyMap.hidCode(for: 0x0D) == 0x1A, "W keycode mismatch")
    expect(KeyMap.hidCode(for: 0x24) == 0x28, "Enter keycode mismatch")
    expect(KeyMap.hidCode(for: 0x35) == 0x29, "Esc keycode mismatch")
    expect(KeyMap.hidCode(for: 0x39) == 0x39, "CapsLock keycode mismatch")
}

runTest("testStackedTwoMacDisplaysWithWindowsBesideTopDisplay") {
    // 2 Mac displays stacked vertically (like the user's setup)
    let topMac = ScreenRect(minX: -240, minY: -1080, width: 1920, height: 1080, name: "External", isMain: false)
    let bottomMac = ScreenRect(minX: 0, minY: 0, width: 1440, height: 900, name: "Built-in", isMain: true)
    let macs = [topMac, bottomMac]

    // Place Windows next to the right edge of topMac
    let winRect = EdgeNavigator.snapWindowsRect(
        proposedX: 1700,
        proposedY: -1080,
        winWidth: 1920,
        winHeight: 1080,
        macDisplays: macs
    )
    expect(winRect.minX == topMac.maxX, "Windows should snap flush to topMac.maxX (1680), got \(winRect.minX)")
    expect(!macs.contains { winRect.intersectsInterior($0, epsilon: 1.0) }, "Snapped Windows must not overlap any Mac display")

    // Pushing right on topMac should cross into Windows
    let crossTop = EdgeNavigator.findEntryCrossing(
        macX: 1680,
        macY: -540,
        dx: 20,
        dy: 0,
        macDisplays: macs,
        windowsRect: winRect
    )
    expect(crossTop != nil, "Should cross from topMac right edge into Windows")
    expect(crossTop?.edge == .right, "Expected .right edge")
    expect(abs((crossTop?.winY ?? -1) - 0.5) < 0.01, "Expected winY ~0.5")

    // Pushing right on bottomMac (where Windows is NOT placed) must NOT trigger crossing
    let crossBottom = EdgeNavigator.findEntryCrossing(
        macX: 1440,
        macY: 450,
        dx: 20,
        dy: 0,
        macDisplays: macs,
        windowsRect: winRect
    )
    expect(crossBottom == nil, "Should NOT cross from bottomMac when Windows is beside topMac")

    // Returning from Windows left edge should warp back to topMac at matching Y (-540)
    let ret = EdgeNavigator.advanceWindowsCursorInLayout(
        winX: 0.005,
        winY: 0.5,
        adjDx: -40,
        adjDy: 0,
        windowsRect: winRect,
        macDisplays: macs
    )
    expect(ret.returnPushDelta > 0, "Expected positive returnPushDelta")
    let expectedInset = 40.0 - 0.005 * winRect.width
    expect(abs((ret.returnMacX ?? 0) - (topMac.maxX - expectedInset)) < 0.01, "Should return to topMac with overshoot carryover")
    expect(abs((ret.returnMacY ?? 0) - (-540)) < 0.01, "Should return to topMac at Y=-540")
}

runTest("testWindowsSpanningTwoStackedMacDisplaysAndSharedSeams") {
    let topMac = ScreenRect(minX: 0, minY: -900, width: 1600, height: 900)
    let bottomMac = ScreenRect(minX: 0, minY: 0, width: 1600, height: 900)
    let macs = [topMac, bottomMac]

    // Windows spans Y from -600 to +480 along X=1600 (shared with BOTH topMac and bottomMac)
    let winRect = ScreenRect(minX: 1600, minY: -600, width: 1920, height: 1080)
    let seams = EdgeNavigator.sharedSeams(macDisplays: macs, windowsRect: winRect)
    expect(seams.count == 2, "Expected 2 shared seams across topMac and bottomMac, got \(seams.count)")

    // Upper portion returns to topMac
    let retUpper = EdgeNavigator.advanceWindowsCursorInLayout(
        winX: 0.0,
        winY: 0.1, // globalY = -600 + 108 = -492 (inside topMac)
        adjDx: -30,
        adjDy: 0,
        windowsRect: winRect,
        macDisplays: macs
    )
    expect((retUpper.returnMacY ?? 0) < 0, "Upper return should target topMac (Y < 0)")

    // Lower portion returns to bottomMac
    let retLower = EdgeNavigator.advanceWindowsCursorInLayout(
        winX: 0.0,
        winY: 0.8, // globalY = -600 + 864 = +264 (inside bottomMac)
        adjDx: -30,
        adjDy: 0,
        windowsRect: winRect,
        macDisplays: macs
    )
    expect((retLower.returnMacY ?? 0) > 0, "Lower return should target bottomMac (Y > 0)")
}

runTest("testPointerAccelerationCurve") {
    let slow = EdgeNavigator.applyPointerAcceleration(dx: 1, dy: 0, speed: 1.5, accelerated: true)
    let fast = EdgeNavigator.applyPointerAcceleration(dx: 20, dy: 0, speed: 1.5, accelerated: true)
    let linear = EdgeNavigator.applyPointerAcceleration(dx: 20, dy: 0, speed: 1.5, accelerated: false)

    expect(slow.dx > 2.4 && slow.dx < 4.5, "Slow movement should remain precise")
    expect(fast.dx > linear.dx * 2.0, "Fast flick should accelerate significantly faster than linear")
    expect(abs(linear.dx - 48.0) < 0.001, "Linear speed = 20 * 1.6 * 1.5 = 48.0")
}

runTest("testFastFlickCrossingAndOvershootCarryover") {
    let topMac = ScreenRect(minX: -240, minY: -1080, width: 1920, height: 1080, name: "External", isMain: false)
    let winRect = ScreenRect(minX: 1680, minY: -1080, width: 1920, height: 1080, name: "Windows")

    // Fast flick starting 15pt away from edge (macX = 1665, dx = 25 -> crosses 1680 by 10pt)
    let cross = EdgeNavigator.findEntryCrossing(
        macX: 1665,
        macY: -540,
        dx: 25,
        dy: 0,
        macDisplays: [topMac],
        windowsRect: winRect
    )
    expect(cross != nil, "Fast flick crossing edge should trigger even before cursor hits exact border")
    expect((cross?.winX ?? 0) > 0.004, "Overshoot should carry into winX > 0.004, got \(cross?.winX ?? 0)")

    // Fast flick back into Mac should carry overshoot into dynamic inset
    let ret = EdgeNavigator.advanceWindowsCursorInLayout(
        winX: 0.005,
        winY: 0.5,
        adjDx: -40,
        adjDy: 0,
        windowsRect: winRect,
        macDisplays: [topMac]
    )
    expect((ret.returnMacX ?? 1680) < topMac.maxX - 12.0, "Fast return overshoot should push deeper inside Mac edge")
}

runTest("testInstantTouchWithClampedZeroDelta") {
    let mac = ScreenRect(minX: 0, minY: 0, width: 1680, height: 1050, isMain: true)
    let win = ScreenRect(minX: -1920, minY: 0, width: 1920, height: 1080)

    // Apple Trackpad often clamps dx=0 once cursor hits x=0
    let clampedZero = EdgeNavigator.findEntryCrossing(
        macX: 0.0,
        macY: 500,
        dx: 0,
        dy: 0,
        macDisplays: [mac],
        windowsRect: win,
        instantTouch: true
    )
    expect(clampedZero != nil, "instantTouch should trigger even when dx==0 at left edge")
    expect(clampedZero?.edge == .left, "Expected .left crossing")
}

runTest("testSteppedTwoMonitorsBothCrossAndReturn") {
    // User's exact 2-display geometry
    let topMac = ScreenRect(minX: -106, minY: -1080, width: 1920, height: 1080, name: "External", isMain: false)
    let bottomMac = ScreenRect(minX: 0, minY: 0, width: 1680, height: 1050, name: "Built-in", isMain: true)
    let macs = [topMac, bottomMac]

    // Windows placed on left spanning both Mac monitors vertically
    let win = ScreenRect(minX: -2026, minY: -540, width: 1920, height: 1080, name: "Windows")

    let crossFromTop = EdgeNavigator.findEntryCrossing(
        macX: -106,
        macY: -200,
        dx: -5,
        dy: 0,
        macDisplays: macs,
        windowsRect: win,
        instantTouch: true
    )
    expect(crossFromTop?.edge == .left, "Top Mac monitor left edge should cross into Windows")

    let crossFromBottom = EdgeNavigator.findEntryCrossing(
        macX: 0,
        macY: 300,
        dx: 0,
        dy: 0,
        macDisplays: macs,
        windowsRect: win,
        instantTouch: true
    )
    expect(crossFromBottom?.edge == .left, "Recessed Bottom Mac monitor left edge should also cross into Windows")

    // Return into recessed Bottom Mac monitor from Windows lower half
    let retToBottom = EdgeNavigator.advanceWindowsCursorInLayout(
        winX: 0.998,
        winY: 0.75, // globalY = -540 + 810 = +270 (inside bottomMac)
        adjDx: 20,
        adjDy: 0,
        windowsRect: win,
        macDisplays: macs
    )
    expect(abs((retToBottom.returnMacX ?? -999) - (bottomMac.minX + 16.0)) < 0.5, "Should return onto bottomMac with >=16pt inset")
    expect((retToBottom.returnMacY ?? 0) > 0, "Should return at bottomMac Y > 0")
}

runTest("testFullSideCrossingAcrossBothStackedMacMonitors") {
    // Exact geometry from user's Mac + saved Windows position (-1920..0, 0..1080)
    let topMac = ScreenRect(minX: -106, minY: -1080, width: 1920, height: 1080, name: "DELL E2425HM", isMain: false)
    let bottomMac = ScreenRect(minX: 0, minY: 0, width: 1680, height: 1050, name: "Retina", isMain: true)
    let macs = [topMac, bottomMac]
    let win = ScreenRect(minX: -1920, minY: 0, width: 1920, height: 1080, name: "Windows")

    expect(EdgeNavigator.primarySide(macDisplays: macs, windowsRect: win) == .left, "Primary side should be .left")

    let seams = EdgeNavigator.sharedSeams(macDisplays: macs, windowsRect: win, fullSide: true)
    expect(seams.count == 2, "Full-side mode should highlight left edges of BOTH DELL and Retina, got \(seams.count)")

    // Moving left off TOP DELL (-106, -540) should cross into Windows upper half (~0.25)
    let crossDell = EdgeNavigator.findEntryCrossing(
        macX: -106,
        macY: -540,
        dx: 0,
        dy: 0,
        macDisplays: macs,
        windowsRect: win,
        instantTouch: true,
        fullSide: true
    )
    expect(crossDell?.edge == .left, "TOP DELL left edge should cross into Windows")
    expect(abs((crossDell?.winY ?? 0) - (540.0 / 2130.0)) < 0.02, "winY should map across total Mac height")

    // Returning from Windows upper half (winY = 0.25) lands back on TOP DELL
    let retDell = EdgeNavigator.advanceWindowsCursorInLayout(
        winX: 0.998,
        winY: 0.25,
        adjDx: 20,
        adjDy: 0,
        windowsRect: win,
        macDisplays: macs,
        fullSide: true
    )
    expect(abs((retDell.returnMacX ?? 0) - (topMac.minX + 16.0)) < 5.0, "Should return onto TOP DELL")
    expect((retDell.returnMacY ?? 0) < 0, "Should return onto TOP DELL (Y < 0)")

    // Returning from Windows lower half (winY = 0.75) lands back on BOTTOM Retina
    let retRetina = EdgeNavigator.advanceWindowsCursorInLayout(
        winX: 0.998,
        winY: 0.75,
        adjDx: 20,
        adjDy: 0,
        windowsRect: win,
        macDisplays: macs,
        fullSide: true
    )
    expect(abs((retRetina.returnMacX ?? -999) - (bottomMac.minX + 16.0)) < 5.0, "Should return onto BOTTOM Retina")
    expect((retRetina.returnMacY ?? 0) > 0, "Should return onto BOTTOM Retina (Y > 0)")
}

runTest("testSyncWithMacOSPointerSpeed") {
    let synced = EdgeNavigator.applyPointerAcceleration(
        dx: 12.0,
        dy: -7.0,
        speed: 3.0,
        accelerated: true,
        syncWithMacOS: true
    )
    expect(synced.dx == 12.0 && synced.dy == -7.0, "syncWithMacOS should pass macOS deltas 1:1")
}

runTest("testASCIIKeystrokeMapping") {
    let lowerA = KeyMap.hidKeystroke(for: "a")
    expect(lowerA == KeyMap.HIDKeystroke(keycode: 0x04, modifier: 0x00), "'a' should map to 0x04 without Shift")

    let upperA = KeyMap.hidKeystroke(for: "A")
    expect(upperA == KeyMap.HIDKeystroke(keycode: 0x04, modifier: 0x02), "'A' should map to 0x04 with Left Shift")

    let bang = KeyMap.hidKeystroke(for: "!")
    expect(bang == KeyMap.HIDKeystroke(keycode: 0x1E, modifier: 0x02), "'!' should map to Shift+1")

    let enter = KeyMap.hidKeystroke(for: "\n")
    expect(enter == KeyMap.HIDKeystroke(keycode: 0x28, modifier: 0x00), "Newline should map to HID Enter")

    let crlf = KeyMap.hidKeystroke(for: Character("\r\n"))
    expect(crlf == KeyMap.HIDKeystroke(keycode: 0x28, modifier: 0x00), "CRLF should map to HID Enter")

    expect(KeyMap.hidKeystroke(for: "ế") == nil, "Non-ASCII Vietnamese character should return nil")
}

runTest("testIsPureASCII") {
    expect(KeyMap.isPureASCII("Hello, World! 123\n\t~"), "Printable ASCII + whitespace should be pure ASCII")
    expect(!KeyMap.isPureASCII("Xin chào Việt Nam"), "Vietnamese diacritics should not be pure ASCII")
    expect(!KeyMap.isPureASCII("Build ✅"), "Emoji should not be pure ASCII")
}

runTest("testBuildWindowsSetClipboardCommandBase64") {
    let sample = "Xin chào từ Universal Control KVM 🚀"
    let cmd = KeyMap.buildWindowsSetClipboardCommand(for: sample)
    expect(KeyMap.isPureASCII(cmd), "Generated PowerShell command must be pure ASCII")
    let expectedB64 = Data(sample.utf8).base64EncodedString()
    expect(cmd.contains(expectedB64), "PowerShell command must embed UTF-8 Base64 payload")
    expect(cmd.contains("Set-Clipboard"), "PowerShell command must invoke Set-Clipboard")
}

runTest("testCustomHIDPacketEncoding") {
    let payload: [UInt8] = [0x55, 0x43, 0x01, 0x02]
    let pkt = CH9329Protocol.customHIDPacket(payload: payload)
    expect(pkt[0] == 0x57 && pkt[1] == 0xAB, "Custom HID packet header must be 0x57 0xAB")
    expect(pkt[3] == 0x06, "Custom HID command must be 0x06")
    expect(pkt[4] == 4, "Payload length byte must match payload count")
    expect(pkt.count == 10, "5-byte header + 4 payload + 1 checksum = 10 bytes")

    // Exceeding 64 bytes clamps cleanly to 64 bytes
    let oversized = [UInt8](repeating: 0xAA, count: 80)
    let clamped = CH9329Protocol.customHIDPacket(payload: oversized)
    expect(clamped[4] == 64 && clamped.count == 70, "Oversized Custom HID payload must clamp to 64 bytes")
}

runTest("testParseParaCfgResponse") {
    var cfgData = [UInt8](repeating: 0x00, count: 50)
    cfgData[0] = 0x80 // Mode 0 (software flag 0x80 | 0x00)
    cfgData[1] = 0x00 // Protocol mode
    cfgData[11] = 0x86 // VID low (0x1A86)
    cfgData[12] = 0x1A // VID high
    cfgData[13] = 0x29 // PID low (0xE129)
    cfgData[14] = 0xE1 // PID high
    let pkt = CH9329Protocol.buildPacket(cmd: 0x88, data: cfgData)
    let parsed = CH9329Protocol.parseParaCfgResponse([0xFF, 0x00] + pkt)
    expect(parsed != nil, "Valid 50-byte para cfg response should parse")
    expect(parsed?.workMode == 0 && parsed?.supportsCustomHID == true, "Mode 0 should enable Custom HID")
    expect(parsed?.vid == 0x1A86 && parsed?.pid == 0xE129, "VID/PID should decode little-endian")

    cfgData[0] = 0x02 // Mode 2 (Keyboard+Mouse only)
    let mode2Pkt = CH9329Protocol.buildPacket(cmd: 0x88, data: cfgData)
    let parsed2 = CH9329Protocol.parseParaCfgResponse(mode2Pkt)
    expect(parsed2?.workMode == 2 && parsed2?.supportsCustomHID == false, "Mode 2 should report supportsCustomHID == false")
}

runTest("testUCHIDClipboardFragmentationAndReassembly") {
    let original = "Xin chào Việt Nam! Đây là nội dung UTF-8 dài hơn 56 bytes để test chia nhiều gói CH9329 Custom HID 🚀✨"
    let frames = HIDClipboardCodec.encodeText(original, msgId: 42)
    expect(frames.count >= 2, "Long Vietnamese UTF-8 string should split across multiple UC-HID chunks")

    let parser = HIDSerialStreamParser()
    var stream: [UInt8] = []
    // Interleave regular CH9329 keyboard/mouse ACK frames + noise before/between chunks
    stream.append(contentsOf: [0x99, 0x57]) // leading noise
    stream.append(contentsOf: CH9329Protocol.buildPacket(cmd: 0x82, data: [0x00])) // kb ACK

    for (idx, frame) in frames.enumerated() {
        var padded = frame.encode()
        if padded.count < 64 {
            padded.append(contentsOf: [UInt8](repeating: 0x00, count: 64 - padded.count))
        }
        let ch9329Rx = CH9329Protocol.buildPacket(cmd: CH9329Protocol.cmdReadCustomHID, data: padded)
        stream.append(contentsOf: ch9329Rx)
        if idx == 0 {
            stream.append(contentsOf: CH9329Protocol.buildPacket(cmd: 0x84, data: [0x00])) // mouse ACK
        }
    }

    // Feed in fragmented slices simulating real UART serial reads
    var events: [HIDBridgeEvent] = []
    var cursor = 0
    while cursor < stream.count {
        let nextEnd = min(stream.count, cursor + 17)
        events.append(contentsOf: parser.feed(Array(stream[cursor..<nextEnd])))
        cursor = nextEnd
    }

    expect(events == [.clipboardText(original)], "Parser should reassemble full UTF-8 clipboard despite padding, noise, and interleaved ACKs")
    expect(parser.lastCompletedMsgId == 42, "Parser should track completed msgId")
}

runTest("testUCHIDHelloAndBadChecksumRejection") {
    let hello = HIDClipboardCodec.encodeHello(info: "win-1920x1080", ack: true, msgId: 7)
    var raw = hello.encode()
    let decoded = UCHIDFrame.decode(raw)
    expect(decoded == hello, "HelloAck frame should decode cleanly")

    // Corrupt checksum
    raw[7] ^= 0xFF
    expect(UCHIDFrame.decode(raw) == nil, "Corrupted UC-HID checksum must be rejected")

    let parser = HIDSerialStreamParser()
    let helloRx = CH9329Protocol.buildPacket(cmd: CH9329Protocol.cmdReadCustomHID, data: hello.encode())
    let events = parser.feed(helloRx)
    expect(events == [.helloAck(info: "win-1920x1080")], "Stream parser should emit helloAck with payload")
}

runTest("testSeparateTrackpadAndMouseScrollDirection") {
    // 1. Both false -> unchanged
    expect(ScrollDirectionHelper.apply(delta: 3, isTrackpad: true, trackpadInvert: false, mouseInvert: false) == 3, "Trackpad unchanged when invert off")
    expect(ScrollDirectionHelper.apply(delta: 3, isTrackpad: false, trackpadInvert: false, mouseInvert: false) == 3, "Mouse unchanged when invert off")

    // 2. Trackpad inverted only -> trackpad flips, mouse stays unchanged
    expect(ScrollDirectionHelper.apply(delta: 4, isTrackpad: true, trackpadInvert: true, mouseInvert: false) == -4, "Trackpad inverted when trackpadInvert is true")
    expect(ScrollDirectionHelper.apply(delta: 4, isTrackpad: false, trackpadInvert: true, mouseInvert: false) == 4, "Mouse remains uninverted when mouseInvert is false")

    // 3. Mouse inverted only -> mouse flips, trackpad stays unchanged
    expect(ScrollDirectionHelper.apply(delta: -2, isTrackpad: true, trackpadInvert: false, mouseInvert: true) == -2, "Trackpad unchanged when trackpadInvert is false")
    expect(ScrollDirectionHelper.apply(delta: -2, isTrackpad: false, trackpadInvert: false, mouseInvert: true) == 2, "Mouse inverted when mouseInvert is true")

    // 4. Both inverted -> both flip
    expect(ScrollDirectionHelper.apply(delta: 5, isTrackpad: true, trackpadInvert: true, mouseInvert: true) == -5, "Trackpad inverted when both true")
    expect(ScrollDirectionHelper.apply(delta: 5, isTrackpad: false, trackpadInvert: true, mouseInvert: true) == -5, "Mouse inverted when both true")
}

runTest("testMachineProfilePersistenceAndRoundTrip") {
    let workPC = MachineProfile(
        id: "work-pc",
        name: "Office Desktop",
        selectedPort: "/dev/cu.usbserial-110",
        baudrate: 115200,
        swapCmdCtrl: true,
        mouseSpeed: 1.8,
        syncMacMouseSpeed: true,
        autoSwitchEnglishOnWindows: true,
        hideMacCursorOnWindows: true,
        pointerAcceleration: true,
        trackpadScrollInvert: true,
        mouseScrollInvert: false,
        hotkeyPresetRaw: "ctrlOptW",
        universalControlEnabled: true,
        windowsResolutionRaw: "2560x1440",
        windowsOriginX: -2560.0,
        windowsOriginY: 0.0,
        mouseModeRaw: "universalAbsolute",
        edgePushThreshold: 0.0,
        showModeHUD: false,
        fullSideCrossing: true,
        smartClipboardPaste: true
    )
    let gamingPC = MachineProfile(
        id: "gaming-pc",
        name: "Gaming Rig",
        selectedPort: "/dev/cu.usbserial-220",
        baudrate: 9600,
        swapCmdCtrl: false,
        mouseSpeed: 2.5,
        syncMacMouseSpeed: false,
        autoSwitchEnglishOnWindows: true,
        hideMacCursorOnWindows: true,
        pointerAcceleration: false,
        trackpadScrollInvert: false,
        mouseScrollInvert: true,
        hotkeyPresetRaw: "ctrlOptSpace",
        universalControlEnabled: true,
        windowsResolutionRaw: "3840x2160",
        windowsOriginX: 1680.0,
        windowsOriginY: -400.0,
        mouseModeRaw: "relativeDelta",
        edgePushThreshold: 24.0,
        showModeHUD: true,
        fullSideCrossing: false,
        smartClipboardPaste: false
    )

    guard let encoded = MachineProfileCodec.encode([workPC, gamingPC]),
          let decoded = MachineProfileCodec.decode(encoded) else {
        expect(false, "MachineProfileCodec should encode and decode profiles cleanly")
        return
    }
    expect(decoded.count == 2, "Decoded profile count should equal 2")
    expect(decoded[0] == workPC && decoded[1] == gamingPC, "Decoded profiles must preserve all per-machine settings")
}

runTest("testWindowsTopologyEncodeDecodeAndMultiMonitorStream") {
    let topology = WindowsDisplayTopology(
        virtualWidth: 4480,
        virtualHeight: 1440,
        monitors: [
            WindowsMonitorRect(x: 0, y: 360, width: 1920, height: 1080, isPrimary: true),
            WindowsMonitorRect(x: 1920, y: 0, width: 2560, height: 1440, isPrimary: false)
        ]
    )
    let compact = topology.encodeCompact()
    expect(WindowsDisplayTopology.parseCompact(compact) == topology, "Compact topology string should round-trip cleanly")

    let frames = HIDClipboardCodec.encodeTopology(topology, msgId: 19)
    expect(frames.count >= 1 && frames.allSatisfy { $0.type == .displayTopology }, "Topology frames should use 0x20 type")

    let parser = HIDSerialStreamParser()
    var stream: [UInt8] = []
    for frame in frames {
        var padded = frame.encode()
        if padded.count < 64 {
            padded.append(contentsOf: [UInt8](repeating: 0x00, count: 64 - padded.count))
        }
        stream.append(contentsOf: CH9329Protocol.buildPacket(cmd: CH9329Protocol.cmdReadCustomHID, data: padded))
    }
    let events = parser.feed(stream)
    expect(events == [.displayTopology(topology)], "Parser should emit parsed multi-monitor topology over UC-HID stream")
}

runTest("testUnevenDualMonitorDeadCornerClamping") {
    // 1080p left monitor (y: 360..1440) + 1440p right monitor (y: 0..1440) -> virtual 4480x1440
    let uneven = WindowsResolutionPreset.mixed1080And1440H.defaultTopology

    // Inside dead top-left corner above 1080p monitor (px ~ 448, py ~ 72)
    let clamped = uneven.clampNormalizedPoint(winX: 0.1, winY: 0.05)
    let clampedPx = clamped.winX * Double(uneven.virtualWidth)
    let clampedPy = clamped.winY * Double(uneven.virtualHeight)
    expect(abs(clampedPx - 448.0) < 2.0 && abs(clampedPy - 360.0) < 2.0, "Dead top-left corner should clamp down onto top edge of left 1080p monitor")

    // Inside valid region on right 1440p monitor (px ~ 3136, py ~ 144)
    let inside = uneven.clampNormalizedPoint(winX: 0.7, winY: 0.1)
    expect(abs(inside.winX - 0.7) < 0.0001 && abs(inside.winY - 0.1) < 0.0001, "Valid monitor coordinates should stay untouched")
}

runTest("testDualWindowsPresetCrossingAspectRatio") {
    let mac = ScreenRect(minX: 0, minY: 0, width: 1680, height: 1050, isMain: true)
    let dualPreset = WindowsResolutionPreset.dual1080H
    let winCluster = EdgeNavigator.presetWindowsRect(
        edge: .right,
        winWidth: dualPreset.width,
        winHeight: dualPreset.height,
        macDisplays: [mac]
    )
    expect(winCluster.width == 3840 && winCluster.height == 1080, "Dual 1080p cluster should span 3840x1080")

    let res = EdgeNavigator.advanceWindowsCursorInLayout(
        winX: 0.2,
        winY: 0.5,
        adjDx: 384.0,
        adjDy: 0.0,
        windowsRect: winCluster,
        macDisplays: [mac],
        fullSide: true
    )
    expect(abs(res.winX - 0.3) < 0.001, "Moving 384 px across 3840-wide dual Windows cluster should advance winX by exact 0.1 (1:1 horizontal speed)")
}

runTest("testFatalSerialDisconnectErrnoDetection") {
    expect(SerialPort.isFatalDisconnectErrno(ENXIO), "ENXIO must be fatal disconnect")
    expect(SerialPort.isFatalDisconnectErrno(EIO), "EIO must be fatal disconnect")
    expect(SerialPort.isFatalDisconnectErrno(EBADF), "EBADF must be fatal disconnect")
    expect(SerialPort.isFatalDisconnectErrno(ENODEV), "ENODEV must be fatal disconnect")
    expect(SerialPort.isFatalDisconnectErrno(EPIPE), "EPIPE must be fatal disconnect")

    expect(!SerialPort.isFatalDisconnectErrno(EAGAIN), "EAGAIN should not trigger disconnect")
    expect(!SerialPort.isFatalDisconnectErrno(EINTR), "EINTR should not trigger disconnect")
    expect(!SerialPort.isFatalDisconnectErrno(ETIMEDOUT), "ETIMEDOUT should not trigger disconnect")
}

runTest("testClosedSerialPortDisconnectDetection") {
    let port = SerialPort()
    expect(!port.isDeviceNodePresent(), "Closed SerialPort should report device node absent")
    expect(port.readEvent(maxBytes: 16, timeoutMs: 10) == .disconnected(EBADF), "Reading closed SerialPort should return .disconnected(EBADF)")
}

if failureCount > 0 {
    fputs("Total failures: \(failureCount)\n", stderr)
    exit(1)
}
print("All 28 tests passed.")
