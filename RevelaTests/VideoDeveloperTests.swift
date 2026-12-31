import XCTest
import AVFoundation
import ImageIO
@testable import Revela

/// Motion reels through the stock pipeline, and frame rotation.
final class VideoDeveloperTests: XCTestCase {

    private var dir: URL!

    override func setUpWithError() throws {
        dir = try Fixtures.tempDirectory()
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: dir)
    }

    private func durationSeconds(_ url: URL) async throws -> Double {
        try await AVURLAsset(url: url).load(.duration).seconds
    }

    func test_aSilentReelDevelopsWithItsIdentityAndNoSound() async throws {
        let input = dir.appendingPathComponent("latent-01.mov")
        let output = dir.appendingPathComponent("frame-01.mov")
        try await Fixtures.writeMovie(to: input, width: 64, height: 48, frames: 24, fps: 24,
                                      withAudio: true)
        let json = #"{"app":"revela","v":1,"marker":"reel-under-test"}"#

        try await VideoDeveloper.develop(input: input, output: output,
                                         stock: FilmStock.stock(for: "motion8"),
                                         audio: .silent, identityJSON: json)

        let asset = AVURLAsset(url: output)
        let video = try await asset.loadTracks(withMediaType: .video)
        XCTAssertEqual(video.count, 1)
        let size = try await video[0].load(.naturalSize)
        XCTAssertEqual(size, CGSize(width: 64, height: 48))
        let audio = try await asset.loadTracks(withMediaType: .audio)
        XCTAssertTrue(audio.isEmpty, "home movies never had sound")
        let inDur = try await durationSeconds(input)
        let outDur = try await durationSeconds(output)
        XCTAssertEqual(outDur, inDur, accuracy: 1.0 / 24 + 0.001, "duration kept to a frame")

        let metadata = try await asset.load(.metadata)
        var found = false
        for item in metadata {
            if let s = try? await item.load(.stringValue), s == json { found = true }
        }
        XCTAssertTrue(found, "the reel carries its identity for the Photos archive")
        XCTAssertTrue(FileManager.default.fileExists(atPath: input.path),
                      "the developer never deletes its negative — the store does, on success")
        let staging = dir.appendingPathComponent(".developing-frame-01.mov")
        XCTAssertFalse(FileManager.default.fileExists(atPath: staging.path), "no sidecar left behind")
    }

    func test_aVinylReelKeepsItsSoundtrack() async throws {
        let input = dir.appendingPathComponent("latent-01.mov")
        let output = dir.appendingPathComponent("frame-01.mov")
        try await Fixtures.writeMovie(to: input, frames: 24, fps: 18, withAudio: true)

        try await VideoDeveloper.develop(input: input, output: output,
                                         stock: FilmStock.stock(for: "tungsten500t"),
                                         audio: .vinyl)

        let asset = AVURLAsset(url: output)
        let audio = try await asset.loadTracks(withMediaType: .audio)
        XCTAssertEqual(audio.count, 1, "the mic track comes back, with character")
        let video = try await asset.loadTracks(withMediaType: .video)
        let fps = try await video[0].load(.nominalFrameRate)
        XCTAssertEqual(fps, 18, accuracy: 0.5, "Super 8's 18 fps survives the develop")
        let audioDur = try await audio[0].load(.timeRange).duration.seconds
        XCTAssertEqual(audioDur, 24.0 / 18.0, accuracy: 0.15)
    }

    func test_aVinylReelWithNoMicStillDevelops() async throws {
        let input = dir.appendingPathComponent("latent-01.mov")
        let output = dir.appendingPathComponent("frame-01.mov")
        try await Fixtures.writeMovie(to: input, frames: 6, withAudio: false)
        try await VideoDeveloper.develop(input: input, output: output,
                                         stock: FilmStock.catalog[0], audio: .vinyl)
        let tracks = try await AVURLAsset(url: output).loadTracks(withMediaType: .video)
        XCTAssertEqual(tracks.count, 1)
    }

    func test_anUnreadableNegativeThrowsAndLeavesNoTorso() async throws {
        let input = dir.appendingPathComponent("latent-01.mov")
        let output = dir.appendingPathComponent("frame-01.mov")
        try Data("this is not a movie".utf8).write(to: input)
        do {
            try await VideoDeveloper.develop(input: input, output: output,
                                             stock: FilmStock.catalog[0], audio: .silent)
            XCTFail("an unreadable negative must not develop")
        } catch {
            // Either our own .unreadable or AVFoundation's refusal — both are a failed develop.
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: output.path),
                       "nothing at the output path may read as 'already developed'")
    }

    /// A valid container with no picture in it is `.unreadable` — the
    /// developer's own verdict, not a crash or an empty reel.
    func test_aSoundOnlyNegativeIsUnreadable() async throws {
        let input = dir.appendingPathComponent("latent-01.mov")
        let output = dir.appendingPathComponent("frame-01.mov")
        try await Fixtures.writeMovie(to: input, frames: 12, withVideo: false, withAudio: true)
        do {
            try await VideoDeveloper.develop(input: input, output: output,
                                             stock: FilmStock.catalog[0], audio: .vinyl)
            XCTFail("a reel with no picture must not develop")
        } catch let error as VideoDeveloper.DevelopError {
            XCTAssertEqual(error, .unreadable)
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: output.path))
    }

    // MARK: - Rotation

    func test_rotatingAStillTurnsItAndTheStoreRestampsIt() throws {
        let url = dir.appendingPathComponent("frame-01.heic")
        try Fixtures.heicData(width: 90, height: 60).write(to: url)
        RollStore.rotateImage(at: url)
        XCTAssertEqual(Fixtures.pixelSize(of: try Data(contentsOf: url)),
                       CGSize(width: 60, height: 90), "a quarter turn swaps the sides")
        RollStore.rotateImage(at: url)
        RollStore.rotateImage(at: url)
        RollStore.rotateImage(at: url)
        XCTAssertEqual(Fixtures.pixelSize(of: try Data(contentsOf: url)),
                       CGSize(width: 90, height: 60), "four turns come home")
    }

    /// A turned print reloads everywhere it hangs at the same moment. As many
    /// HEIC decodes as cores on Swift's own threads never finished.
    func test_aPrintLoadsInManyPlacesAtOnce() async throws {
        let url = dir.appendingPathComponent("frame-01.heic")
        try Fixtures.heicData(width: 2400, height: 1600).write(to: url)
        RollStore.rotateImage(at: url)
        let loaded = (0..<12).map { expectation(description: "place \($0)") }
        for place in loaded {
            Task {
                let image = await ImageLoading.load(url: url, maxDimension: 700, displayScale: 3)
                XCTAssertEqual(image.map { $0.size.height > $0.size.width }, true)
                place.fulfill()
            }
        }
        await fulfillment(of: loaded, timeout: 60)
    }

    func test_rotatingGarbageLeavesItAlone() throws {
        let url = dir.appendingPathComponent("frame-01.heic")
        try Data("no".utf8).write(to: url)
        RollStore.rotateImage(at: url)
        XCTAssertEqual(try Data(contentsOf: url), Data("no".utf8))
    }

    func test_rotatingAReelTurnsItsDisplayAndKeepsItsIdentity() async throws {
        let latent = dir.appendingPathComponent("latent-01.mov")
        let url = dir.appendingPathComponent("frame-01.mov")
        try await Fixtures.writeMovie(to: latent, width: 64, height: 48, frames: 12)
        let json = #"{"app":"revela","marker":"spin"}"#
        try await VideoDeveloper.develop(input: latent, output: url, stock: FilmStock.catalog[0],
                                         audio: .silent, identityJSON: json)

        await RollStore.rotateVideo(at: url)

        let asset = AVURLAsset(url: url)
        let tracks = try await asset.loadTracks(withMediaType: .video)
        let track = try XCTUnwrap(tracks.first)
        let natural = try await track.load(.naturalSize)
        let transform = try await track.load(.preferredTransform)
        let shown = CGRect(origin: .zero, size: natural).applying(transform)
        XCTAssertEqual(abs(shown.width), 48, accuracy: 0.5, "displayed portrait after a quarter turn")
        XCTAssertEqual(abs(shown.height), 64, accuracy: 0.5)
        XCTAssertEqual(shown.minX, 0, accuracy: 0.5, "the picture lands on-canvas, not off it")
        XCTAssertEqual(shown.minY, 0, accuracy: 0.5)
        var found = false
        for item in try await asset.load(.metadata) {
            if let s = try? await item.load(.stringValue), s == json { found = true }
        }
        XCTAssertTrue(found, "the identity survives the spin")
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: dir.path)
            .filter { $0.hasPrefix("rotated-") }
        XCTAssertTrue(leftovers.isEmpty, "no export temp left behind")
    }

    /// End to end through the store: a rotated print in a developed roll is
    /// re-stamped with its identity and the UI tick moves.
    @MainActor
    func test_rotateFrameRestampsTheIdentityAndBumpsTheTick() async throws {
        let shelf = try Shelf(self)
        let store = shelf.store()
        store.addLabRoll(Roll.labRoll(stock: FilmStock.catalog[0], prints: 1),
                         prints: [1: Fixtures.heicData(width: 80, height: 40)])
        let roll = try XCTUnwrap(store.rolls.first)
        let frame = roll.frames[0]
        let url = store.frameURL(roll, index: 1)

        let ticked = expectation(description: "frame tick")
        ticked.assertForOverFulfill = false
        let sub = store.$frameTick.sink { if $0[frame.id] == 1 { ticked.fulfill() } }
        store.rotateFrame(rollID: roll.id, frameID: frame.id)
        await fulfillment(of: [ticked], timeout: 30)
        sub.cancel()

        let data = try Data(contentsOf: url)
        XCTAssertEqual(Fixtures.pixelSize(of: data), CGSize(width: 40, height: 80))
        XCTAssertEqual(PhotoArchive.identity(fromImageData: data)?.frameID, frame.id,
                       "rotation re-encodes, so the identity must be written back")
    }
}
