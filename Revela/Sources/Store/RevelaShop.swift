import Foundation
import MillerSuite
import Observation
import StoreKit

/// Buys, restores and reads back Revela's own purchases, and tells
/// `RevelaGate` what this person has. Prices always come from the App Store.
@MainActor @Observable
final class RevelaShop {
    static let shared = RevelaShop()

    /// People who bought Revela while it cost money keep everything, now and
    /// later. These values name the release that goes out with the free price:
    ///   - no build sold for money may be numbered `firstFreeBuild` or higher;
    ///   - `freeSince` is when the price drops. Earlier is safe, because the
    ///     build number still covers a later buyer. Check both on release day.
    /// Release order: price to free first, then this version.
    static let earlierBuyers = SuiteGrandfather.Cutoff(
        firstFreeBuild: 40,
        firstFreeMacVersion: "1.2.0",
        freeSince: Date(timeIntervalSince1970: 1_798_588_800),   // 2026-12-30 00:00 UTC
        stillPaid: false)

    private(set) var products: [String: Product] = [:]
    /// The product whose purchase is under way.
    private(set) var buying: String?
    private(set) var restoring = false
    private(set) var loading = false
    /// The last thing worth saying about a purchase, in the reader's language.
    private(set) var message: String?

    var busy: Bool { buying != nil || restoring }

    @ObservationIgnored private let gate: RevelaGate
    @ObservationIgnored private let membership: SuiteMembership
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var updates: Task<Void, Never>?
    /// Sold since launch. The receipt can lag a beat behind the sale.
    @ObservationIgnored private var soldNow: Set<String> = []

    private static let earlierBuyerKey = "revela.earlierBuyer"

    init(gate: RevelaGate? = nil, membership: SuiteMembership? = nil, defaults: UserDefaults = .standard) {
        self.gate = gate ?? .shared
        self.membership = membership ?? .shared
        self.defaults = defaults
    }

    // MARK: - Launch

    /// Call once at launch: asks what is owned, and listens for purchases
    /// that finish outside a buy button (approvals, offer codes, renewals,
    /// refunds, another device).
    func start() async {
        if updates == nil {
            updates = Task { [weak self] in
                for await update in Transaction.updates {
                    guard case .verified(let transaction) = update else { continue }
                    if transaction.revocationDate != nil { self?.soldNow.remove(transaction.productID) }
                    await transaction.finish()
                    await self?.refresh()
                }
            }
        }
        await refresh()
    }

    /// Ask every source again, and tell the gate.
    func refresh() async {
        await membership.refresh()
        let earlier = await boughtRevelaEarlier()
        guard RevelaGate.launch != .owner else { return }
        var bought: Set<String> = []
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result, transaction.revocationDate == nil,
                  transaction.productID.hasPrefix(RevelaProducts.prefix + "."),
                  SuiteProductID.parse(transaction.productID) == nil else { continue }
            bought.insert(transaction.productID)
        }
        // Not knowing isn't a no: a first launch stays unlocked until the App
        // Store has really answered.
        if earlier == nil, !membership.owned, !gate.hasAnswer { return }
        gate.apply(purchases: bought.union(soldNow), coversEverything: membership.owned || earlier == true)
    }

    /// Nil when nobody can say yet.
    private func boughtRevelaEarlier() async -> Bool? {
        // Tests start with a new customer and no App Store record.
        guard RevelaGate.launch == .live else { return false }
        switch await SuiteGrandfather.answer(cutoff: Self.earlierBuyers) {
        case .yes:
            defaults.set(true, forKey: Self.earlierBuyerKey)
            return true
        case .no:
            defaults.set(false, forKey: Self.earlierBuyerKey)
            return false
        case .unknown:
            // The record couldn't be read (offline, App Store down). That
            // isn't a no: go by the last answer, or by how old this install is.
            if let last = defaults.object(forKey: Self.earlierBuyerKey) as? Bool { return last }
            return Self.installIsFromBeforeFree ? true : nil
        }
    }

    /// Revela was on this device before it was free, so it was paid for.
    private static var installIsFromBeforeFree: Bool {
        guard let since = earlierBuyers.freeSince else { return false }
        let home = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
        let made = [home, home.appendingPathComponent("Library"), home.appendingPathComponent("Documents")]
            .compactMap { try? $0.resourceValues(forKeys: [.creationDateKey]).creationDate }
            .min()
        return made.map { $0 < since } ?? false
    }

    // MARK: - Prices

    /// Safe to call again if the first try found nothing.
    func load() async {
        guard products.isEmpty, !loading else { return }
        loading = true
        defer { loading = false }
        let found = (try? await Product.products(for: RevelaProducts.all)) ?? []
        products = Dictionary(found.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    /// "$1.99", or nil while the App Store hasn't answered.
    func price(_ id: String) -> String? { products[id]?.displayPrice }

    /// What buying every part by itself would cost, as "$29.86". Nil unless
    /// every price is known and the bundle really is cheaper.
    var separatePrice: String? {
        let parts = RevelaProducts.films.dropFirst() + [RevelaProducts.darkroom, RevelaProducts.instant,
                                                        RevelaProducts.oneHour]
        guard let everything = products[RevelaProducts.everything] else { return nil }
        let prices = parts.compactMap { products[$0]?.price }
        guard prices.count == parts.count else { return nil }
        let total = prices.reduce(Decimal(0), +)
        guard total > everything.price else { return nil }
        return total.formatted(everything.priceFormatStyle)
    }

    // MARK: - Buying

    /// A screen that has just opened doesn't repeat what the last one said.
    func clearMessage() {
        if !busy { message = nil }
    }

    @discardableResult
    func buy(_ id: String) async -> Bool {
        guard !busy else { return false }
        message = nil
        // A tap while the prices are still on their way waits for them.
        while loading { try? await Task.sleep(for: .milliseconds(50)) }
        if products[id] == nil { await load() }
        guard !busy else { return false }
        guard let product = products[id] else {
            message = String(localized: "The App Store isn’t answering right now. Try again in a moment.")
            return false
        }
        buying = id
        defer { buying = nil }
        do {
            switch try await product.purchase() {
            case .success(.verified(let transaction)):
                await transaction.finish()
                // It's theirs now. Everything else is asked again in the
                // background, because that can wait on iCloud.
                soldNow.insert(id)
                gate.apply(purchases: gate.access.purchases.union([id]),
                           coversEverything: gate.access.coversEverything)
                Task { await refresh() }
                Haptics.shutter()
                return true
            case .success(.unverified):
                message = String(localized: "The App Store couldn’t confirm this purchase.")
            case .pending:
                message = String(localized: "Waiting for approval. It opens by itself once it’s approved.")
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            message = String(localized: "The purchase didn’t go through.")
        }
        return false
    }

    func restore() async {
        guard !busy else { return }
        restoring = true
        message = nil
        defer { restoring = false }
        do {
            try await AppStore.sync()
            // Having bought the app itself is also something to restore. Only
            // ask Apple again when this device has no readable record of it.
            if case .verified? = try? await AppTransaction.shared {} else {
                _ = try? await AppTransaction.refresh()
            }
            await refresh()
            let found = gate.access.coversEverything || !gate.access.purchases.isEmpty
            message = found ? String(localized: "Your purchases are back.")
                : String(localized: "There was nothing to restore for this Apple Account.")
        } catch {
            message = String(localized: "Your purchases couldn’t be restored. Try again in a moment.")
        }
    }
}
