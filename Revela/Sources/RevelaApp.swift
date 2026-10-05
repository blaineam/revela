import SwiftUI
import MillerKit

@main
struct RevelaApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store = RollStore()
    // .utility gates: 10 launches / 7 days / 3 developed rolls. Revela is
    // deliberately slow — a roll takes real time to come back — so the gates
    // are the patient ones.
    @StateObject private var rating = RatingManager(gates: .utility)
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
                .environmentObject(rating)
                .task { rating.recordLaunch() }
                // Prints from before identities were written at encode time
                // get theirs, once, in the background.
                .task { store.backfillPrintIdentitiesIfNeeded() }
                // A developed roll is the payoff this app is built around.
                .onChange(of: store.rollsDeveloped) { _, _ in
                    rating.recordSignificantAction()
                }
                .requestReviewAfterSuccess(rating, when: store.rollsDeveloped > 0)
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
                    // Photos handed to Revela from other apps, and the share
                    // extension's knock, both head straight for the darkroom.
                    LabRouter.shared.handle(url: url)
                }
        }
    }
}
