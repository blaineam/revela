import Foundation

/// How fast the lab turns a roll around. Nothing changes but the anticipation.
enum LabService: String, Codable, CaseIterable, Identifiable {
    case rush, overnight, sendAway

    var id: String { rawValue }

    var label: String {
        switch self {
        case .rush: return "Rush · 1 hour"
        case .overnight: return "Overnight"
        case .sendAway: return "Send-away · 3 days"
        }
    }

    var interval: TimeInterval {
        switch self {
        case .rush: return 60 * 60
        case .overnight: return 12 * 60 * 60
        case .sendAway: return 3 * 24 * 60 * 60
        }
    }
}

struct Frame: Codable, Identifiable {
    let id: UUID
    let index: Int          // 1-based, like the counter
    let capturedAt: Date
    var isRaw: Bool = false   // latent is a DNG rather than HEIF
    var isVideo: Bool = false // latent is a movie scene
    var duration: Double?     // scene length in seconds, for reels
    var assetID: String?      // Photos-library identity, for cross-deletion

    init(id: UUID, index: Int, capturedAt: Date, isRaw: Bool,
         isVideo: Bool = false, duration: Double? = nil) {
        self.id = id
        self.index = index
        self.capturedAt = capturedAt
        self.isRaw = isRaw
        self.isVideo = isVideo
        self.duration = duration
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        index = try c.decode(Int.self, forKey: .index)
        capturedAt = try c.decode(Date.self, forKey: .capturedAt)
        isRaw = try c.decodeIfPresent(Bool.self, forKey: .isRaw) ?? false
        isVideo = try c.decodeIfPresent(Bool.self, forKey: .isVideo) ?? false
        duration = try c.decodeIfPresent(Double.self, forKey: .duration)
        assetID = try c.decodeIfPresent(String.self, forKey: .assetID)
    }
}

/// What the microphone does during motion scenes.
enum AudioMode: String, Codable, CaseIterable, Identifiable {
    case silent   // authentic: home movies never had sound
    case vinyl    // mic audio, developed with a warm record-player character

    var id: String { rawValue }
    var label: String {
        switch self {
        case .silent: return "Silent · authentic"
        case .vinyl: return "Mic · vinyl"
        }
    }
}

/// One roll of film, from the fridge to the shelf.
struct Roll: Codable, Identifiable {
    enum Status: Codable, Equatable {
        case loaded            // in the camera
        case atLab(ready: Date)
        case developed
    }

    let id: UUID
    let stockID: String
    let capacity: Int       // 12 / 24 / 36
    let honest: Bool
    var audioMode: AudioMode = .silent
    var service: LabService
    let loadedAt: Date
    var status: Status
    var frames: [Frame]

    /// Non-nil = a motion reel: fixed run time instead of exposures.
    var reelSeconds: Double?
    /// The envelope stays sealed until its ceremonial opening.
    var opened: Bool = true
    /// The day the developed roll actually came back.
    var receivedAt: Date?
    /// The day the roll went in — how long it rode in the camera is
    /// `droppedOffAt − loadedAt`, and the lab's own wait doesn't count.
    var droppedOffAt: Date?
    /// Made in the darkroom (the Lab) from outside photos, not shot on film
    /// in the camera. Carried in every print's identity so a restore from
    /// Photos rebuilds it as a Lab roll.
    var handDeveloped: Bool = false

    enum CodingKeys: String, CodingKey {
        case id, stockID, capacity, honest, audioMode, service, loadedAt, status, frames, reelSeconds, opened, receivedAt, droppedOffAt, handDeveloped
    }

    init(id: UUID, stockID: String, capacity: Int, honest: Bool, audioMode: AudioMode,
         service: LabService, loadedAt: Date, status: Status, frames: [Frame],
         reelSeconds: Double? = nil) {
        self.id = id; self.stockID = stockID; self.capacity = capacity
        self.honest = honest; self.audioMode = audioMode; self.service = service
        self.loadedAt = loadedAt; self.status = status; self.frames = frames
        self.reelSeconds = reelSeconds
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        stockID = try c.decode(String.self, forKey: .stockID)
        capacity = try c.decode(Int.self, forKey: .capacity)
        honest = try c.decode(Bool.self, forKey: .honest)
        audioMode = try c.decodeIfPresent(AudioMode.self, forKey: .audioMode) ?? .silent
        service = try c.decode(LabService.self, forKey: .service)
        loadedAt = try c.decode(Date.self, forKey: .loadedAt)
        status = try c.decode(Status.self, forKey: .status)
        frames = try c.decode([Frame].self, forKey: .frames)
        reelSeconds = try c.decodeIfPresent(Double.self, forKey: .reelSeconds)
        opened = try c.decodeIfPresent(Bool.self, forKey: .opened) ?? true
        receivedAt = try c.decodeIfPresent(Date.self, forKey: .receivedAt)
        droppedOffAt = try c.decodeIfPresent(Date.self, forKey: .droppedOffAt)
        handDeveloped = try c.decodeIfPresent(Bool.self, forKey: .handDeveloped)
            ?? looksHandDeveloped
    }

    /// Lab rolls written before `handDeveloped` existed, recognised by the
    /// shape only the darkroom ever gave a roll: born developed, stamped
    /// received in the same instant it was loaded, never dropped off, never
    /// honest, stills only. A camera roll always spends at least the time
    /// it takes to shoot and develop between those two dates.
    private var looksHandDeveloped: Bool {
        guard status == .developed, !honest, reelSeconds == nil, droppedOffAt == nil,
              audioMode == .silent, service == .rush,
              let receivedAt, abs(receivedAt.timeIntervalSince(loadedAt)) < 1 else { return false }
        return frames.allSatisfy { !$0.isVideo && !$0.isRaw }
    }

    /// How long the roll rode in the camera before it went in, in whole days.
    /// Nil until it's been dropped off — never guessed.
    var carryDays: Int? {
        guard let droppedOffAt else { return nil }
        return max(0, Int(droppedOffAt.timeIntervalSince(loadedAt) / 86_400))
    }

    var stock: FilmStock { FilmStock.stock(for: stockID) }
    var shotsUsed: Int { frames.count }
    var shotsLeft: Int { capacity - frames.count }
    var usedSeconds: Double { frames.compactMap(\.duration).reduce(0, +) }
    var remainingSeconds: Double { max(0, (reelSeconds ?? 0) - usedSeconds) }
    var isFull: Bool {
        if reelSeconds != nil { return remainingSeconds < 1 }
        return shotsLeft <= 0
    }

    var isReadyToReveal: Bool {
        if case .atLab(let ready) = status { return Date() >= ready }
        return false
    }

    static func new(stock: FilmStock, capacity: Int, honest: Bool,
                    audioMode: AudioMode, service: LabService,
                    reelSeconds: Double? = nil) -> Roll {
        Roll(id: UUID(), stockID: stock.id, capacity: capacity, honest: honest,
             audioMode: audioMode, service: service, loadedAt: Date(),
             status: .loaded, frames: [], reelSeconds: reelSeconds)
    }

    /// A Lab roll, decided before a single print is developed: its id, its
    /// frames' ids and its dates are fixed up front so every print can carry
    /// its identity from its own encode. Arrives developed and sealed.
    static func labRoll(stock: FilmStock, prints count: Int, at date: Date = Date()) -> Roll {
        var roll = Roll(id: UUID(), stockID: stock.id, capacity: count, honest: false,
                        audioMode: .silent, service: .rush, loadedAt: date,
                        status: .developed,
                        frames: (0..<count).map {
                            Frame(id: UUID(), index: $0 + 1, capturedAt: date, isRaw: false)
                        })
        roll.handDeveloped = true
        roll.opened = false
        roll.receivedAt = date
        return roll
    }
}
