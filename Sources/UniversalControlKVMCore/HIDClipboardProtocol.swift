import Foundation

public enum HIDFrameType: UInt8, Equatable {
    case hello = 0x01
    case helloAck = 0x02
    case clipChunk = 0x10
    case clipAck = 0x11
    case displayTopology = 0x20
}

/// Framed binary payload carried inside CH9329 64-byte Custom HID reports (cmd 0x06 / 0x87).
/// Layout: [0]=0x55 ('U'), [1]=0x43 ('C'), [2]=type, [3]=msgId, [4]=chunkIndex, [5]=chunkCount,
///         [6]=payloadLen (0...56), [7]=sum(bytes[0...6] + payload), [8..<(8+payloadLen)]=payload.
public struct UCHIDFrame: Equatable {
    public static let magic0: UInt8 = 0x55
    public static let magic1: UInt8 = 0x43
    public static let headerLength: Int = 8
    public static let maxPayloadLength: Int = 56

    public let type: HIDFrameType
    public let msgId: UInt8
    public let chunkIndex: UInt8
    public let chunkCount: UInt8
    public let payload: [UInt8]

    public init(
        type: HIDFrameType,
        msgId: UInt8,
        chunkIndex: UInt8 = 0,
        chunkCount: UInt8 = 1,
        payload: [UInt8] = []
    ) {
        self.type = type
        self.msgId = msgId
        self.chunkIndex = chunkIndex
        self.chunkCount = chunkCount
        if payload.count > Self.maxPayloadLength {
            self.payload = Array(payload.prefix(Self.maxPayloadLength))
        } else {
            self.payload = payload
        }
    }

    public func encode() -> [UInt8] {
        var bytes: [UInt8] = [
            Self.magic0,
            Self.magic1,
            type.rawValue,
            msgId,
            chunkIndex,
            chunkCount,
            UInt8(payload.count),
            0x00
        ]
        bytes.append(contentsOf: payload)
        let checksum = UInt8((bytes[0..<7].reduce(0) { $0 + Int($1) } + payload.reduce(0) { $0 + Int($1) }) & 0xFF)
        bytes[7] = checksum
        return bytes
    }

    /// Decodes a `UCHIDFrame` from raw report bytes, ignoring trailing zero padding after `8 + payloadLen`.
    public static func decode(_ bytes: [UInt8]) -> UCHIDFrame? {
        guard bytes.count >= headerLength,
              bytes[0] == magic0,
              bytes[1] == magic1,
              let type = HIDFrameType(rawValue: bytes[2]) else {
            return nil
        }

        let payloadLen = Int(bytes[6])
        guard payloadLen <= maxPayloadLength,
              bytes.count >= headerLength + payloadLen else {
            return nil
        }

        let payload = Array(bytes[headerLength..<(headerLength + payloadLen)])
        let expectedSum = UInt8((bytes[0..<7].reduce(0) { $0 + Int($1) } + payload.reduce(0) { $0 + Int($1) }) & 0xFF)
        guard bytes[7] == expectedSum else {
            return nil
        }

        return UCHIDFrame(
            type: type,
            msgId: bytes[3],
            chunkIndex: bytes[4],
            chunkCount: bytes[5],
            payload: payload
        )
    }
}

public enum HIDClipboardCodec {
    public static let maxChunkPayload = UCHIDFrame.maxPayloadLength
    public static let maxClipboardBytes = 12_000

    public static func encodeText(_ text: String, msgId: UInt8) -> [UCHIDFrame] {
        encodePayloadString(text, type: .clipChunk, msgId: msgId, maxBytes: maxClipboardBytes)
    }

    public static func encodeTopology(_ topology: WindowsDisplayTopology, msgId: UInt8) -> [UCHIDFrame] {
        encodePayloadString(topology.encodeCompact(), type: .displayTopology, msgId: msgId, maxBytes: maxClipboardBytes)
    }

    private static func encodePayloadString(
        _ text: String,
        type: HIDFrameType,
        msgId: UInt8,
        maxBytes: Int
    ) -> [UCHIDFrame] {
        let clampedBytes = clampedUTF8Bytes(of: text, maxBytes: maxBytes)
        if clampedBytes.isEmpty {
            return [UCHIDFrame(type: type, msgId: msgId, chunkIndex: 0, chunkCount: 1, payload: [])]
        }

        let totalChunks = (clampedBytes.count + maxChunkPayload - 1) / maxChunkPayload
        let safeTotal = UInt8(min(255, totalChunks))
        var frames: [UCHIDFrame] = []
        frames.reserveCapacity(Int(safeTotal))

        for index in 0..<Int(safeTotal) {
            let start = index * maxChunkPayload
            let end = min(clampedBytes.count, start + maxChunkPayload)
            frames.append(UCHIDFrame(
                type: type,
                msgId: msgId,
                chunkIndex: UInt8(index),
                chunkCount: safeTotal,
                payload: Array(clampedBytes[start..<end])
            ))
        }
        return frames
    }

    public static func encodeHello(info: String = "mac-1.7", ack: Bool = false, msgId: UInt8 = 1) -> UCHIDFrame {
        let payload = clampedUTF8Bytes(of: info, maxBytes: maxChunkPayload)
        return UCHIDFrame(
            type: ack ? .helloAck : .hello,
            msgId: msgId,
            chunkIndex: 0,
            chunkCount: 1,
            payload: payload
        )
    }

    private static func clampedUTF8Bytes(of text: String, maxBytes: Int) -> [UInt8] {
        let raw = Array(text.utf8)
        if raw.count <= maxBytes {
            return raw
        }
        // Step back from maxBytes until we avoid splitting a UTF-8 continuation sequence
        var end = maxBytes
        while end > 0 && (raw[end] & 0xC0) == 0x80 {
            end -= 1
        }
        return Array(raw.prefix(end))
    }
}

public enum HIDBridgeEvent: Equatable {
    case hello(info: String)
    case helloAck(info: String)
    case clipboardText(String)
    case clipboardAck(msgId: UInt8)
    case displayTopology(WindowsDisplayTopology)
}

/// Incremental parser for CH9329 UART RX byte streams.
/// Extracts unsolicited Custom HID packets (cmd 0x87) and reassembles multi-chunk clipboard and topology messages.
public final class HIDSerialStreamParser {
    private var rxBuffer: [UInt8] = []
    private var pendingMsgId: UInt8?
    private var pendingChunkCount: UInt8 = 0
    private var pendingChunks: [UInt8: [UInt8]] = [:]
    private var pendingTopoMsgId: UInt8?
    private var pendingTopoChunkCount: UInt8 = 0
    private var pendingTopoChunks: [UInt8: [UInt8]] = [:]
    public private(set) var lastCompletedMsgId: UInt8 = 0

    public init() {}

    public func feed(_ bytes: [UInt8]) -> [HIDBridgeEvent] {
        guard !bytes.isEmpty else { return [] }
        rxBuffer.append(contentsOf: bytes)

        var events: [HIDBridgeEvent] = []

        while rxBuffer.count >= 6 {
            guard let headIdx = findHeaderIndex() else {
                if rxBuffer.last == CH9329Protocol.head1 {
                    rxBuffer = [CH9329Protocol.head1]
                } else {
                    rxBuffer.removeAll()
                }
                break
            }

            if headIdx > 0 {
                rxBuffer.removeFirst(headIdx)
            }

            guard rxBuffer.count >= 6 else { break }

            let cmd = rxBuffer[3]
            let dataLen = Int(rxBuffer[4])

            // Valid CH9329 response payloads are <= 64 bytes
            if dataLen > 64 {
                rxBuffer.removeFirst(2)
                continue
            }

            let frameLen = 6 + dataLen
            guard rxBuffer.count >= frameLen else {
                // Wait for the rest of this frame
                break
            }

            let checksum = UInt8(rxBuffer[0..<(frameLen - 1)].reduce(0) { ($0 + Int($1)) & 0xFF })
            guard checksum == rxBuffer[frameLen - 1] else {
                // False sync on 0x57 0xAB; shift past header and retry
                rxBuffer.removeFirst(2)
                continue
            }

            let data = Array(rxBuffer[5..<(5 + dataLen)])
            rxBuffer.removeFirst(frameLen)

            if cmd == CH9329Protocol.cmdReadCustomHID, let event = handleCustomHIDPayload(data) {
                events.append(event)
            }
        }

        if rxBuffer.count > 1024 {
            rxBuffer.removeFirst(rxBuffer.count - 256)
        }

        return events
    }

    private func findHeaderIndex() -> Int? {
        guard rxBuffer.count >= 2 else { return nil }
        for i in 0..<(rxBuffer.count - 1) {
            if rxBuffer[i] == CH9329Protocol.head1 && rxBuffer[i + 1] == CH9329Protocol.head2 {
                return i
            }
        }
        return nil
    }

    private func handleCustomHIDPayload(_ data: [UInt8]) -> HIDBridgeEvent? {
        guard let frame = UCHIDFrame.decode(data) else {
            return nil
        }

        switch frame.type {
        case .hello:
            return .hello(info: String(decoding: frame.payload, as: UTF8.self))
        case .helloAck:
            return .helloAck(info: String(decoding: frame.payload, as: UTF8.self))
        case .clipAck:
            return .clipboardAck(msgId: frame.msgId)
        case .clipChunk:
            guard frame.chunkCount > 0, frame.chunkIndex < frame.chunkCount else {
                return nil
            }
            if pendingMsgId != frame.msgId || pendingChunkCount != frame.chunkCount {
                pendingMsgId = frame.msgId
                pendingChunkCount = frame.chunkCount
                pendingChunks.removeAll()
            }
            pendingChunks[frame.chunkIndex] = frame.payload

            if pendingChunks.count == Int(frame.chunkCount) {
                var assembled: [UInt8] = []
                for idx in 0..<frame.chunkCount {
                    if let chunk = pendingChunks[idx] {
                        assembled.append(contentsOf: chunk)
                    } else {
                        return nil
                    }
                }
                lastCompletedMsgId = frame.msgId
                pendingMsgId = nil
                pendingChunkCount = 0
                pendingChunks.removeAll()
                return .clipboardText(String(decoding: assembled, as: UTF8.self))
            }
            return nil

        case .displayTopology:
            guard frame.chunkCount > 0, frame.chunkIndex < frame.chunkCount else {
                return nil
            }
            if pendingTopoMsgId != frame.msgId || pendingTopoChunkCount != frame.chunkCount {
                pendingTopoMsgId = frame.msgId
                pendingTopoChunkCount = frame.chunkCount
                pendingTopoChunks.removeAll()
            }
            pendingTopoChunks[frame.chunkIndex] = frame.payload

            if pendingTopoChunks.count == Int(frame.chunkCount) {
                var assembled: [UInt8] = []
                for idx in 0..<frame.chunkCount {
                    if let chunk = pendingTopoChunks[idx] {
                        assembled.append(contentsOf: chunk)
                    } else {
                        return nil
                    }
                }
                pendingTopoMsgId = nil
                pendingTopoChunkCount = 0
                pendingTopoChunks.removeAll()
                let raw = String(decoding: assembled, as: UTF8.self)
                if let topology = WindowsDisplayTopology.parseCompact(raw) {
                    return .displayTopology(topology)
                }
            }
            return nil
        }
    }
}
