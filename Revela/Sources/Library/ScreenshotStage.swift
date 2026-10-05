#if DEBUG
import SwiftUI
import AVFoundation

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
        // The UI tests bring their own fixtures (and the demo shelf is one).
        if UITestMode.isOn {
            UITestMode.seed(into: store)
            return
        }
        guard isDemo else { return }
        seedDemo(into: store)
    }

    /// The demo shelf itself — the screenshot pipeline's, and the UI
    /// tests' `demo` fixture.
    static func seedDemo(into store: RollStore) {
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

        var box = makeRoll("sungold200", frames: 6, status: .developed,
                           opened: true,
                           received: Date().addingTimeInterval(-172_800))
        let envelope = makeRoll("chrome64", frames: 4, status: .developed,
                                opened: false,
                                received: Date().addingTimeInterval(-3600))
        let waiting = makeRoll("velvet50", frames: 0,
                               status: .atLab(ready: Date().addingTimeInterval(2400)),
                               opened: false, received: nil)

        // The box's last frame is a movie, so the stack scene shows the
        // film strip with its sprocket rails (a synthesized Ken Burns pan
        // over a bundled print — still zero PII).
        let movieFrame = Frame(id: UUID(), index: box.frames.count + 1,
                               capturedAt: Date().addingTimeInterval(-1800),
                               isRaw: false, isVideo: true, duration: 2.5)
        box.frames.append(movieFrame)

        for roll in [box, envelope] {
            for (i, frame) in roll.frames.enumerated() {
                let url = store.developedURL(roll, frame: frame)
                try? FileManager.default.createDirectory(
                    at: url.deletingLastPathComponent(),
                    withIntermediateDirectories: true)
                if frame.isVideo {
                    synthesizeDemoMovie(to: url)
                } else {
                    try? prints[i % prints.count].write(to: url)
                }
            }
        }
        store.adopt(waiting)
        store.adopt(envelope)
        store.adopt(box)

        PetHousehold.shared.syncWithProgress(developedRolls: 4)
        stageLedger()
    }

    /// A ledger part-way through: some entries filed, some still pencil, so
    /// the page shows both states. Demo-only — a real ledger is only ever
    /// written by real use.
    private static var ledgerStaged = false

    static func stageLedger() {
        guard !ledgerStaged else { return }
        ledgerStaged = true
        let roll = LedgerEvent.RollRecord(stockID: "sungold200", frames: 24,
                                          honest: true, shotToTheEnd: true,
                                          service: .sendAway, isReel: false,
                                          carryDays: 5)
        var events: [LedgerEvent] = [.darkroomFound, .trayAgitatedInFull,
                                     .handDeveloped(stockID: "portrait400", frames: 4),
                                     .projectorRunCompleted,
                                     .petsRegistered(total: 2)]
        for _ in 0..<5 { events.append(.rollDeveloped(roll)) }
        for stock in ["chrome25", "chrome64", "velvet50", "panchro400"] {
            events.append(.rollDeveloped(LedgerEvent.RollRecord(
                stockID: stock, frames: 12, honest: false, shotToTheEnd: false,
                service: .rush, isReel: false, carryDays: 1)))
        }
        Ledger.shared.stageForScreenshots(events)
    }

    /// The first developed, opened roll — the demo photo box.
    static func demoBox(in store: RollStore) -> Roll? {
        store.rolls.first { $0.status == .developed && $0.opened }
    }

    /// The arrived, still-sealed envelope.
    static func demoEnvelope(in store: RollStore) -> Roll? {
        store.rolls.first { $0.status == .developed && !$0.opened }
    }

    /// A tiny portrait movie — a slow Ken Burns drift over a bundled print —
    /// written synchronously so the file exists before the first frame
    /// renders. Demo-only; a couple of seconds at 720p is instant.
    static func synthesizeDemoMovie(to url: URL) {
        guard !FileManager.default.fileExists(atPath: url.path),
              let source = UIImage(named: "DemoPrint0")?.cgImage else { return }
        let size = CGSize(width: 720, height: 1280)
        let fps = 24, seconds = 2.5
        let total = Int(seconds * Double(fps))

        guard let writer = try? AVAssetWriter(outputURL: url, fileType: .mov) else { return }
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: size.width,
            AVVideoHeightKey: size.height,
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: size.width,
                kCVPixelBufferHeightKey as String: size.height,
            ])
        writer.add(input)
        guard writer.startWriting() else { return }
        writer.startSession(atSourceTime: .zero)

        // Plain bounded loop, no ready-callback choreography: a demo this
        // small never backs the writer up for more than a few milliseconds,
        // and the callback dance is how the first version deadlocked launch.
        for i in 0..<total {
            var spins = 0
            while !input.isReadyForMoreMediaData {
                usleep(2000)
                spins += 1
                if spins > 1500 { return }   // ~3 s: give up, never hang launch
            }
            guard let pool = adaptor.pixelBufferPool else { return }
            var buffer: CVPixelBuffer?
            CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer)
            guard let buffer else { return }
            CVPixelBufferLockBaseAddress(buffer, [])
            if let ctx = CGContext(
                data: CVPixelBufferGetBaseAddress(buffer),
                width: Int(size.width), height: Int(size.height),
                bitsPerComponent: 8,
                bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue
                    | CGImageAlphaInfo.premultipliedFirst.rawValue) {
                // Slow drift: fill the portrait frame, creep upward.
                let p = CGFloat(i) / CGFloat(total)
                let scale = max(size.width / CGFloat(source.width),
                                size.height / CGFloat(source.height)) * (1.06 + 0.06 * p)
                let w = CGFloat(source.width) * scale
                let h = CGFloat(source.height) * scale
                ctx.draw(source, in: CGRect(x: (size.width - w) / 2,
                                            y: (size.height - h) / 2 - 30 * p,
                                            width: w, height: h))
            }
            CVPixelBufferUnlockBaseAddress(buffer, [])
            adaptor.append(buffer, withPresentationTime:
                CMTime(value: CMTimeValue(i), timescale: CMTimeScale(fps)))
        }
        input.markAsFinished()
        let done = DispatchSemaphore(value: 0)
        writer.finishWriting { done.signal() }
        done.wait()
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
