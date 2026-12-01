import Foundation

public enum KeyMap {
    /// Maps macOS Carbon/Quartz virtual keycodes (`kCGKeyboardEventKeycode`)
    /// to USB HID Usage IDs (Keyboard/Keypad Page 0x07).
    public static let macKeycodeToHID: [UInt16: UInt8] = [
        // Letters A-Z
        0x00: 0x04, // A
        0x0B: 0x05, // B
        0x08: 0x06, // C
        0x02: 0x07, // D
        0x0E: 0x08, // E
        0x03: 0x09, // F
        0x05: 0x0A, // G
        0x04: 0x0B, // H
        0x22: 0x0C, // I
        0x26: 0x0D, // J
        0x28: 0x0E, // K
        0x25: 0x0F, // L
        0x2E: 0x10, // M
        0x2D: 0x11, // N
        0x1F: 0x12, // O
        0x23: 0x13, // P
        0x0C: 0x14, // Q
        0x0F: 0x15, // R
        0x01: 0x16, // S
        0x11: 0x17, // T
        0x20: 0x18, // U
        0x09: 0x19, // V
        0x0D: 0x1A, // W
        0x07: 0x1B, // X
        0x10: 0x1C, // Y
        0x06: 0x1D, // Z

        // Top row numbers 1-0
        0x12: 0x1E, // 1
        0x13: 0x1F, // 2
        0x14: 0x20, // 3
        0x15: 0x21, // 4
        0x17: 0x22, // 5
        0x16: 0x23, // 6
        0x1A: 0x24, // 7
        0x1C: 0x25, // 8
        0x19: 0x26, // 9
        0x1D: 0x27, // 0

        // Control & punctuation
        0x24: 0x28, // Return / Enter
        0x35: 0x29, // Escape
        0x33: 0x2A, // Backspace (Delete)
        0x30: 0x2B, // Tab
        0x31: 0x2C, // Space
        0x1B: 0x2D, // -
        0x18: 0x2E, // =
        0x21: 0x2F, // [
        0x1E: 0x30, // ]
        0x2A: 0x31, // \
        0x29: 0x33, // ;
        0x27: 0x34, // '
        0x32: 0x35, // `
        0x2B: 0x36, // ,
        0x2F: 0x37, // .
        0x2C: 0x38, // /
        0x39: 0x39, // Caps Lock

        // Function keys F1-F12
        0x7A: 0x3A, // F1
        0x78: 0x3B, // F2
        0x63: 0x3C, // F3
        0x76: 0x3D, // F4
        0x60: 0x3E, // F5
        0x61: 0x3F, // F6
        0x62: 0x40, // F7
        0x64: 0x41, // F8
        0x65: 0x42, // F9
        0x6D: 0x43, // F10
        0x67: 0x44, // F11
        0x6F: 0x45, // F12

        // Navigation
        0x73: 0x4A, // Home
        0x74: 0x4B, // Page Up
        0x75: 0x4C, // Forward Delete
        0x77: 0x4D, // End
        0x79: 0x4E, // Page Down
        0x7C: 0x4F, // Right Arrow
        0x7B: 0x50, // Left Arrow
        0x7D: 0x51, // Down Arrow
        0x7E: 0x52, // Up Arrow

        // Numpad
        0x47: 0x53, // Num Lock / Clear
        0x4B: 0x54, // Keypad /
        0x43: 0x55, // Keypad *
        0x4E: 0x56, // Keypad -
        0x45: 0x57, // Keypad +
        0x4C: 0x58, // Keypad Enter
        0x53: 0x59, // Keypad 1
        0x54: 0x5A, // Keypad 2
        0x55: 0x5B, // Keypad 3
        0x56: 0x5C, // Keypad 4
        0x57: 0x5D, // Keypad 5
        0x58: 0x5E, // Keypad 6
        0x59: 0x5F, // Keypad 7
        0x5B: 0x60, // Keypad 8
        0x5C: 0x61, // Keypad 9
        0x52: 0x62, // Keypad 0
        0x41: 0x63  // Keypad .
    ]

    public static func hidCode(for macKeycode: UInt16) -> UInt8? {
        macKeycodeToHID[macKeycode]
    }

    public struct HIDKeystroke: Equatable {
        public let keycode: UInt8
        public let modifier: UInt8

        public init(keycode: UInt8, modifier: UInt8 = 0) {
            self.keycode = keycode
            self.modifier = modifier
        }
    }

    private static let punctuationKeystrokes: [Character: HIDKeystroke] = [
        " ": HIDKeystroke(keycode: 0x2C),
        "\t": HIDKeystroke(keycode: 0x2B),
        "\n": HIDKeystroke(keycode: 0x28),
        "\r": HIDKeystroke(keycode: 0x28),
        "\r\n": HIDKeystroke(keycode: 0x28),
        "!": HIDKeystroke(keycode: 0x1E, modifier: 0x02),
        "@": HIDKeystroke(keycode: 0x1F, modifier: 0x02),
        "#": HIDKeystroke(keycode: 0x20, modifier: 0x02),
        "$": HIDKeystroke(keycode: 0x21, modifier: 0x02),
        "%": HIDKeystroke(keycode: 0x22, modifier: 0x02),
        "^": HIDKeystroke(keycode: 0x23, modifier: 0x02),
        "&": HIDKeystroke(keycode: 0x24, modifier: 0x02),
        "*": HIDKeystroke(keycode: 0x25, modifier: 0x02),
        "(": HIDKeystroke(keycode: 0x26, modifier: 0x02),
        ")": HIDKeystroke(keycode: 0x27, modifier: 0x02),
        "-": HIDKeystroke(keycode: 0x2D),
        "_": HIDKeystroke(keycode: 0x2D, modifier: 0x02),
        "=": HIDKeystroke(keycode: 0x2E),
        "+": HIDKeystroke(keycode: 0x2E, modifier: 0x02),
        "[": HIDKeystroke(keycode: 0x2F),
        "{": HIDKeystroke(keycode: 0x2F, modifier: 0x02),
        "]": HIDKeystroke(keycode: 0x30),
        "}": HIDKeystroke(keycode: 0x30, modifier: 0x02),
        "\\": HIDKeystroke(keycode: 0x31),
        "|": HIDKeystroke(keycode: 0x31, modifier: 0x02),
        ";": HIDKeystroke(keycode: 0x33),
        ":": HIDKeystroke(keycode: 0x33, modifier: 0x02),
        "'": HIDKeystroke(keycode: 0x34),
        "\"": HIDKeystroke(keycode: 0x34, modifier: 0x02),
        "`": HIDKeystroke(keycode: 0x35),
        "~": HIDKeystroke(keycode: 0x35, modifier: 0x02),
        ",": HIDKeystroke(keycode: 0x36),
        "<": HIDKeystroke(keycode: 0x36, modifier: 0x02),
        ".": HIDKeystroke(keycode: 0x37),
        ">": HIDKeystroke(keycode: 0x37, modifier: 0x02),
        "/": HIDKeystroke(keycode: 0x38),
        "?": HIDKeystroke(keycode: 0x38, modifier: 0x02)
    ]

    /// Maps an ASCII character (US QWERTY) to USB HID keycode + Shift modifier.
    public static func hidKeystroke(for character: Character) -> HIDKeystroke? {
        if let mapped = punctuationKeystrokes[character] {
            return mapped
        }
        guard character.unicodeScalars.count == 1,
              let scalar = character.unicodeScalars.first,
              scalar.isASCII else {
            return nil
        }
        let value = UInt8(scalar.value)
        if value >= 0x61 && value <= 0x7A { // 'a'...'z'
            return HIDKeystroke(keycode: 0x04 + (value - 0x61))
        }
        if value >= 0x41 && value <= 0x5A { // 'A'...'Z'
            return HIDKeystroke(keycode: 0x04 + (value - 0x41), modifier: 0x02)
        }
        if value >= 0x31 && value <= 0x39 { // '1'...'9'
            return HIDKeystroke(keycode: 0x1E + (value - 0x31))
        }
        if value == 0x30 { // '0'
            return HIDKeystroke(keycode: 0x27)
        }
        return nil
    }

    /// Returns true if all characters in `text` can be typed directly via US QWERTY HID keystrokes.
    public static func isPureASCII(_ text: String) -> Bool {
        for scalar in text.unicodeScalars {
            let v = scalar.value
            let isAllowedControl = (v == 0x09 || v == 0x0A || v == 0x0D)
            let isPrintableASCII = (v >= 0x20 && v <= 0x7E)
            if !isAllowedControl && !isPrintableASCII {
                return false
            }
        }
        return true
    }

    /// Builds a pure-ASCII PowerShell command that writes arbitrary UTF-8 (e.g. Vietnamese, emoji)
    /// into the Windows clipboard via Base64 decoding without escaping hazards.
    public static func buildWindowsSetClipboardCommand(for text: String) -> String {
        let b64 = Data(text.utf8).base64EncodedString()
        return "powershell -NoProfile -NonInteractive -WindowStyle Hidden -Command \"$t=[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('\(b64)'));Set-Clipboard -Value $t\""
    }
}
