import Carbon
import Foundation

@MainActor
public final class InputSourceManager {
    private var savedSourceID: String?

    public init() {}

    public func switchToEnglish() {
        guard let currentUnmanaged = TISCopyCurrentKeyboardInputSource() else { return }
        let current = currentUnmanaged.takeRetainedValue()
        let currentID = sourceID(of: current)

        if savedSourceID == nil, let currentID = currentID {
            savedSourceID = currentID
        }

        if let currentID = currentID, !isVietnameseSourceID(currentID), isASCIICapable(current) {
            return
        }

        if let asciiUnmanaged = TISCopyCurrentASCIICapableKeyboardInputSource() {
            let asciiSource = asciiUnmanaged.takeRetainedValue()
            if let id = sourceID(of: asciiSource), !isVietnameseSourceID(id) {
                TISSelectInputSource(asciiSource)
                return
            }
        }

        let filter: [String: Any] = [
            kTISPropertyInputSourceCategory as String: kTISCategoryKeyboardInputSource as Any,
            kTISPropertyInputSourceIsSelectCapable as String: true,
            kTISPropertyInputSourceIsASCIICapable as String: true
        ]
        guard let listUnmanaged = TISCreateInputSourceList(filter as CFDictionary, false) else {
            return
        }
        let list = listUnmanaged.takeRetainedValue() as? [TISInputSource] ?? []

        let preferredOrder = [
            "com.apple.keylayout.ABC",
            "com.apple.keylayout.US"
        ]
        for preferred in preferredOrder {
            if let match = list.first(where: { sourceID(of: $0) == preferred }) {
                TISSelectInputSource(match)
                return
            }
        }

        if let fallback = list.first(where: {
            guard let id = sourceID(of: $0) else { return false }
            return !isVietnameseSourceID(id)
        }) {
            TISSelectInputSource(fallback)
        }
    }

    public func restorePreviousSource() {
        guard let savedID = savedSourceID else { return }
        savedSourceID = nil

        let filter: [String: Any] = [
            kTISPropertyInputSourceID as String: savedID
        ]
        guard let listUnmanaged = TISCreateInputSourceList(filter as CFDictionary, false) else {
            return
        }
        let list = listUnmanaged.takeRetainedValue() as? [TISInputSource] ?? []
        if let target = list.first {
            TISSelectInputSource(target)
        }
    }

    private func sourceID(of source: TISInputSource) -> String? {
        guard let rawPtr = TISGetInputSourceProperty(source, kTISPropertyInputSourceID) else {
            return nil
        }
        return Unmanaged<CFString>.fromOpaque(rawPtr).takeUnretainedValue() as String
    }

    private func isASCIICapable(_ source: TISInputSource) -> Bool {
        guard let rawPtr = TISGetInputSourceProperty(source, kTISPropertyInputSourceIsASCIICapable) else {
            return false
        }
        return CFBooleanGetValue(Unmanaged<CFBoolean>.fromOpaque(rawPtr).takeUnretainedValue())
    }

    private func isVietnameseSourceID(_ id: String) -> Bool {
        let lower = id.lowercased()
        return lower.contains("vietnamese") || lower.contains("telex") || lower.contains("vni") || lower.contains("unikey")
    }
}
