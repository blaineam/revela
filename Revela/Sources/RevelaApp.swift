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
                    if phase == .active {
                        store.developIfReady()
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
