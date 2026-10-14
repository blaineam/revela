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

/// The window's physical side insets. On iPhone Duo (both panels) the OS
/// draws its clock + Wi-Fi ring down the trailing edge and reports that
/// column as a trailing safe-area inset; landscape notch phones report
/// theirs the same way. Scenery laid out from a safe-area-sized geometry
/// (paged TabViews, GeometryReaders that don't ignore the safe area)
/// stops short of the glass, leaving a black strip. Scenery uses these to
/// overscan to the physical edge; controls and text never do. Both are 0 on
/// portrait iPhone/iPad, so those layouts are unchanged.
enum WindowInsets {
    private static var window: UIWindow? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)
    }
    static var leading: CGFloat { window?.safeAreaInsets.left ?? 0 }
    static var trailing: CGFloat { window?.safeAreaInsets.right ?? 0 }
}

extension View {
    /// Keeps controls out from under the Duo's cutout/status block. For a
    /// frame that already excludes the reported trailing inset (safe-area
    /// respecting), adds the extra the larger drawn block needs; for a frame
    /// that runs to the glass (`reachesEdge`), keeps everything inside the
    /// block's width from the physical edge.
    func clearOfStatusColumn(reachesEdge: Bool = false, base: CGFloat = 0) -> some View {
        let inset = WindowInsets.trailing
        let pad: CGFloat = reachesEdge
            ? (inset > 0 ? max(base, CameraView.statusColumnWidth) : base)
            : base + CameraView.trailingStatusExtra(reportedInset: inset)
        return padding(.trailing, pad)
    }

    /// Lets scenery (walls, floors, benches, wires) run out to both
    /// physical side edges. Never use on controls or text.
    func bleedSideInsets() -> some View {
        padding(.leading, -WindowInsets.leading)
            .padding(.trailing, -WindowInsets.trailing)
    }

    /// Like `bleedSideInsets`, for a piece already inset by `base` points
    /// of ordinary padding (e.g. a shelf plank in a padded column): bleeds
    /// all the way to the glass only when a side inset exists.
    func bleedTrailingPastPadding(_ base: CGFloat) -> some View {
        padding(.trailing, WindowInsets.trailing > 0 ? -(base + WindowInsets.trailing) : 0)
    }
}

import CoreHaptics

/// The taptic voice of the hardware: transients for clicks and detents,
/// continuous textures for anything the finger drags through.
enum Haptics {
    private static var engine: CHHapticEngine? = {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return nil }
        let engine = try? CHHapticEngine()
        engine?.resetHandler = { try? engine?.start() }
        try? engine?.start()
        return engine
    }()
    private static var slider: CHHapticAdvancedPatternPlayer?

    static func transient(intensity: Float, sharpness: Float) {
        guard let engine else {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred(intensity: CGFloat(intensity))
            return
        }
        let event = CHHapticEvent(eventType: .hapticTransient, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
        ], relativeTime: 0)
        if let pattern = try? CHHapticPattern(events: [event], parameters: []),
           let player = try? engine.makePlayer(with: pattern) {
            try? engine.start()
            try? player.start(atTime: 0)
        }
    }

    static func shutter() { transient(intensity: 1.0, sharpness: 0.65) }
    static func advance() { transient(intensity: 0.8, sharpness: 0.45) }
    static func detent() { transient(intensity: 0.5, sharpness: 0.9) }
    static func soft() { transient(intensity: 0.32, sharpness: 0.25) }

    /// Start a drag texture: a quiet continuous rumble the finger rides.
    static func beginSlide() {
        guard let engine else { return }
        let event = CHHapticEvent(eventType: .hapticContinuous, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.18),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.3),
        ], relativeTime: 0, duration: 30)
        if let pattern = try? CHHapticPattern(events: [event], parameters: []),
           let player = try? engine.makeAdvancedPlayer(with: pattern) {
            try? engine.start()
            try? player.start(atTime: 0)
            slider = player
        }
    }

    /// Ride the texture with the gesture (0…1).
    static func updateSlide(intensity: Float, sharpness: Float = 0.3) {
        try? slider?.sendParameters([
            CHHapticDynamicParameter(parameterID: .hapticIntensityControl,
                                     value: max(0, min(1, intensity)), relativeTime: 0),
            CHHapticDynamicParameter(parameterID: .hapticSharpnessControl,
                                     value: sharpness, relativeTime: 0),
        ], atTime: 0)
    }

    static func endSlide() {
        try? slider?.stop(atTime: 0)
        slider = nil
    }
}
