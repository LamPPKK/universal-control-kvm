import Darwin
import Foundation

public enum SerialPortError: LocalizedError {
    case cannotOpen(String, Int32)
    case configFailed(Int32)
    case writeFailed(Int32)
    case notOpen

    public var errorDescription: String? {
        switch self {
        case .cannotOpen(let path, let code):
            return "Cannot open serial port \(path) (errno \(code): \(String(cString: strerror(code))))"
        case .configFailed(let code):
            return "Failed to configure serial port (errno \(code): \(String(cString: strerror(code))))"
        case .writeFailed(let code):
            return "Failed to write to serial port (errno \(code): \(String(cString: strerror(code))))"
        case .notOpen:
            return "Serial port is not open"
        }
    }
}

public enum SerialReadResult: Equatable {
    case data([UInt8])
    case timeout
    case disconnected(Int32)
}

public final class SerialPort {
    private var fd: Int32 = -1
    public private(set) var currentPath: String?

    public var isOpen: Bool { fd >= 0 }

    public init() {}

    deinit {
        close()
    }

    public static func isFatalDisconnectErrno(_ code: Int32) -> Bool {
        code == ENXIO || code == EIO || code == EBADF || code == ENODEV || code == EPIPE
    }

    public func isDeviceNodePresent() -> Bool {
        guard fd >= 0, let path = currentPath else { return false }
        return FileManager.default.fileExists(atPath: path)
    }

    public static func listPorts() -> [String] {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(atPath: "/dev") else {
            return []
        }

        let excluded = Set([
            "cu.Bluetooth-Incoming-Port",
            "cu.debug-console",
            "cu.wlan-debug"
        ])

        let cuPorts = items.filter { name in
            name.hasPrefix("cu.") && !excluded.contains(name)
        }

        let sorted = cuPorts.sorted { lhs, rhs in
            let lPriority = priority(for: lhs)
            let rPriority = priority(for: rhs)
            if lPriority != rPriority {
                return lPriority < rPriority
            }
            return lhs.localizedCaseInsensitiveCompare(rhs) == .orderedAscending
        }

        return sorted.map { "/dev/\($0)" }
    }

    private static func priority(for name: String) -> Int {
        let lower = name.lowercased()
        if lower.contains("wchusbserial") || lower.contains("usbserial") {
            return 0
        }
        if lower.contains("usbmodem") {
            return 1
        }
        return 2
    }

    public func open(path: String, baudrate: Int) throws {
        close()

        let descriptor = Darwin.open(path, O_RDWR | O_NOCTTY | O_NONBLOCK)
        guard descriptor >= 0 else {
            throw SerialPortError.cannotOpen(path, errno)
        }

        var tio = termios()
        if tcgetattr(descriptor, &tio) != 0 {
            let err = errno
            Darwin.close(descriptor)
            throw SerialPortError.configFailed(err)
        }

        cfmakeraw(&tio)
        tio.c_cflag |= tcflag_t(CLOCAL | CREAD | CS8)
        tio.c_cflag &= ~tcflag_t(PARENB | CSTOPB | CCTS_OFLOW | CRTS_IFLOW)

        if cfsetspeed(&tio, speed_t(baudrate)) != 0 {
            let err = errno
            Darwin.close(descriptor)
            throw SerialPortError.configFailed(err)
        }

        withUnsafeMutablePointer(to: &tio.c_cc) { ccPtr in
            ccPtr.withMemoryRebound(to: cc_t.self, capacity: Int(NCCS)) { cc in
                cc[Int(VMIN)] = 0
                cc[Int(VTIME)] = 1
            }
        }

        if tcsetattr(descriptor, TCSANOW, &tio) != 0 {
            let err = errno
            Darwin.close(descriptor)
            throw SerialPortError.configFailed(err)
        }

        tcflush(descriptor, TCIOFLUSH)
        self.fd = descriptor
        self.currentPath = path
    }

    public func write(_ bytes: [UInt8]) throws {
        guard fd >= 0 else {
            throw SerialPortError.notOpen
        }
        guard !bytes.isEmpty else { return }

        var offset = 0
        let total = bytes.count

        try bytes.withUnsafeBytes { rawBuffer in
            guard let base = rawBuffer.baseAddress else { return }
            while offset < total {
                let written = Darwin.write(fd, base.advanced(by: offset), total - offset)
                if written > 0 {
                    offset += written
                    continue
                }
                if written < 0 && (errno == EINTR || errno == EAGAIN || errno == EWOULDBLOCK) {
                    var pfd = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
                    let ready = poll(&pfd, 1, 200)
                    if ready <= 0 {
                        throw SerialPortError.writeFailed(ready == 0 ? ETIMEDOUT : errno)
                    }
                    continue
                }
                throw SerialPortError.writeFailed(errno)
            }
        }
    }

    public func read(maxBytes: Int, timeoutMs: Int32) -> [UInt8] {
        switch readEvent(maxBytes: maxBytes, timeoutMs: timeoutMs) {
        case .data(let bytes):
            return bytes
        case .timeout, .disconnected:
            return []
        }
    }

    public func readEvent(maxBytes: Int, timeoutMs: Int32) -> SerialReadResult {
        guard fd >= 0 else { return .disconnected(EBADF) }
        guard maxBytes > 0 else { return .timeout }

        var result: [UInt8] = []
        result.reserveCapacity(maxBytes)
        var buffer = [UInt8](repeating: 0, count: min(maxBytes, 256))
        let deadline = Date().addingTimeInterval(Double(timeoutMs) / 1000.0)

        while result.count < maxBytes {
            let remainingMs = Int32(max(0, deadline.timeIntervalSinceNow * 1000.0))
            if remainingMs == 0 && !result.isEmpty {
                break
            }

            var pfd = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
            let pollTimeout = result.isEmpty ? max(1, remainingMs) : min(15, max(1, remainingMs))
            let ready = poll(&pfd, 1, pollTimeout)

            if ready < 0 {
                if errno == EINTR { continue }
                if Self.isFatalDisconnectErrno(errno) {
                    return result.isEmpty ? .disconnected(errno) : .data(result)
                }
                break
            }
            if ready == 0 {
                break
            }

            if (pfd.revents & Int16(POLLHUP | POLLERR | POLLNVAL)) != 0 {
                return result.isEmpty ? .disconnected(ENXIO) : .data(result)
            }

            let toRead = min(buffer.count, maxBytes - result.count)
            let count = buffer.withUnsafeMutableBytes { rawBuf -> Int in
                guard let base = rawBuf.baseAddress else { return 0 }
                return Darwin.read(fd, base, toRead)
            }

            if count > 0 {
                result.append(contentsOf: buffer[0..<count])
            } else if count == 0 {
                if result.isEmpty && !isDeviceNodePresent() {
                    return .disconnected(ENXIO)
                }
                break
            } else if errno == EAGAIN || errno == EINTR {
                continue
            } else {
                if Self.isFatalDisconnectErrno(errno) {
                    return result.isEmpty ? .disconnected(errno) : .data(result)
                }
                break
            }
        }

        return result.isEmpty ? .timeout : .data(result)
    }

    public func flushInput() {
        if fd >= 0 {
            tcflush(fd, TCIFLUSH)
        }
    }

    public func close() {
        if fd >= 0 {
            Darwin.close(fd)
            fd = -1
        }
        currentPath = nil
    }
}
