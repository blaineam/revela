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
    var isRaw: Bool = false // latent is a Bayer DNG rather than HEIF

    init(id: UUID, index: Int, capturedAt: Date, isRaw: Bool) {
        self.id = id
        self.index = index
        self.capturedAt = capturedAt
        self.isRaw = isRaw
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        index = try c.decode(Int.self, forKey: .index)
        capturedAt = try c.decode(Date.self, forKey: .capturedAt)
        isRaw = try c.decodeIfPresent(Bool.self, forKey: .isRaw) ?? false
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
    var service: LabService
    let loadedAt: Date
    var status: Status
    var frames: [Frame]

    var stock: FilmStock { FilmStock.stock(for: stockID) }
    var shotsUsed: Int { frames.count }
    var shotsLeft: Int { capacity - frames.count }
    var isFull: Bool { shotsLeft <= 0 }

    var isReadyToReveal: Bool {
        if case .atLab(let ready) = status { return Date() >= ready }
        return false
    }

    static func new(stock: FilmStock, capacity: Int, honest: Bool, service: LabService) -> Roll {
        Roll(id: UUID(), stockID: stock.id, capacity: capacity, honest: honest,
             service: service, loadedAt: Date(), status: .loaded, frames: [])
    }
}
