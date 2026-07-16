import SwiftUI

/// Brand palette — dark theme is the darkroom, accents are the safelight.
enum Theme {
    static let darkroom = Color(red: 0x17 / 255, green: 0x12 / 255, blue: 0x10 / 255)
    static let surface = Color(red: 0x20 / 255, green: 0x18 / 255, blue: 0x13 / 255)
    static let amber = Color(red: 0xF0 / 255, green: 0xA6 / 255, blue: 0x3E / 255)
    static let stopBath = Color(red: 0xD0 / 255, green: 0x53 / 255, blue: 0x2F / 255)
    static let silver = Color(red: 0xC8 / 255, green: 0xC4 / 255, blue: 0xBB / 255)
    static let paper = Color(red: 0xF1 / 255, green: 0xE9 / 255, blue: 0xD8 / 255)
    static let ink = Color(red: 0x2B / 255, green: 0x20 / 255, blue: 0x16 / 255)

    /// Typewriter slab for headers — the lab order form voice.
    static func display(_ size: CGFloat) -> Font {
        .custom("AmericanTypewriter-Bold", size: size)
    }

    /// Mono for anything that behaves like a film edge marking.
    static func edge(_ size: CGFloat) -> Font {
        .system(size: size, weight: .medium, design: .monospaced)
    }
}

enum Haptics {
    static func shutter() {
        UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
    }
    static func advance() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
    static func detent() {
        UISelectionFeedbackGenerator().selectionChanged()
    }
}
