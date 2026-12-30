import Foundation

/// Choreography timing. Every timed beat of the rituals (load, mail-off,
/// envelope, box-up, lab scanner, projector intro) goes through `t(_:)`.
/// In a shipping build it hands the delay straight back; only a DEBUG build
/// launched by the UI tests (`-UITestMode`) runs the choreography fast.
enum Choreo {
    static func t(_ seconds: TimeInterval) -> TimeInterval {
        #if DEBUG
        if UITestMode.isOn { return seconds * UITestMode.timeScale }
        #endif
        return seconds
    }
}

#if DEBUG
import UIKit

/// The UI tests' launch mode (`-UITestMode`, DEBUG builds only).
///
/// Makes a launch deterministic and self-contained:
/// - the shelf, ledger and darkroom inbox live in a throwaway sandbox under
///   tmp/, wiped at every launch — never the real Documents;
/// - the app's own UserDefaults domain is cleared (launch-argument values
///   such as `-RVRoute` or `-UITestFixture` still apply);
/// - no Photos delivery, no notification scheduling, no sounds, no camera
///   permission prompt (the camera is a stub that "captures" a bundled
///   print), no rating prompts;
/// - choreography runs at `timeScale`.
///
/// Fixtures (`-UITestFixture <name>`, default `demo`):
///   empty   · nothing on the shelf, lab locked
///   demo    · the screenshot pipeline's demo shelf + staged ledger
///   lab     · demo (the lab is already unlocked there)
///   loaded  · an honest Drugstore 400 roll, 12 exposures, `-UITestFrames N` shot (default 3)
///   casual  · the same, not honest
///   reel    · a Tungsten 500T motion reel, 30 s
///   ready   · a Sungold 200 roll at the lab whose time has come (3 latent frames)
/// `-UITestPlan free` starts as a new customer who has bought nothing (a
/// StoreKitTest session can then sell them things); without it the tests run
/// as someone who has everything.
/// `-UITestFilm <stock>` makes that customer's free film already chosen, and
/// `-UITestRolls N` puts N developed rolls in the ledger.
/// `-UITestInbox N` drops N demo prints into the darkroom's night slot.
enum UITestMode {
    static let isOn = ProcessInfo.processInfo.arguments.contains("-UITestMode")

    static var isFreePlan: Bool { UserDefaults.standard.string(forKey: "UITestPlan") == "free" }

    static var fixture: String {
        UserDefaults.standard.string(forKey: "UITestFixture") ?? "demo"
    }

    /// Choreography speed-up; `-UITestTimeScale x` overrides it for a test
    /// that wants to watch a ritual play.
    static let timeScale: TimeInterval = {
        let custom = UserDefaults.standard.double(forKey: "UITestTimeScale")
        return custom > 0 ? custom : 0.05
    }()

    static let sandbox = FileManager.default.temporaryDirectory
        .appendingPathComponent("RevelaUITest", isDirectory: true)
    static var shelf: URL { sandbox.appendingPathComponent("shelf", isDirectory: true) }
    static var inbox: URL { sandbox.appendingPathComponent("inbox", isDirectory: true) }

    /// Agitation needed in the DEV tray, in radians of circling (46 in the
    /// app; a couple of straight drags across the tray in the tests).
    static var agitationRadians: Double { isOn ? 2.5 : 46 }

    /// A bundled demo print as capture bytes.
    static var demoJPEG: Data? {
        UIImage(named: "DemoPrint0")?.jpegData(compressionQuality: 0.8)
    }

    /// Called first thing from `RevelaApp.init`.
    @MainActor
    static func bootstrap() {
        guard isOn else { return }
        if let id = Bundle.main.bundleIdentifier {
            UserDefaults.standard.removePersistentDomain(forName: id)
        }
        UserDefaults.standard.set(false, forKey: "photos.save")
        UserDefaults.standard.set(false, forKey: "radio.isOn")
        let fm = FileManager.default
        try? fm.removeItem(at: sandbox)
        try? fm.createDirectory(at: shelf, withIntermediateDirectories: true)
        try? fm.createDirectory(at: inbox, withIntermediateDirectories: true)
        let dropped = UserDefaults.standard.integer(forKey: "UITestInbox")
        if dropped > 0, let jpeg = demoJPEG {
            for i in 0..<dropped {
                try? jpeg.write(to: inbox.appendingPathComponent(String(format: "drop-%02d.jpg", i)))
            }
        }
        UIView.setAnimationsEnabled(false)
    }

    /// The test store: an isolated shelf, no Photos, no notifications.
    @MainActor
    static func makeStore() -> RollStore {
        RollStore(directory: shelf, ledger: .shared, defaults: .standard,
                  deliversToPhotos: false, schedulesNotifications: false,
                  access: { RevelaGate.shared.access })
    }

    /// Seeds the fixture named by `-UITestFixture`.
    @MainActor
    static func seed(into store: RollStore) {
        // Launch-argument values arrive as strings; integer(forKey:) parses them.
        let frames = UserDefaults.standard.object(forKey: "UITestFrames") == nil
            ? 3 : UserDefaults.standard.integer(forKey: "UITestFrames")
        if let film = UserDefaults.standard.string(forKey: "UITestFilm") {
            RevelaGate.shared.chooseFreeFilm(FilmStock.stock(for: film))
        }
        let rolls = UserDefaults.standard.integer(forKey: "UITestRolls")
        if rolls > 0 {
            Ledger.shared.stageForScreenshots((0..<rolls).map { _ in
                .rollDeveloped(.init(stockID: "sungold200", frames: 12, honest: true, shotToTheEnd: true,
                                     service: .overnight, isReel: false, carryDays: 1))
            })
        }
        switch fixture {
        case "empty":
            break
        case "loaded":
            adoptLoaded(into: store, stock: "drugstore400", honest: true, frames: frames)
        case "casual":
            adoptLoaded(into: store, stock: "drugstore400", honest: false, frames: frames)
        case "reel":
            let roll = Roll.new(stock: FilmStock.stock(for: "tungsten500t"), capacity: 999,
                                honest: true, audioMode: .silent, service: .rush,
                                reelSeconds: 30)
            makeRollDirectory(for: roll, in: store)
            store.adopt(roll)
        case "ready":
            var roll = Roll.new(stock: FilmStock.stock(for: "sungold200"), capacity: 12,
                                honest: true, audioMode: .silent, service: .rush)
            roll.frames = (1...3).map {
                Frame(id: UUID(), index: $0, capturedAt: Date().addingTimeInterval(-7200),
                      isRaw: false)
            }
            roll.droppedOffAt = Date().addingTimeInterval(-3600)
            roll.status = .atLab(ready: Date().addingTimeInterval(-60))
            writeLatents(for: roll, in: store)
            store.adopt(roll)
            store.developIfReady()
        default:   // demo, lab
            ScreenshotStage.seedDemo(into: store)
        }
    }

    @MainActor
    private static func adoptLoaded(into store: RollStore, stock: String, honest: Bool,
                                    frames: Int) {
        var roll = Roll.new(stock: FilmStock.stock(for: stock), capacity: 12, honest: honest,
                            audioMode: .silent, service: .rush)
        if frames > 0 {
            roll.frames = (1...min(frames, 11)).map {
                Frame(id: UUID(), index: $0, capturedAt: Date(), isRaw: false)
            }
        }
        makeRollDirectory(for: roll, in: store)
        writeLatents(for: roll, in: store)
        store.adopt(roll)
    }

    /// A loaded roll's folder exists from the moment it's loaded
    /// (`RollStore.loadRoll` makes it); fixtures adopt rolls directly.
    @MainActor
    private static func makeRollDirectory(for roll: Roll, in store: RollStore) {
        let probe = Frame(id: UUID(), index: 1, capturedAt: Date(), isRaw: false)
        try? FileManager.default.createDirectory(
            at: store.latentURL(roll, frame: probe).deletingLastPathComponent(),
            withIntermediateDirectories: true)
    }

    @MainActor
    private static func writeLatents(for roll: Roll, in store: RollStore) {
        guard let jpeg = demoJPEG else { return }
        for frame in roll.frames {
            let url = store.latentURL(roll, frame: frame)
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                     withIntermediateDirectories: true)
            try? jpeg.write(to: url)
        }
    }
}
#endif
