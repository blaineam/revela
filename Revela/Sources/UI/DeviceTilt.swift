import SwiftUI
import UIKit

/// The interface is a fixed camera body, but labels and dials politely turn
/// to face the photographer — the same trick Apple's Camera uses.
@MainActor
final class DeviceTilt: ObservableObject {
    static let shared = DeviceTilt()

    @Published private(set) var angle: Double = 0

    private init() {
        UIDevice.current.beginGeneratingDeviceOrientationNotifications()
        NotificationCenter.default.addObserver(
            forName: UIDevice.orientationDidChangeNotification,
            object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        refresh()
    }

    private func refresh() {
        switch UIDevice.current.orientation {
        case .landscapeLeft: angle = 90      // top of phone to the left
        case .landscapeRight: angle = -90
        case .portraitUpsideDown: angle = 180
        case .portrait: angle = 0
        default: break                        // face up/down: keep last
        }
    }
}

/// Turns a control's face to match how the photographer is holding the body.
struct TiltRotated: ViewModifier {
    @ObservedObject private var tilt = DeviceTilt.shared

    func body(content: Content) -> some View {
        content
            .rotationEffect(.degrees(tilt.angle))
            .animation(.spring(duration: 0.4, bounce: 0.25), value: tilt.angle)
    }
}

extension View {
    func tiltRotated() -> some View { modifier(TiltRotated()) }
}
