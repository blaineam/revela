import XCTest
@testable import Revela

/// The share extension and the app meet in two places: the App Group inbox
/// and the revela:// door. Both were silently dropped from project.yml once
/// (4e92318, shipped in 1.1.0 and 1.1.1) — these tests fail if that happens again.
final class ShareExtensionTests: XCTestCase {

    // MARK: - The App Group inbox

    /// The real thing: the test host is the app, signed with the App Group.
    /// A file dropped where the extension drops it is collected by the
    /// production router (no injected inbox).
    @MainActor
    func test_theAppDrainsTheInboxInsideItsAppGroupContainer() throws {
        let container = try XCTUnwrap(
            FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: DarkroomSlot.appGroupID),
            "the app must be signed with \(DarkroomSlot.appGroupID) — check project.yml entitlements")
        let inbox = DarkroomSlot.inbox(in: container)
        XCTAssertEqual(DarkroomSlot.sharedInbox(), inbox)
        XCTAssertEqual(inbox.lastPathComponent, "DarkroomInbox")
        try FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
        // Whatever a previous run or a real share left behind is not ours to judge.
        let existing = try FileManager.default.contentsOfDirectory(at: inbox, includingPropertiesForKeys: nil)
        let parked = try Fixtures.tempDirectory()
        for file in existing {
            try FileManager.default.moveItem(at: file, to: parked.appendingPathComponent(file.lastPathComponent))
        }
        addTeardownBlock {
            for file in (try? FileManager.default.contentsOfDirectory(at: parked, includingPropertiesForKeys: nil)) ?? [] {
                try? FileManager.default.moveItem(at: file, to: inbox.appendingPathComponent(file.lastPathComponent))
            }
            try? FileManager.default.removeItem(at: parked)
        }
        let photo = Fixtures.jpegData()
        try photo.write(to: inbox.appendingPathComponent("0000000000001-000-test.jpg"))

        let router = LabRouter()
        router.drainSharedInbox()

        XCTAssertEqual(router.handedIn, [photo])
        XCTAssertTrue(router.isOpen)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: inbox.path), [])
    }

    func test_theInboxLivesInTheGroupContainer() {
        let container = URL(fileURLWithPath: "/tmp/group-container", isDirectory: true)
        XCTAssertEqual(DarkroomSlot.inbox(in: container).path, "/tmp/group-container/DarkroomInbox")
        XCTAssertEqual(DarkroomSlot.appGroupID, "group.com.blaineam.revela")
    }

    /// The extension names its drops `<ms timestamp>-<position>-<uuid>`; the
    /// drain sorts by name, so a batch arrives in the order it was shared.
    @MainActor
    func test_aSharedBatchArrivesInTheOrderItWasShared() throws {
        let container = try Fixtures.tempDirectory()
        defer { try? FileManager.default.removeItem(at: container) }
        let inbox = DarkroomSlot.inbox(in: container)
        try FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
        let batch = 1_790_000_000_000
        for position in [2, 0, 11, 1] {
            let name = String(format: "%013ld-%03ld-", batch, position) + UUID().uuidString + ".jpg"
            try Data("\(position)".utf8).write(to: inbox.appendingPathComponent(name))
        }
        let router = LabRouter(inboxURL: inbox)
        router.drainSharedInbox()
        XCTAssertEqual(router.handedIn.map { String(decoding: $0, as: UTF8.self) }, ["0", "1", "2", "11"])
    }

    // MARK: - The revela:// door

    @MainActor
    private func router(withDrops count: Int) throws -> (LabRouter, URL) {
        let inbox = try Fixtures.tempDirectory()
        addTeardownBlock { try? FileManager.default.removeItem(at: inbox) }
        for i in 0..<count {
            try Data("negative \(i)".utf8).write(to: inbox.appendingPathComponent("\(i).jpg"))
        }
        return (LabRouter(inboxURL: inbox), inbox)
    }

    @MainActor
    func test_theExtensionsKnockCollectsTheSlotAndOpensTheLab() throws {
        let (router, inbox) = try router(withDrops: 2)
        router.handle(url: DarkroomSlot.labURL)
        XCTAssertEqual(router.handedIn.count, 2)
        XCTAssertTrue(router.isOpen)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: inbox.path), [])
    }

    /// Launch already drained the slot (onAppear / scenePhase) — the knock
    /// that follows still walks you into the darkroom, without handing
    /// anything in twice.
    @MainActor
    func test_aKnockAfterTheSlotWasEmptiedStillOpensTheLab() throws {
        let (router, _) = try router(withDrops: 1)
        router.drainSharedInbox()
        router.close()
        router.handle(url: URL(string: "REVELA://lab")!)
        XCTAssertTrue(router.isOpen)
        XCTAssertEqual(router.handedIn.count, 1)
    }

    @MainActor
    func test_otherRevelaURLsOnlyCollectTheSlot() throws {
        let (empty, _) = try router(withDrops: 0)
        empty.handle(url: URL(string: "revela://somewhere-else")!)
        XCTAssertFalse(empty.isOpen, "nothing waiting, no lab door to open")

        let (full, _) = try router(withDrops: 1)
        full.handle(url: URL(string: "revela://")!)
        XCTAssertTrue(full.isOpen, "a delivery always opens the darkroom")
    }

    @MainActor
    func test_aFileHandedOverGoesOnTheBenchAndForeignURLsAreIgnored() throws {
        let (router, _) = try router(withDrops: 0)
        router.handle(url: URL(string: "https://example.com/photo.jpg")!)
        XCTAssertFalse(router.isOpen)
        XCTAssertTrue(router.handedIn.isEmpty)

        let dir = try Fixtures.tempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let photo = dir.appendingPathComponent("IMG_0002.jpg")
        let data = Fixtures.jpegData()
        try data.write(to: photo)
        router.handle(url: photo)
        XCTAssertEqual(router.handedIn, [data])
        XCTAssertTrue(router.isOpen)
    }

    // MARK: - What ships in the bundle

    /// The app's Info.plist as shipped — read raw, because Bundle folds the
    /// device-specific (~ipad / ~iphone) keys into the running device's view.
    private var info: [String: Any] {
        guard let url = Bundle.main.url(forResource: "Info", withExtension: "plist"),
              let dict = NSDictionary(contentsOf: url) as? [String: Any] else { return [:] }
        return dict
    }

    func test_theAppDeclaresTheRevelaURLScheme() {
        let types = info["CFBundleURLTypes"] as? [[String: Any]] ?? []
        let schemes = types.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }
        XCTAssertTrue(schemes.contains(DarkroomSlot.urlScheme),
                      "without it the extension's revela://lab knock goes nowhere")
    }

    func test_theShareExtensionIsEmbeddedAndMatchesTheApp() throws {
        let plugins = try XCTUnwrap(Bundle.main.builtInPlugInsURL)
        let appex = try XCTUnwrap(Bundle(url: plugins.appendingPathComponent("RevelaShare.appex")),
                                  "RevelaShare.appex must be embedded in the app")
        XCTAssertEqual(appex.bundleIdentifier, "com.blaineam.revela.share")
        let ext = try XCTUnwrap(appex.infoDictionary?["NSExtension"] as? [String: Any])
        XCTAssertEqual(ext["NSExtensionPointIdentifier"] as? String, "com.apple.share-services")
        XCTAssertEqual(ext["NSExtensionPrincipalClass"] as? String, "RevelaShare.ShareViewController")
        let rule = (ext["NSExtensionAttributes"] as? [String: Any])?["NSExtensionActivationRule"] as? [String: Any]
        XCTAssertEqual(rule?["NSExtensionActivationSupportsImageWithMaxCount"] as? Int, 12)
        // An extension whose version differs from its app's is flagged on upload (ITMS-90473).
        XCTAssertEqual(appex.infoDictionary?["CFBundleShortVersionString"] as? String,
                       info["CFBundleShortVersionString"] as? String)
        XCTAssertEqual(appex.infoDictionary?["CFBundleVersion"] as? String,
                       info["CFBundleVersion"] as? String)
        // Its strings are localized like the rest of the app.
        for language in ["de", "es", "fr", "it", "ja", "ko", "pt-BR", "zh-Hans"] {
            let path = appex.path(forResource: "Localizable", ofType: "strings", inDirectory: nil,
                                  forLocalization: language)
            XCTAssertNotNil(path, "RevelaShare has no \(language) strings")
        }
    }

    /// iPad windowing stays on (ec5d6af) and the ITMS-90474 orientation set
    /// stays whole; the phone stays portrait.
    func test_iPadMultitaskingOrientationsAreIntact() {
        XCTAssertNil(info["UIRequiresFullScreen"], "UIRequiresFullScreen turns off iPad windowing")
        let all: Set = ["UIInterfaceOrientationPortrait", "UIInterfaceOrientationPortraitUpsideDown",
                        "UIInterfaceOrientationLandscapeLeft", "UIInterfaceOrientationLandscapeRight"]
        XCTAssertEqual(Set(info["UISupportedInterfaceOrientations~ipad"] as? [String] ?? []), all)
        XCTAssertEqual(Set(info["UISupportedInterfaceOrientations"] as? [String] ?? []), all)
        XCTAssertEqual(info["UISupportedInterfaceOrientations~iphone"] as? [String],
                       ["UIInterfaceOrientationPortrait"])
    }

    func test_hostileFilenameExtensionsNeverReachThePath() {
        XCTAssertEqual(DarkroomSlot.safeExtension("HEIC"), "heic")
        XCTAssertEqual(DarkroomSlot.safeExtension(""), "jpg")
        XCTAssertEqual(DarkroomSlot.safeExtension("jp g"), "jpg")
        XCTAssertEqual(DarkroomSlot.safeExtension("..%2f"), "jpg")
        XCTAssertEqual(DarkroomSlot.safeExtension("waytoolongext"), "jpg")
    }

    // MARK: - Hand-over caps (security)

    func test_isAcceptableFailsClosed() throws {
        let dir = try Fixtures.tempDirectory()
        defer { try? FileManager.default.removeItem(at: dir) }
        let small = dir.appendingPathComponent("a.jpg")
        try Data(count: 10).write(to: small)
        XCTAssertTrue(DarkroomSlot.isAcceptable(small, limit: 10))
        XCTAssertFalse(DarkroomSlot.isAcceptable(small, limit: 9), "over the cap")
        XCTAssertFalse(DarkroomSlot.isAcceptable(dir.appendingPathComponent("missing.jpg")), "unreadable size")
        XCTAssertFalse(DarkroomSlot.isAcceptable(dir), "a directory is not a negative")
        let link = dir.appendingPathComponent("link.jpg")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: small)
        XCTAssertFalse(DarkroomSlot.isAcceptable(link), "symlinks are never followed")
    }

    @MainActor
    func test_drainRefusesOversizeAndSymlinksButStillRemovesThem() throws {
        let inbox = try Fixtures.tempDirectory()
        let outside = try Fixtures.tempDirectory()
        defer { try? FileManager.default.removeItem(at: inbox); try? FileManager.default.removeItem(at: outside) }
        try Data(count: 50).write(to: inbox.appendingPathComponent("1-big.jpg"))
        try Data("ok".utf8).write(to: inbox.appendingPathComponent("2-ok.jpg"))
        let secret = outside.appendingPathComponent("secret.txt")
        try Data("secret".utf8).write(to: secret)
        try FileManager.default.createSymbolicLink(at: inbox.appendingPathComponent("3-link.jpg"),
                                                   withDestinationURL: secret)
        let router = LabRouter(inboxURL: inbox, maxHandOverBytes: 10)
        router.drainSharedInbox()
        XCTAssertEqual(router.handedIn, [Data("ok".utf8)])
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: inbox.path), [])
        XCTAssertTrue(FileManager.default.fileExists(atPath: secret.path), "the link target is untouched")
    }

    @MainActor
    func test_drainStopsAtTheBatchBudgetAndLeavesTheRestInTheSlot() throws {
        let inbox = try Fixtures.tempDirectory()
        defer { try? FileManager.default.removeItem(at: inbox) }
        for i in 1...4 { try Data(count: 10).write(to: inbox.appendingPathComponent("\(i).jpg")) }
        let router = LabRouter(inboxURL: inbox, maxHandOverBytes: 10, maxBatchBytes: 25)
        router.drainSharedInbox()
        XCTAssertEqual(router.handedIn.count, 2)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: inbox.path).count, 2)
    }

    func test_decompressionBombDimensionsAreRefused() throws {
        let jpeg = Fixtures.jpegData(width: 96, height: 64)
        XCTAssertEqual(ImageLoading.pixelCount(of: jpeg), 96 * 64)
        XCTAssertTrue(ImageLoading.isDecodable(jpeg))
        XCTAssertFalse(ImageLoading.isDecodable(jpeg, maxPixels: 96 * 64 - 1))
        XCTAssertFalse(ImageLoading.isDecodable(Data("not an image".utf8)))
        // Garbage never reaches a decoder, and neither does a frame over the cap.
        XCTAssertNil(FilmRenderer.shared.develop(latent: Data("nope".utf8), isRaw: false,
                                                 stock: FilmStock.catalog[0]))
        XCTAssertEqual(ImageLoading.maxDecodePixels, 200_000_000)
    }
}
