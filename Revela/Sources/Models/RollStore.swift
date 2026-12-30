import Foundation
import os
import SwiftUI
import AVFoundation
import CoreImage
@preconcurrency import UserNotifications

/// Owns every roll and the files behind them.
///
/// Layout on disk (Documents/):
///   rolls.json                     — all roll metadata
///   rolls.unreadable-<stamp>.json  — an index this build couldn't read, kept verbatim
///   rolls/<id>/latent-NN.heic      — capture as it came off the sensor
///   rolls/<id>/frame-NN.heic       — developed frame
@MainActor
final class RollStore: ObservableObject {
    @Published private(set) var rolls: [Roll] = []
    @Published private(set) var developingRollIDs: Set<UUID> = []
    /// Rolls fully developed this install. The completed, valuable outcome —
    /// shooting frames isn't it; getting them back off the film is.
    @Published private(set) var rollsDeveloped = 0
    /// Set when an honest roll heads to the lab — the cue for the mail-off ritual.
    @Published var mailOffRoll: Roll?
    /// Bumped whenever a frame's pixels change on disk (rotation) — views
    /// key their image loads on it so the UI always shows the current file.
    @Published var frameTick: [UUID: Int] = [:]
    /// Live develop progress per roll (0…1) — the sand in the hourglass.
    @Published private(set) var developProgress: [UUID: Double] = [:]

    /// The roll currently in the camera, if any.
    var currentRoll: Roll? { rolls.first { $0.status == .loaded } }

    private let fm = FileManager.default
    /// Where rolls live. Nil = Documents (always, in the app); tests hand
    /// in a temp directory so they never touch — or see — a real shelf.
    private let directory: URL?
    private let ledger: Ledger
    private let defaults: UserDefaults
    /// Nil = follow the owner's manual setting (`PhotoArchive.saveToPhotosEnabled`).
    private let deliversToPhotos: Bool?
    /// Off in tests: no notification-permission prompts from a test host.
    private let schedulesNotifications: Bool
    /// Hands finished prints to the library. `PhotoSaver` in the app; tests
    /// hand in a recorder so the delivery path runs without a Photos library.
    typealias PhotoDelivery = (_ stills: [URL], _ movies: [URL],
                               _ completion: @escaping ([String]) -> Void) -> Void
    private let photoDelivery: PhotoDelivery
    /// What this person may load. The gate's answer in the app; everything,
    /// unless they say otherwise, in tests.
    private let access: @MainActor () -> RevelaAccess
    static let albumName = "Revela"
    private var docs: URL { directory ?? fm.urls(for: .documentDirectory, in: .userDomainMask)[0] }
    private var indexURL: URL { docs.appendingPathComponent("rolls.json") }
    private func rollDir(_ id: UUID) -> URL { docs.appendingPathComponent("rolls/\(id.uuidString)") }

    func latentURL(_ roll: Roll, frame: Frame) -> URL {
        let ext = frame.isVideo ? "mov" : (frame.isRaw ? "dng" : "heic")
        return rollDir(roll.id).appendingPathComponent(String(format: "latent-%02d.%@", frame.index, ext))
    }
    func frameURL(_ roll: Roll, index: Int) -> URL {
        rollDir(roll.id).appendingPathComponent(String(format: "frame-%02d.heic", index))
    }
    func videoURL(_ roll: Roll, index: Int) -> URL {
        rollDir(roll.id).appendingPathComponent(String(format: "frame-%02d.mov", index))
    }
    /// The developed artifact for a frame, whatever kind it is.
    func developedURL(_ roll: Roll, frame: Frame) -> URL {
        frame.isVideo ? videoURL(roll, index: frame.index) : frameURL(roll, index: frame.index)
    }

    /// Frames suitable for pinning to the fridge: developed stills.
    var fridgeWorthyFrames: [(roll: Roll, frame: Frame)] {
        rolls.filter { $0.status == .developed }
            .flatMap { roll in roll.frames.filter { !$0.isVideo }.map { (roll, $0) } }
    }

    init() {
        directory = nil
        ledger = .shared
        defaults = .standard
        deliversToPhotos = nil
        schedulesNotifications = true
        photoDelivery = { PhotoSaver.save(stills: $0, movies: $1, toAlbum: RollStore.albumName, completion: $2) }
        access = { RevelaGate.shared.access }
        load()
    }

    /// Test seam: an isolated shelf. Production uses `init()`.
    init(directory: URL, ledger: Ledger, defaults: UserDefaults,
         deliversToPhotos: Bool = false, schedulesNotifications: Bool = false,
         photoDelivery: @escaping PhotoDelivery = { _, _, done in done([]) },
         access: @escaping @MainActor () -> RevelaAccess = { .everything }) {
        self.directory = directory
        self.ledger = ledger
        self.defaults = defaults
        self.deliversToPhotos = deliversToPhotos
        self.schedulesNotifications = schedulesNotifications
        self.photoDelivery = photoDelivery
        self.access = access
        load()
    }

    private var savesToPhotos: Bool { deliversToPhotos ?? PhotoArchive.saveToPhotosEnabled }

    // MARK: - Lifecycle

    /// Reads the shelf index. An index this build can't fully read — corrupt,
    /// or written by a newer Revela — is never silently overwritten:
    ///
    /// - Every roll that *can* be decoded is kept.
    /// - A roll that can't (an unknown status from a newer version, say) is
    ///   kept as its raw JSON and written back unchanged on every save, so a
    ///   downgrade-then-upgrade loses nothing.
    /// - Only an index that isn't even a readable list of rolls has its exact
    ///   bytes copied aside first (`rolls.unreadable-<stamp>.json`).
    func load() {
        guard let data = try? Data(contentsOf: indexURL) else { return }
        let decoder = JSONDecoder()
        if let decoded = try? decoder.decode([Roll].self, from: data) {
            rolls = decoded
            return
        }
        // Roll by roll, keeping the raw bytes of every one this build can't read.
        if let elements = RawJSON.arrayElements(of: data) {
            var recovered: [Roll] = []
            var kept: [RawJSON] = []
            for element in elements {
                if let roll = try? decoder.decode(Roll.self, from: element) {
                    recovered.append(roll)
                } else {
                    kept.append(RawJSON(element))
                }
            }
            unreadableRolls = kept
            Self.log.error("""
                rolls.json: kept \(recovered.count, privacy: .public) roll(s); \
                \(kept.count, privacy: .public) this build can't read are carried verbatim
                """)
            rolls = recovered
            return
        }
        // Not a list of rolls at all: keep the bytes aside before anything saves.
        let backup = preserveUnreadableIndex(data)
        // If the bytes couldn't be kept, never write over the only copy.
        indexIsUnpreserved = backup == nil
        Self.log.error("""
            rolls.json could not be read; original preserved at \
            \(backup?.lastPathComponent ?? "<copy failed>", privacy: .public)
            """)
        rolls = []
    }

    /// Rolls in the index this build couldn't decode (written by a newer
    /// Revela, most likely), carried byte for byte and written back on every
    /// save alongside the rolls it can read.
    private(set) var unreadableRolls: [RawJSON] = []

    /// Set when an unreadable index couldn't be copied aside — saving would
    /// destroy the only copy, so the index is left alone for this launch.
    private var indexIsUnpreserved = false

    private static let log = Logger(subsystem: "app.revela", category: "RollStore")

    /// Copies an unreadable index aside, byte for byte, before anything can
    /// save over it. Reuses an existing identical copy so a relaunch loop
    /// doesn't pile up duplicates.
    @discardableResult
    private func preserveUnreadableIndex(_ data: Data) -> URL? {
        let existing = (try? fm.contentsOfDirectory(at: docs, includingPropertiesForKeys: nil)) ?? []
        if let same = existing.first(where: {
            $0.lastPathComponent.hasPrefix("rolls.unreadable-")
                && (try? Data(contentsOf: $0)) == data
        }) {
            return same
        }
        let stamp = ISO8601DateFormatter().string(from: Date())
            .replacingOccurrences(of: ":", with: "-")
        var url = docs.appendingPathComponent("rolls.unreadable-\(stamp).json")
        if fm.fileExists(atPath: url.path) {
            url = docs.appendingPathComponent("rolls.unreadable-\(stamp)-\(UUID().uuidString).json")
        }
        do {
            try data.write(to: url, options: .withoutOverwriting)
            return url
        } catch {
            Self.log.error("could not preserve unreadable rolls.json: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    private func save() {
        guard !indexIsUnpreserved else {
            Self.log.error("not saving: the unreadable rolls.json has no backup yet")
            return
        }
        let encoder = JSONEncoder()
        var elements: [Data] = []
        for roll in rolls {
            guard let data = try? encoder.encode(roll) else { return }
            elements.append(data)
        }
        // A roll this build couldn't read goes back exactly as it came — unless
        // it has since been brought home as a roll this build *can* hold
        // (restored from Photos), in which case the live one is the truth.
        let liveIDs = Set(rolls.map(\.id))
        elements += unreadableRolls.filter { raw in
            raw.rollID.map { !liveIDs.contains($0) } ?? true
        }.map(\.bytes)
        try? RawJSON.array(of: elements).write(to: indexURL, options: .atomic)
    }

    /// Bring a restored roll home (used by PhotoArchive.restore).
    func adopt(_ roll: Roll) {
        update(roll)
    }

    private func update(_ roll: Roll) {
        if let i = rolls.firstIndex(where: { $0.id == roll.id }) {
            rolls[i] = roll
        } else {
            rolls.insert(roll, at: 0)
        }
        save()
    }

    // MARK: - The ritual

    /// Load a fresh roll into the camera. One roll at a time — always —
    /// but an UNSHOT roll may be swapped straight back into the fridge.
    /// A film or a lab speed this person doesn't have never gets in. Only
    /// loading is ever refused: a roll already in the camera, at the lab or on
    /// the shelf stays theirs to finish, open and keep.
    func loadRoll(stock: FilmStock, capacity: Int, honest: Bool,
                  audioMode: AudioMode = .silent, service: LabService,
                  reelSeconds: Double? = nil) {
        let allowed = access()
        guard allowed.ownsFilm(stock.id) else { return }
        let lab = allowed.settle(honest: honest, service: service)
        if let existing = currentRoll {
            guard existing.frames.isEmpty else { return }
            try? fm.removeItem(at: rollDir(existing.id))
            rolls.removeAll { $0.id == existing.id }
        }
        let roll = Roll.new(stock: stock, capacity: capacity, honest: lab.honest,
                            audioMode: audioMode, service: lab.service,
                            reelSeconds: reelSeconds)
        try? fm.createDirectory(at: rollDir(roll.id), withIntermediateDirectories: true)
        update(roll)
        ledger.record(.rollLoaded)
        rememberLoadSettings(stockID: stock.id, capacity: capacity, honest: lab.honest,
                             audioMode: audioMode, service: lab.service,
                             reelSeconds: reelSeconds)
    }

    // MARK: - Auto-reload (the un-nostalgic express lane)

    /// The last load, remembered so tomorrow's roll can load itself.
    private func rememberLoadSettings(stockID: String, capacity: Int, honest: Bool,
                                      audioMode: AudioMode, service: LabService,
                                      reelSeconds: Double?) {
        let d = defaults
        d.set(stockID, forKey: "lastLoad.stockID")
        d.set(capacity, forKey: "lastLoad.capacity")
        d.set(honest, forKey: "lastLoad.honest")
        d.set(audioMode.rawValue, forKey: "lastLoad.audio")
        d.set(service.rawValue, forKey: "lastLoad.service")
        if let reelSeconds { d.set(reelSeconds, forKey: "lastLoad.reel") }
        else { d.removeObject(forKey: "lastLoad.reel") }
    }

    static var autoReloadEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: "autoReloadEnabled") }
        set { UserDefaults.standard.set(newValue, forKey: "autoReloadEnabled") }
    }

    /// With auto-reload on, launching with an empty camera quietly loads a
    /// fresh roll of whatever was loaded last — straight to the finder, no
    /// ritual. The roll swaps freely until the first exposure.
    func autoReloadIfWanted() {
        guard defaults.bool(forKey: "autoReloadEnabled"), currentRoll == nil else { return }
        let d = defaults
        guard let stockID = d.string(forKey: "lastLoad.stockID"),
              let stock = FilmStock.catalog.first(where: { $0.id == stockID }),
              let audio = AudioMode(rawValue: d.string(forKey: "lastLoad.audio") ?? ""),
              let service = LabService(rawValue: d.string(forKey: "lastLoad.service") ?? "")
        else { return }
        let capacity = max(1, d.integer(forKey: "lastLoad.capacity"))
        let reel = d.object(forKey: "lastLoad.reel") as? Double
        loadRoll(stock: stock, capacity: capacity,
                 honest: d.bool(forKey: "lastLoad.honest"),
                 audioMode: audio, service: service, reelSeconds: reel)
    }

    /// Store a capture on the current roll. Returns the updated roll, or nil
    /// if there is no roll or it is already full.
    @discardableResult
    func recordCapture(_ capture: Capture) -> Roll? {
        guard var roll = currentRoll, !roll.isFull,
              roll.reelSeconds == nil else { return nil }   // reels are motion-only
        let frame = Frame(id: UUID(), index: roll.shotsUsed + 1,
                          capturedAt: Date(), isRaw: capture.isRaw)
        do {
            try capture.data.write(to: latentURL(roll, frame: frame), options: .atomic)
        } catch {
            return nil
        }
        roll.frames.append(frame)
        update(roll)
        ledger.record(.frameExposed)
        if roll.isFull {
            dropOff(roll)
        }
        return roll
    }

    /// Store a recorded scene on the current roll — one exposure, like a
    /// wind-on of the motion camera.
    @discardableResult
    func recordVideo(from tempURL: URL, duration: Double) -> Roll? {
        guard var roll = currentRoll, !roll.isFull else { return nil }
        let frame = Frame(id: UUID(), index: roll.shotsUsed + 1,
                          capturedAt: Date(), isRaw: false, isVideo: true,
                          duration: duration)
        do {
            try fm.moveItem(at: tempURL, to: latentURL(roll, frame: frame))
        } catch {
            return nil
        }
        roll.frames.append(frame)
        update(roll)
        ledger.record(.frameExposed)
        if roll.isFull {
            dropOff(roll)
        }
        return roll
    }

    /// Rewind early. Unshot frames are surrendered; the roll goes in anyway.
    func rewindEarly() {
        guard let roll = currentRoll else { return }
        if roll.frames.isEmpty {
            // Nothing exposed — quietly put the roll back in the fridge.
            try? fm.removeItem(at: rollDir(roll.id))
            rolls.removeAll { $0.id == roll.id }
            save()
            return
        }
        dropOff(roll)
    }

    private func dropOff(_ roll: Roll) {
        var roll = roll
        roll.opened = false   // sealed until the reveal
        // Stamped now, not at develop: the carry is time in the CAMERA, and
        // the lab's own wait must not inflate it.
        roll.droppedOffAt = Date()
        if roll.honest {
            let ready = Date().addingTimeInterval(roll.service.interval)
            roll.status = .atLab(ready: ready)
            update(roll)
            scheduleRevealNotification(for: roll, at: ready)
        } else {
            roll.status = .atLab(ready: Date())
            update(roll)
            developIfReady()
        }
        // The rewind-and-mail ritual is half the fun — everyone gets it.
        mailOffRoll = roll
    }

    /// Develop every roll whose time has come. Called on launch, foreground,
    /// and after drop-off.
    func developIfReady() {
        for roll in rolls where roll.isReadyToReveal && !developingRollIDs.contains(roll.id) {
            developingRollIDs.insert(roll.id)
            let store = self
            Task.detached(priority: .userInitiated) {
                await store.develop(roll)
            }
        }

        // Crash repair: a roll can be marked developed while a movie frame's
        // latent still exists — that develop died mid-write (jetsam) and the
        // skip-if-exists check then blessed the torso. Send it back through.
        for roll in rolls where roll.status == .developed && !developingRollIDs.contains(roll.id) {
            let broken = roll.frames.filter {
                $0.isVideo && fm.fileExists(atPath: latentURL(roll, frame: $0).path)
            }
            guard !broken.isEmpty else { continue }
            for frame in broken {
                try? fm.removeItem(at: developedURL(roll, frame: frame))
            }
            developingRollIDs.insert(roll.id)
            let store = self
            Task.detached(priority: .userInitiated) {
                await store.develop(roll)
            }
        }
    }

    private func develop(_ roll: Roll) async {
        let stock = roll.stock
        var developedCount = 0
        let audioMode = roll.audioMode
        let total = max(1, roll.frames.count)
        for (done, frame) in roll.frames.enumerated() {
            developProgress[roll.id] = Double(done) / Double(total)
            let latent = latentURL(roll, frame: frame)
            let out = developedURL(roll, frame: frame)
            if fm.fileExists(atPath: out.path) {
                // A latent that still exists means this develop never
                // finished — success removes it — so whatever sits at the
                // output path is a torso from a crashed run. Redo it.
                if fm.fileExists(atPath: latent.path) {
                    try? fm.removeItem(at: out)
                } else {
                    developedCount += 1
                    continue
                }
            }

            if frame.isVideo {
                let json = PhotoArchive.identityJSON(roll: roll, frame: frame)
                if (try? await VideoDeveloper.develop(
                        input: latent, output: out, stock: stock, audio: audioMode,
                        identityJSON: json)) != nil {
                    developedCount += 1
                    try? fm.removeItem(at: latent)
                }
                continue
            }

            guard let data = try? Data(contentsOf: latent) else { continue }
            let isRaw = frame.isRaw
            // Identity rides inside the print — that's what makes the Photos
            // album a real archive. It's written by the develop's own encode.
            let json = PhotoArchive.identityJSON(roll: roll, frame: frame)
            let rendered = await Task.detached(priority: .userInitiated) {
                FilmRenderer.shared.develop(latent: data, isRaw: isRaw, stock: stock,
                                            identityJSON: json)
            }.value
            if let rendered {
                try? rendered.write(to: out, options: .atomic)
                developedCount += 1
                // The negative served its purpose — a 48 MP ProRAW latent is
                // ~75 MB, and the developed frame keeps full resolution.
                try? fm.removeItem(at: latent)
            }
        }
        var done = roll
        done.status = .developed
        done.opened = false
        done.receivedAt = Date()
        update(done)
        // Into the ledger, once per roll, before any of it can be deleted.
        ledger.fileOnce(roll: done.id, .rollDeveloped(.init(
            stockID: done.stockID,
            frames: done.frames.count,
            honest: done.honest,
            shotToTheEnd: done.isFull,
            service: done.service,
            isReel: done.reelSeconds != nil,
            carryDays: done.carryDays ?? 0)))
        developingRollIDs.remove(roll.id)
        developProgress[roll.id] = nil
        // Counted before (and regardless of) Photos delivery: with "save to
        // Photos" off, the early return below used to skip it entirely.
        if developedCount > 0 { rollsDeveloped += 1 }
        deliverToPhotos(roll)
    }

    /// Deliver a finished roll's prints to the one Revela album, and remember
    /// each asset's identity so deletion can reach the library later. Camera
    /// rolls and Lab rolls both come through here, under the one "Save to
    /// Photos" setting. Only frames not yet in the library — a repair
    /// re-develop must not deliver the whole roll to the album a second time.
    private func deliverToPhotos(_ roll: Roll) {
        guard savesToPhotos else { return }
        let stillFrames = roll.frames.filter { !$0.isVideo && $0.assetID == nil }
        let movieFrames = roll.frames.filter { $0.isVideo && $0.assetID == nil }
        let stills = stillFrames.map { frameURL(roll, index: $0.index) }
            .filter { fm.fileExists(atPath: $0.path) }
        let movies = movieFrames.map { videoURL(roll, index: $0.index) }
            .filter { fm.fileExists(atPath: $0.path) }
        // Only frames whose file is really there, in the order handed over —
        // the ids that come back line up with these.
        let orderedFrameIDs = stillFrames.filter { fm.fileExists(atPath: frameURL(roll, index: $0.index).path) }.map(\.id)
            + movieFrames.filter { fm.fileExists(atPath: videoURL(roll, index: $0.index).path) }.map(\.id)
        let rollID = roll.id
        photoDelivery(stills, movies) { [weak self] ids in
            guard let self, var live = self.rolls.first(where: { $0.id == rollID }) else { return }
            for (frameID, assetID) in zip(orderedFrameIDs, ids) {
                if let i = live.frames.firstIndex(where: { $0.id == frameID }) {
                    live.frames[i].assetID = assetID
                }
            }
            self.update(live)
        }
    }

    // MARK: - Reveal day notification

    private func scheduleRevealNotification(for roll: Roll, at date: Date) {
        guard schedulesNotifications else { return }
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = "Your roll is ready."
            content.body = "\(roll.stock.name) · \(roll.shotsUsed) frames, back from the lab."
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(
                timeInterval: max(1, date.timeIntervalSinceNow), repeats: false)
            let request = UNNotificationRequest(
                identifier: "reveal-\(roll.id.uuidString)", content: content, trigger: trigger)
            center.add(request)
        }
    }

    /// A roll born in the darkroom: outside photos developed by hand.
    /// Arrives on the shelf sealed in its envelope, like any other roll, and
    /// goes to Photos exactly as a developed camera roll does.
    ///
    /// `plan` is the roll fixed before developing (`Roll.labRoll`), and
    /// `prints` the developed prints by frame index — each already carrying
    /// its identity from its own encode (`PhotoArchive.identityJSON` of the
    /// plan's frame, handed to `FilmRenderer.develop`). A print that failed
    /// to develop is simply absent; its frame doesn't make the box.
    func addLabRoll(_ plan: Roll, prints: [Int: Data]) {
        var roll = plan
        roll.frames = plan.frames.filter { prints[$0.index] != nil }
        guard !roll.frames.isEmpty, !rolls.contains(where: { $0.id == plan.id }) else { return }
        try? fm.createDirectory(at: rollDir(roll.id), withIntermediateDirectories: true)
        for frame in roll.frames {
            try? prints[frame.index]?.write(to: frameURL(roll, index: frame.index), options: .atomic)
        }
        update(roll)
        ledger.fileOnce(roll: roll.id, .handDeveloped(
            stockID: roll.stockID, frames: roll.frames.count))
        // A finished roll is a finished roll: it counts toward the rating
        // prompt the same as one back from the camera's lab.
        rollsDeveloped += 1
        deliverToPhotos(roll)
    }

    /// Turn a crooked frame upright: rotate the developed file 90° clockwise
    /// and refresh its copy in Photos (delete + resave keeps them in sync).
    func rotateFrame(rollID: UUID, frameID: UUID) {
        guard let roll = rolls.first(where: { $0.id == rollID }),
              let idx = roll.frames.firstIndex(where: { $0.id == frameID }) else { return }
        let frame = roll.frames[idx]
        let url = developedURL(roll, frame: frame)
        let oldAsset = frame.assetID
        let isVideo = frame.isVideo
        let identityJSON = PhotoArchive.identityJSON(roll: roll, frame: frame)
        Task { @MainActor [weak self] in
            // The heavy re-encode happens off the main actor…
            let gate = self?.printGate
            await Task.detached(priority: .userInitiated) {
                // One writer per print at a time — the identity backfill
                // mustn't swap an unrotated copy back in under the rotation.
                await (gate ?? PrintFileGate()).withFile(url) {
                    if isVideo {
                        await Self.rotateVideo(at: url)
                    } else {
                        // Rotation re-encodes anyway — that encode carries the
                        // identity, so it's never lost and never stamped twice.
                        Self.rotateImage(at: url, identityJSON: identityJSON)
                    }
                }
            }.value
            // …then the bookkeeping comes home.
            guard let self else { return }
            if let oldAsset { PhotoSaver.deleteFromLibrary(assetIDs: [oldAsset]) }
            self.frameTick[frameID, default: 0] += 1
            // The video spin takes a beat or two — land it with a click so
            // the wait doesn't read as a dead button.
            if isVideo { Haptics.detent() }
            guard savesToPhotos else { return }
            self.photoDelivery(isVideo ? [] : [url], isVideo ? [url] : []) { [weak self] ids in
                guard let self,
                      var live = self.rolls.first(where: { $0.id == rollID }),
                      let i = live.frames.firstIndex(where: { $0.id == frameID }) else { return }
                live.frames[i].assetID = ids.first
                self.update(live)
            }
        }
    }

    // MARK: - Identity backfill

    /// Set once every print on the shelf has been checked for its identity.
    /// v2: runs again for Lab prints — which had none at all, or (where v1
    /// already ran) one without the Lab mark. Everything already right is
    /// skipped, so the second pass only touches what's missing.
    static let identityBackfillDoneKey = "printIdentityBackfill.v2"

    /// Serializes rewrites of a print file (rotation, identity stamp).
    let printGate = PrintFileGate()
    private var identityBackfill: Task<Void, Never>?

    /// Prints developed before identities were written at encode time
    /// (f6dc2d8) are HEIC files with no Revela identity: the old merge-stamp
    /// silently dropped it. Write it into each one, once, in the background —
    /// losslessly (`PhotoArchive.stamp(stillAt:)` copies the compressed image
    /// data untouched), skipping any print that already carries one. Copies
    /// already delivered to the Photos library can't be changed by the app;
    /// they keep whatever they were saved with.
    ///
    /// Returns the running pass (tests await it), or nil if it's done.
    @discardableResult
    func backfillPrintIdentitiesIfNeeded() -> Task<Void, Never>? {
        guard !defaults.bool(forKey: Self.identityBackfillDoneKey) else { return nil }
        if let identityBackfill { return identityBackfill }
        // A roll still developing gets its identity from its own encode.
        let prints: [(url: URL, json: String)] = rolls
            .filter { $0.status == .developed && !developingRollIDs.contains($0.id) }
            .flatMap { roll in
                roll.frames.filter { !$0.isVideo }.compactMap { frame in
                    PhotoArchive.identityJSON(roll: roll, frame: frame)
                        .map { (frameURL(roll, index: frame.index), $0) }
                }
            }
        let gate = printGate
        let task = Task.detached(priority: .utility) { [weak self] in
            var stamped = 0
            for print in prints {
                if Task.isCancelled { return }
                let url = print.url, json = print.json
                if await gate.withFile(url, {
                    PhotoArchive.backfillIdentity(stillAt: url, identityJSON: json)
                }) {
                    stamped += 1
                }
            }
            await self?.finishIdentityBackfill(checked: prints.count, stamped: stamped)
        }
        identityBackfill = task
        return task
    }

    private func finishIdentityBackfill(checked: Int, stamped: Int) {
        defaults.set(true, forKey: Self.identityBackfillDoneKey)
        identityBackfill = nil
        Self.log.info("""
            identity backfill: \(stamped, privacy: .public) of \(checked, privacy: .public) print(s) stamped
            """)
    }

    nonisolated static func rotateImage(at url: URL, identityJSON: String? = nil) {
        guard let data = try? Data(contentsOf: url),
              let image = CIImage(data: data, options: [.applyOrientationProperty: true]) else { return }
        let rotated = PhotoArchive.stamping(image.oriented(.right), identityJSON: identityJSON)
        let context = CIContext()
        if let out = context.heifRepresentation(of: rotated, format: .RGBA8,
                                                colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                                                options: [:]) {
            try? out.write(to: url, options: .atomic)
        }
    }

    nonisolated static func rotateVideo(at url: URL) async {
        let asset = AVURLAsset(url: url)
        guard let track = try? await asset.loadTracks(withMediaType: .video).first,
              let transform = try? await track.load(.preferredTransform),
              let naturalSize = try? await track.load(.naturalSize) else { return }
        let composition = AVMutableComposition()
        guard let compTrack = composition.addMutableTrack(withMediaType: .video,
                                                          preferredTrackID: kCMPersistentTrackID_Invalid),
              let duration = try? await asset.load(.duration) else { return }
        try? compTrack.insertTimeRange(CMTimeRange(start: .zero, duration: duration),
                                       of: track, at: .zero)
        if let audio = try? await asset.loadTracks(withMediaType: .audio).first,
           let compAudio = composition.addMutableTrack(withMediaType: .audio,
                                                       preferredTrackID: kCMPersistentTrackID_Invalid) {
            try? compAudio.insertTimeRange(CMTimeRange(start: .zero, duration: duration),
                                           of: audio, at: .zero)
        }
        // A display matrix must land the frame at the origin: rotate, then
        // translate the mapped rect back into positive space. A bare
        // rotation puts the picture off-canvas — "rotate did nothing."
        let combined = transform.concatenating(CGAffineTransform(rotationAngle: .pi / 2))
        let mapped = CGRect(origin: .zero, size: naturalSize).applying(combined)
        compTrack.preferredTransform = combined.concatenating(
            CGAffineTransform(translationX: -mapped.minX, y: -mapped.minY))
        let tmp = url.deletingLastPathComponent()
            .appendingPathComponent("rotated-\(UUID().uuidString).mov")
        let metadata = (try? await asset.load(.metadata)) ?? []
        // Passthrough is instant but picky — when it balks, re-encode
        // rather than silently doing nothing ("rotate didn't work").
        for preset in [AVAssetExportPresetPassthrough, AVAssetExportPresetHighestQuality] {
            guard let export = AVAssetExportSession(asset: composition,
                                                    presetName: preset) else { continue }
            // The identity metadata must survive the spin.
            export.metadata = metadata
            do {
                try await export.export(to: tmp, as: .mov)
                try? FileManager.default.removeItem(at: url)
                try? FileManager.default.moveItem(at: tmp, to: url)
                return
            } catch {
                try? FileManager.default.removeItem(at: tmp)
            }
        }
    }

    /// Toss one print — from the app, and (optionally) from Photos too.
    func deleteFrame(rollID: UUID, frameID: UUID, alsoLibrary: Bool) {
        guard var roll = rolls.first(where: { $0.id == rollID }),
              let idx = roll.frames.firstIndex(where: { $0.id == frameID }) else { return }
        let frame = roll.frames[idx]
        try? fm.removeItem(at: developedURL(roll, frame: frame))
        try? fm.removeItem(at: latentURL(roll, frame: frame))
        if alsoLibrary, let assetID = frame.assetID {
            PhotoSaver.deleteFromLibrary(assetIDs: [assetID])
        }
        roll.frames.remove(at: idx)
        if roll.frames.isEmpty {
            try? fm.removeItem(at: rollDir(roll.id))
            rolls.removeAll { $0.id == roll.id }
            save()
        } else {
            update(roll)
        }
    }

    /// Toss a whole box.
    func deleteRoll(rollID: UUID, alsoLibrary: Bool) {
        guard let roll = rolls.first(where: { $0.id == rollID }) else { return }
        if alsoLibrary {
            PhotoSaver.deleteFromLibrary(assetIDs: roll.frames.compactMap(\.assetID))
        }
        try? fm.removeItem(at: rollDir(roll.id))
        rolls.removeAll { $0.id == roll.id }
        save()
    }

    /// The envelope's been torn open — from now on it's a photo box.
    func markOpened(_ roll: Roll) {
        guard var r = rolls.first(where: { $0.id == roll.id }) else { return }
        r.opened = true
        update(r)
    }

    #if DEBUG
    /// Dev bypass: collapse the wait for a roll at the lab.
    func labMagic() {
        for i in rolls.indices {
            if case .atLab = rolls[i].status {
                rolls[i].status = .atLab(ready: Date())
            }
        }
        save()
        developIfReady()
    }
    #endif
}

/// One rewrite of a print file at a time. Rotation re-encodes a print in
/// place and the identity backfill swaps in a re-stamped copy; interleaved,
/// the later swap could put back pixels from before the rotation.
actor PrintFileGate {
    private var busy: Set<URL> = []
    private var waiting: [URL: [CheckedContinuation<Void, Never>]] = [:]

    @discardableResult
    func withFile<T: Sendable>(_ url: URL, _ body: @Sendable () async -> T) async -> T {
        let key = url.standardizedFileURL
        while busy.contains(key) {
            await withCheckedContinuation { waiting[key, default: []].append($0) }
        }
        busy.insert(key)
        let result = await body()
        busy.remove(key)
        wakeNext(key)
        return result
    }

    private func wakeNext(_ key: URL) {
        if let next = waiting[key]?.first {
            waiting[key]?.removeFirst()
            if waiting[key]?.isEmpty == true { waiting[key] = nil }
            next.resume()
        }
    }
}
