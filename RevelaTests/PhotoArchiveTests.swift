import XCTest
import AVFoundation
@testable import Revela

/// The Photos album is the archive a new phone restores from. These pin
/// the identity format, the lossless EXIF stamp, and the regrouping rules.
final class PhotoArchiveTests: XCTestCase {

    private func sampleRoll() -> (Roll, Frame) {
        var roll = Roll(id: UUID(), stockID: "velvet50", capacity: 24, honest: true,
                        audioMode: .silent, service: .overnight,
                        loadedAt: Date(timeIntervalSince1970: 1_750_000_000),
                        status: .developed, frames: [])
        roll.receivedAt = Date(timeIntervalSince1970: 1_750_400_000)
        let frame = Frame(id: UUID(), index: 7,
                          capturedAt: Date(timeIntervalSince1970: 1_750_100_000),
                          isRaw: true, isVideo: false)
        roll.frames = [frame]
        return (roll, frame)
    }

    func test_identityRoundTripsEveryField() throws {
        let (roll, frame) = sampleRoll()
        let json = try XCTUnwrap(PhotoArchive.identityJSON(roll: roll, frame: frame))
        XCTAssertTrue(json.contains("\"app\":\"revela\""))
        XCTAssertTrue(json.contains("2025-06-15T"), "dates are ISO-8601, readable in any tool")

        let id = try XCTUnwrap(PhotoArchive.decodeIdentity(json))
        XCTAssertEqual(id.app, "revela")
        XCTAssertEqual(id.v, 1)
        XCTAssertEqual(id.rollID, roll.id)
        XCTAssertEqual(id.frameID, frame.id)
        XCTAssertEqual(id.stockID, "velvet50")
        XCTAssertEqual(id.index, 7)
        XCTAssertEqual(id.capturedAt, frame.capturedAt)
        XCTAssertFalse(id.isVideo)
        XCTAssertTrue(id.honest)
        XCTAssertEqual(id.capacity, 24)
        XCTAssertEqual(id.loadedAt, roll.loadedAt)
        XCTAssertEqual(id.receivedAt, roll.receivedAt)
    }

    func test_anUnknownStockIsArchivedAsTheStockItDevelopedAs() throws {
        var (roll, frame) = sampleRoll()
        roll = Roll(id: roll.id, stockID: "retired-stock", capacity: 1, honest: false,
                    audioMode: .silent, service: .rush, loadedAt: roll.loadedAt,
                    status: .developed, frames: [frame])
        let json = try XCTUnwrap(PhotoArchive.identityJSON(roll: roll, frame: frame))
        XCTAssertEqual(PhotoArchive.decodeIdentity(json)?.stockID, FilmStock.catalog[0].id)
    }

    func test_onlyRevelaCommentsAreIdentities() {
        XCTAssertNil(PhotoArchive.decodeIdentity("Shot on my phone"))
        XCTAssertNil(PhotoArchive.decodeIdentity(#"{"app":"other","v":1}"#))
        XCTAssertNil(PhotoArchive.decodeIdentity(#"{"app":"revela","v":1}"#),
                     "a revela tag with missing fields is not an identity")
    }

    // MARK: - Stamping

    private func assertLosslessStamp(_ data: Data, ext: String,
                                     file: StaticString = #filePath, line: UInt = #line) throws {
        let dir = try Fixtures.tempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("frame-01.\(ext)")
        try data.write(to: url)
        let (roll, frame) = sampleRoll()
        let json = try XCTUnwrap(PhotoArchive.identityJSON(roll: roll, frame: frame))

        PhotoArchive.stamp(stillAt: url, identityJSON: json)

        let stamped = try Data(contentsOf: url)
        XCTAssertEqual(Fixtures.userComment(of: url), json, file: file, line: line)
        XCTAssertEqual(PhotoArchive.identity(fromImageData: stamped)?.frameID, frame.id,
                       file: file, line: line)
        let before = try XCTUnwrap(Fixtures.rgba(of: data))
        let after = try XCTUnwrap(Fixtures.rgba(of: stamped))
        XCTAssertEqual(after.width, before.width, file: file, line: line)
        XCTAssertEqual(after.height, before.height, file: file, line: line)
        XCTAssertTrue(after.bytes == before.bytes, "stamping must never re-encode the pixels",
                      file: file, line: line)
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        XCTAssertEqual(leftovers, ["frame-01.\(ext)"], "no stamp temp file left behind",
                       file: file, line: line)
    }

    func test_stampingAJPEGIsLossless() throws {
        try assertLosslessStamp(Fixtures.jpegData(), ext: "jpg")
    }

    func test_stampingAHEICIsLossless() throws {
        // Regression: a *merged* exif:UserComment was silently dropped for
        // HEIC (pixels kept, identity gone). Every developed print is HEIC.
        try assertLosslessStamp(Fixtures.heicData(), ext: "heic")
    }

    func test_restampingAHEICReplacesTheIdentity() throws {
        let dir = try Fixtures.tempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("frame-01.heic")
        try Fixtures.heicData().write(to: url)
        let (roll, frame) = sampleRoll()
        let other = Frame(id: UUID(), index: 8, capturedAt: Date(), isRaw: false)
        PhotoArchive.stamp(stillAt: url, identityJSON: PhotoArchive.identityJSON(roll: roll, frame: frame)!)
        PhotoArchive.stamp(stillAt: url, identityJSON: PhotoArchive.identityJSON(roll: roll, frame: other)!)
        let identity = PhotoArchive.identity(fromImageData: try Data(contentsOf: url))
        XCTAssertEqual(identity?.frameID, other.id)
    }

    func test_restampingReplacesTheIdentity() throws {
        let dir = try Fixtures.tempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("frame-01.jpg")
        try Fixtures.jpegData().write(to: url)
        let (roll, frame) = sampleRoll()
        let other = Frame(id: UUID(), index: 8, capturedAt: Date(), isRaw: false)
        PhotoArchive.stamp(stillAt: url, identityJSON: PhotoArchive.identityJSON(roll: roll, frame: frame)!)
        PhotoArchive.stamp(stillAt: url, identityJSON: PhotoArchive.identityJSON(roll: roll, frame: other)!)
        let identity = PhotoArchive.identity(fromImageData: try Data(contentsOf: url))
        XCTAssertEqual(identity?.frameID, other.id)
    }

    func test_stampingSomethingThatIsNotAnImageLeavesItAlone() throws {
        let dir = try Fixtures.tempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("frame-01.heic")
        try Data("not an image".utf8).write(to: url)
        PhotoArchive.stamp(stillAt: url, identityJSON: "{}")
        XCTAssertEqual(try Data(contentsOf: url), Data("not an image".utf8))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path), ["frame-01.heic"])
    }

    func test_anUnstampedPrintHasNoIdentity() {
        XCTAssertNil(PhotoArchive.identity(fromImageData: Fixtures.jpegData()))
        XCTAssertNil(PhotoArchive.identity(fromImageData: Data("junk".utf8)))
    }

    func test_movieMetadataCarriesTheIdentity() async throws {
        let json = #"{"app":"revela"}"#
        let items = PhotoArchive.movieMetadata(identityJSON: json)
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items[0].identifier, .commonIdentifierDescription)
        let value = try await items[0].load(.stringValue)
        XCTAssertEqual(value, json)
    }

    // MARK: - Regrouping on restore

    private func identity(roll: UUID, index: Int, received: Date?, captured: Date,
                          video: Bool = false) -> PhotoArchive.FrameIdentity {
        PhotoArchive.FrameIdentity(
            rollID: roll, frameID: UUID(), stockID: "chrome64", index: index,
            capturedAt: captured, isVideo: video, honest: true, capacity: 36,
            loadedAt: Date(timeIntervalSince1970: 1_700_000_000), receivedAt: received)
    }

    func test_aRollShellIsBuiltFromItsFirstFrame() {
        let rollID = UUID()
        let first = Date(timeIntervalSince1970: 1_700_100_000)
        let ids = [
            identity(roll: rollID, index: 5, received: nil, captured: Date(timeIntervalSince1970: 1_700_500_000)),
            identity(roll: rollID, index: 2, received: nil, captured: first),
            identity(roll: rollID, index: 9, received: nil, captured: Date(timeIntervalSince1970: 1_700_900_000)),
        ]
        let shell = PhotoArchive.rollShell(from: ids)
        XCTAssertEqual(shell.id, rollID)
        XCTAssertEqual(shell.stockID, "chrome64")
        XCTAssertEqual(shell.capacity, 36)
        XCTAssertTrue(shell.honest)
        XCTAssertEqual(shell.status, .developed)
        XCTAssertTrue(shell.opened, "restored boxes are not re-sealed")
        XCTAssertTrue(shell.frames.isEmpty, "frames are added as they are written home")
        XCTAssertEqual(shell.loadedAt, Date(timeIntervalSince1970: 1_700_000_000))
        XCTAssertEqual(shell.receivedAt, first, "no receivedAt: fall back to the first capture")
    }

    func test_aRollShellKeepsTheRealReceivedDate() {
        let received = Date(timeIntervalSince1970: 1_701_000_000)
        let shell = PhotoArchive.rollShell(from: [
            identity(roll: UUID(), index: 1, received: received, captured: Date()),
        ])
        XCTAssertEqual(shell.receivedAt, received)
    }

    func test_aFrameIsRebuiltFromItsIdentity() {
        let id = identity(roll: UUID(), index: 4, received: nil,
                          captured: Date(timeIntervalSince1970: 1_700_000_123), video: true)
        let frame = PhotoArchive.frame(from: id)
        XCTAssertEqual(frame.id, id.frameID)
        XCTAssertEqual(frame.index, 4)
        XCTAssertEqual(frame.capturedAt, id.capturedAt)
        XCTAssertTrue(frame.isVideo)
        XCTAssertFalse(frame.isRaw)
    }

    func test_saveToPhotosDefaultsOn() {
        // Read through the same key the setting uses; restore whatever was there.
        let d = UserDefaults.standard
        let previous = d.object(forKey: "photos.save")
        defer { d.set(previous, forKey: "photos.save") }
        d.removeObject(forKey: "photos.save")
        XCTAssertTrue(PhotoArchive.saveToPhotosEnabled, "delivery to Photos is on until turned off")
        PhotoArchive.saveToPhotosEnabled = false
        XCTAssertFalse(PhotoArchive.saveToPhotosEnabled)
    }
}
