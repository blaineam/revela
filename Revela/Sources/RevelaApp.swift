import SwiftUI

@main
struct RevelaApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store = RollStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
                .onChange(of: scenePhase) { _, phase in
                    switch phase {
                    case .active:
                        store.developIfReady()
                        ParallaxMotion.shared.resume()
                        SoundEngine.shared.resumeAllLoops()
                        LabRouter.shared.drainSharedInbox()
                    default:
                        ParallaxMotion.shared.pause()
                        SoundEngine.shared.pauseAllLoops()
                    }
                }
                .onOpenURL { url in
                    // Photos handed to Revela from other apps head straight
                    // for the darkroom.
                    LabRouter.shared.receive(url: url)
                }
        }
    }
}
