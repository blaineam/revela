import SwiftUI
import MillerKit
import MillerSuite

@main
struct RevelaApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store = RevelaApp.makeStore()
    // .utility gates: 10 launches / 7 days / 3 developed rolls. Revela is
    // deliberately slow — a roll takes real time to come back — so the gates
    // are the patient ones.
    @StateObject private var rating = RatingManager(gates: .utility)
    @Environment(\.scenePhase) private var scenePhase

    init() {
        #if DEBUG
        UITestMode.bootstrap()
        #endif
    }

    /// The real shelf in Documents — or, for a DEBUG build launched by the
    /// UI tests, an isolated throwaway one.
    @MainActor
    static func makeStore() -> RollStore {
        #if DEBUG
        if UITestMode.isOn { return UITestMode.makeStore() }
        #endif
        return RollStore()
    }

    /// Rating prompts never interrupt a UI test.
    private static var asksForRatings: Bool {
        #if DEBUG
        return !UITestMode.isOn
        #else
        return true
        #endif
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .suiteOffer(PlansOffer.center) { RevelaPlansView() }
                .environmentObject(store)
                .environmentObject(rating)
                .task { if Self.asksForRatings { rating.recordLaunch() } }
                // Prints from before identities were written at encode time
                // get theirs, once, in the background.
                .task { store.backfillPrintIdentitiesIfNeeded() }
                // What this person has: their own purchases, a plan from any of
                // the apps, or having bought Revela before it was free.
                .task { await RevelaShop.shared.start() }
                // A developed roll is the payoff this app is built around.
                .onChange(of: store.rollsDeveloped) { _, _ in
                    if Self.asksForRatings { rating.recordSignificantAction() }
                }
                .requestReviewAfterSuccess(rating, when: Self.asksForRatings && store.rollsDeveloped > 0 && PlansOffer.center.mayAskForReview)
                .preferredColorScheme(.dark)
                .onChange(of: scenePhase) { _, phase in
                    switch phase {
                    case .active:
                        store.developIfReady()
                        ParallaxMotion.shared.resume()
                        SoundEngine.shared.resumeAllLoops()
                        LabRouter.shared.drainSharedInbox()
                        // A plan may have been bought in another app meanwhile.
                        Task { await RevelaShop.shared.refresh() }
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
