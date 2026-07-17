#if DEBUG
import SwiftUI

/// The screenshot pipeline's stagehand: `-RVRoute <screen>` drives which
/// scene is on screen, and the `RVDemo` default seeds deterministic demo
/// content. Everything shown is bundled art — zero user data, zero PII.
@MainActor
enum ScreenshotStage {
    static var route: String? {
        UserDefaults.standard.string(forKey: "RVRoute")
    }

    static var isDemo: Bool {
        UserDefaults.standard.bool(forKey: "RVDemo")
    }

    /// The bundled demo prints (already public on the app's site — no PII),
    /// cycled so boxes and slides show variety instead of one dark frame.
    static var demoPrints: [Data] {
        (0..<6).compactMap {
            UIImage(named: "DemoPrint\($0)")?.jpegData(compressionQuality: 0.9)
        }
    }

    /// Build the demo shelf: a box of prints, an arrived envelope, a roll
    /// still at the lab — all developed from the bundled demo frame.
    static func seed(into store: RollStore) {
        guard isDemo else { return }
        UserDefaults.standard.set(true, forKey: "labUnlockedOnce")
        RadioState.shared.isOn = false

        // The camera scene wants a loaded roll; every OTHER scene must not
        // have one, or the root view puts the finder over the whole app.
        if route == "camera" {
            if !store.rolls.contains(where: { $0.status == .loaded }) {
                store.adopt(makeRoll("drugstore400", frames: 7, status: .loaded,
                                     opened: true, received: nil))
            }
        } else {
            for roll in store.rolls where roll.status == .loaded {
                store.deleteRoll(rollID: roll.id, alsoLibrary: false)
            }
        }

        let prints = demoPrints
        guard !store.rolls.contains(where: { $0.stockID == "sungold200" }),
              !prints.isEmpty else { return }

        let box = makeRoll("sungold200", frames: 6, status: .developed,
                           opened: true,
                           received: Date().addingTimeInterval(-172_800))
        let envelope = makeRoll("chrome64", frames: 4, status: .developed,
                                opened: false,
                                received: Date().addingTimeInterval(-3600))
        let waiting = makeRoll("velvet50", frames: 0,
                               status: .atLab(ready: Date().addingTimeInterval(2400)),
                               opened: false, received: nil)

        for roll in [box, envelope] {
            for (i, frame) in roll.frames.enumerated() {
                let url = store.developedURL(roll, frame: frame)
                try? FileManager.default.createDirectory(
                    at: url.deletingLastPathComponent(),
                    withIntermediateDirectories: true)
                try? prints[i % prints.count].write(to: url)
            }
        }
        store.adopt(waiting)
        store.adopt(envelope)
        store.adopt(box)

        PetHousehold.shared.syncWithProgress(developedRolls: 4)
    }

    /// The first developed, opened roll — the demo photo box.
    static func demoBox(in store: RollStore) -> Roll? {
        store.rolls.first { $0.status == .developed && $0.opened }
    }

    /// The arrived, still-sealed envelope.
    static func demoEnvelope(in store: RollStore) -> Roll? {
        store.rolls.first { $0.status == .developed && !$0.opened }
    }

    private static func makeRoll(_ stockID: String, frames: Int,
                                 status: Roll.Status, opened: Bool,
                                 received: Date?) -> Roll {
        var roll = Roll(id: UUID(), stockID: stockID, capacity: 24,
                        honest: true, audioMode: .silent, service: .rush,
                        loadedAt: Date().addingTimeInterval(-260_000),
                        status: status,
                        frames: frames == 0 ? [] : (1...frames).map { i in
                            Frame(id: UUID(), index: i,
                                  capturedAt: Date().addingTimeInterval(Double(i) * -3600),
                                  isRaw: false)
                        })
        roll.opened = opened
        roll.receivedAt = received
        return roll
    }
}
#endif
