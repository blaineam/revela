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

    func show(image: UIImage?, player: AVPlayer?, caption: String) {
        self.image = image
        self.player = player
        self.caption = caption
        self.active = true
    }

    func clear() {
        image = nil
        player = nil
        caption = ""
        active = false
    }
}

/// What the television shows: the slide, full-bleed on black, with the
/// gentle lamp warmth. No controls — the phone is the remote.
struct ProjectorScreenView: View {
    @ObservedObject private var projection = ProjectionState.shared

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if projection.active {
                RadialGradient(colors: [Color(red: 1, green: 0.93, blue: 0.78).opacity(0.06), .clear],
                               center: .center, startRadius: 100, endRadius: 900)
                    .ignoresSafeArea()

                if let player = projection.player {
                    PlayerLayerView(player: player)
                        .ignoresSafeArea()
                } else if let image = projection.image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .padding(40)
                }

                VStack {
                    Spacer()
                    Text(projection.caption)
                        .font(Theme.edge(16))
                        .foregroundStyle(Theme.silver.opacity(0.5))
                        .padding(.bottom, 26)
                }
            } else {
                VStack(spacing: 14) {
                    Text("REVELA")
                        .font(Theme.display(44))
                        .foregroundStyle(Theme.amber.opacity(0.7))
                    Text("PROJECTOR NIGHT")
                        .font(Theme.edge(14))
                        .foregroundStyle(Theme.silver.opacity(0.5))
                }
            }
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
