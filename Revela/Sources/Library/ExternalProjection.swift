import SwiftUI
import AVFoundation
import UIKit

/// What's currently on the big screen. The projector room feeds this; any
/// connected external display (AirPlay or cable) renders it.
@MainActor
final class ProjectionState: ObservableObject {
    static let shared = ProjectionState()
    @Published var image: UIImage?
    @Published var player: AVPlayer?
    @Published var caption: String = ""
    @Published var active = false
    /// True while an external display scene (AirPlay Screen Mirroring or a
    /// cable) is actually connected and showing the projector screen.
    @Published var externalConnected = false
    private init() {}

    /// Bumped on every slide change so the big screen can crossfade.
    @Published var slideTick = 0

    func show(image: UIImage?, player: AVPlayer?, caption: String) {
        self.image = image
        self.player = player
        self.caption = caption
        self.active = true
        slideTick += 1
        // A slide actually reaching a second screen is the achievement — a
        // display merely being plugged in is not.
        if externalConnected { Ledger.shared.record(.televisionNight) }
    }

    func clear() {
        image = nil
        player = nil
        caption = ""
        active = false
    }
}

/// What the television shows: a REAL projection. The screen lights white,
/// settles to a muted warm gray, dust drifts through the beam, and the
/// slide blooms in. No labels, no chrome — the phone is the remote.
struct ProjectorScreenView: View {
    @ObservedObject private var projection = ProjectionState.shared
    /// The lamp's arrival: a hot white sheet that settles down.
    @State private var lampLit = false
    @State private var settled = false

    var body: some View {
        ZStack {
            // The screen fabric: projector white, NEVER black
            Color(red: 0.94, green: 0.93, blue: 0.89)
                .ignoresSafeArea()

            // Settling: the hot first flash dims to a muted, watchable gray
            Color(red: 0.32, green: 0.31, blue: 0.29)
                .ignoresSafeArea()
                .opacity(settled ? 0.72 : (lampLit ? 0.15 : 0.62))

            // The beam's bloom, breathing gently
            BeamBloom()

            // The slide, floating in the beam — crossfading between frames
            Group {
                if let player = projection.player {
                    PlayerLayerView(player: player)
                        .padding(50)
                        .shadow(color: .black.opacity(0.25), radius: 30)
                } else if let image = projection.image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .padding(60)
                        .shadow(color: .black.opacity(0.25), radius: 30)
                }
            }
            .id(projection.slideTick)
            .transition(.opacity.combined(with: .scale(scale: 1.015)))
            .animation(.easeInOut(duration: 0.55), value: projection.slideTick)
            .opacity(settled ? 1 : 0)

            // Dust motes drifting through the light
            DustField()
                .allowsHitTesting(false)

            // Projector flicker: the faint pulse of a real lamp
            LampFlicker()
                .allowsHitTesting(false)

            // Soft vignette, like a screen in a dim room
            RadialGradient(colors: [.clear, .black.opacity(0.34)],
                           center: .center, startRadius: 300, endRadius: 1100)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
        .onAppear {
            // The sheet lights hot-white…
            withAnimation(.easeOut(duration: 0.5)) { lampLit = true }
            // …then settles into the muted gray of a running projector.
            withAnimation(.easeInOut(duration: 1.6).delay(0.7)) { settled = true }
        }
    }
}

/// The lamp's bloom on the fabric, breathing very slowly.
private struct BeamBloom: View {
    @State private var breathe = false

    var body: some View {
        RadialGradient(colors: [Color(red: 1, green: 0.98, blue: 0.92).opacity(breathe ? 0.34 : 0.26),
                                .clear],
                       center: .init(x: 0.5, y: 0.46),
                       startRadius: 60, endRadius: 950)
            .ignoresSafeArea()
            .blendMode(.screen)
            .onAppear {
                withAnimation(.easeInOut(duration: 4.2).repeatForever(autoreverses: true)) {
                    breathe = true
                }
            }
    }
}

/// Dust caught in the beam: slow, weightless, endless.
private struct DustField: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20.0)) { timeline in
            Canvas { context, size in
                let t = timeline.date.timeIntervalSinceReferenceDate
                var rng: UInt64 = 0x0DDB1A5E5
                func next() -> Double {
                    rng = rng &* 6364136223846793005 &+ 1442695040888963407
                    return Double(rng >> 33) / Double(UInt32.max)
                }
                for i in 0..<46 {
                    let seedX = next(), seedY = next(), seedS = next(), seedP = next()
                    let speed = 8.0 + seedS * 16
                    let drift = (t * speed + seedY * 1200)
                        .truncatingRemainder(dividingBy: Double(size.height) + 60) - 30
                    let x = seedX * size.width
                        + sin(t * (0.3 + seedP * 0.4) + Double(i)) * 24
                    let y = Double(size.height) - drift
                    let r = 0.8 + seedS * 2.2
                    let alpha = 0.05 + seedP * 0.10
                    context.fill(
                        Path(ellipseIn: CGRect(x: x, y: y, width: r * 2, height: r * 2)),
                        with: .color(.white.opacity(alpha)))
                }
            }
        }
        .ignoresSafeArea()
        .blendMode(.screen)
    }
}

/// The barely-there brightness waver of a projector lamp.
private struct LampFlicker: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 12.0)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let wave = sin(t * 9.3) * 0.5 + sin(t * 23.7) * 0.5
            Color.white
                .opacity(0.012 + 0.012 * wave)
                .ignoresSafeArea()
                .blendMode(.screen)
        }
    }
}

/// Routes external display sessions (AirPlay screen, cable) to the
/// projector screen instead of mirroring.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     configurationForConnecting session: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        if session.role == .windowExternalDisplayNonInteractive {
            let config = UISceneConfiguration(name: "Projection", sessionRole: session.role)
            config.delegateClass = ExternalSceneDelegate.self
            return config
        }
        return UISceneConfiguration(name: nil, sessionRole: session.role)
    }
}

final class ExternalSceneDelegate: NSObject, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
               options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = UIHostingController(rootView: ProjectorScreenView())
        window.isHidden = false
        self.window = window
        Task { @MainActor in ProjectionState.shared.externalConnected = true }
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        window = nil
        Task { @MainActor in ProjectionState.shared.externalConnected = false }
    }
}
