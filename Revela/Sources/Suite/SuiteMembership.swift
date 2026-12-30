import Foundation
import MillerSuite
import Observation
import StoreKit

/// Revela's side of the Miller Suite. Revela is as much a game as a utility, so
/// every plan covers it: Miller Suite, Player Won and Ultimate each open
/// everything sold here (`RevelaAccess`). It sells those plans too, recognises
/// one bought in another app, and shares one bought here with the others
/// through the keychain group and the Suite's private iCloud container.
enum SuiteConfig {
    static let bundleID = "com.blaineam.revela"
    /// `<team>.com.blainemiller.suite`: the keychain group every app of the Suite shares.
    static let keychainGroup = "8ZVSPZYSVF.com.blainemiller.suite"
    static let keychainService = "com.blainemiller.suite.entitlement"
    static let cloudContainer = "iCloud.com.blainemiller.suite"

    /// The shared package lists an app as a utility or a game, and offers the
    /// Player Won plans only in games. Revela sells them as well.
    static let playerWonIDs = [SuitePeriod.monthly, .yearly].map {
        SuiteProductID(bundleID: bundleID, tier: .playerWon, period: $0).string
    }

    /// Whether a plan opens Revela: any running one does.
    static func covers(_ entitlement: SuiteEntitlement?, at now: Date = Date()) -> Bool {
        guard let entitlement else { return false }
        return entitlement.covers(family: .utility, at: now) || entitlement.covers(family: .game, at: now)
    }

    static func catalog(in bundle: Bundle = .main) -> SuiteCatalog? {
        guard let url = bundle.url(forResource: "miller-suite-registry", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? SuiteCatalog(registryJSON: data)
    }

    static func access(in bundle: Bundle = .main) -> SuiteAccess? {
        guard let url = bundle.url(forResource: "AppleRootCA-G3", withExtension: "cer"),
              let root = try? Data(contentsOf: url),
              let catalog = catalog(in: bundle) else { return nil }
        let verifier = SuiteVerifier.forThisBuild(trust: AppleChainTrust(rootCertificateDER: root),
                                                  allowedBundleIDs: catalog.sellingBundleIDs)
        var stores: [any SuiteEntitlementStore] = [
            KeychainEntitlementStore(accessGroup: keychainGroup, service: keychainService)
        ]
        // CKContainer traps where the container is not in the app's
        // entitlements, which is the case in an unsigned simulator build.
        #if !targetEnvironment(simulator)
        stores.append(CloudKitEntitlementStore(containerID: cloudContainer))
        #endif
        return SuiteAccess(verifier: verifier, stores: stores,
                           own: StoreKitSuiteSource(bundleID: bundleID), catalog: catalog)
    }

    /// The way in shows only when there is something behind it: plans the
    /// App Store actually listed, or a plan this person already has.
    static func showsEntry(plansListed: Bool, owned: Bool) -> Bool {
        plansListed || owned
    }
}

/// What the screen and its entry point observe.
@MainActor @Observable
final class SuiteMembership {
    static let shared = SuiteMembership()

    let paywall = SuitePaywallModel(bundleID: SuiteConfig.bundleID, family: .utility,
                                    ownSubscriptionIDs: SuiteConfig.playerWonIDs)
    /// A Miller Suite, Player Won or Ultimate plan, bought here or in another app.
    private(set) var owned = false
    /// That plan is the one-time Ultimate Lifetime.
    private(set) var ownsLifetime = false
    /// Which family of plans it is.
    private(set) var tier: SuiteTier?

    @ObservationIgnored private let access: SuiteAccess?

    init(access: SuiteAccess? = SuiteConfig.access()) {
        self.access = access
        paywall.onPurchased = { await RevelaShop.shared.refresh() }
    }

    var showsEntry: Bool {
        SuiteConfig.showsEntry(plansListed: !paywall.plans.isEmpty, owned: owned)
    }

    /// Reads every source again and shares what is owned. `RevelaShop` calls
    /// this at launch and whenever a purchase changes.
    func refresh() async {
        guard let access else { return }
        let entitlement = await access.refresh()
        owned = SuiteConfig.covers(entitlement)
        ownsLifetime = owned && (entitlement?.isLifetime ?? false)
        tier = owned ? entitlement?.tier : nil
    }

    /// Whether what they have already includes the plan with this product id.
    /// A subscriber may still buy Ultimate Lifetime.
    func includes(planID: String) -> Bool {
        guard owned, let tier, let plan = SuiteProductID.parse(planID) else { return false }
        if ownsLifetime { return true }
        return !plan.isLifetime && (tier == .ultimate || tier == plan.tier)
    }

    /// Prices from StoreKit; safe to call again if the first try found none.
    func loadPlans() async {
        if paywall.plans.isEmpty { await paywall.load() }
    }
}
