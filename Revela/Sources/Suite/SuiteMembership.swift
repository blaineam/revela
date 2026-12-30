import Foundation
import MillerSuite
import Observation
import StoreKit

/// Revela's side of the Miller Suite. Revela is a paid download with nothing
/// further to unlock: it sells the Suite and Ultimate plans (which open paid
/// features in the other apps and support this one), recognises an owner, and
/// shares a plan bought here with the other apps through the keychain group
/// and the Suite's private iCloud container.
enum SuiteConfig {
    static let bundleID = "com.blaineam.revela"
    /// `<team>.com.blainemiller.suite`: the keychain group every app of the Suite shares.
    static let keychainGroup = "8ZVSPZYSVF.com.blainemiller.suite"
    static let keychainService = "com.blainemiller.suite.entitlement"
    static let cloudContainer = "iCloud.com.blainemiller.suite"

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

    let paywall = SuitePaywallModel(bundleID: SuiteConfig.bundleID, family: .utility)
    /// A Suite or Ultimate plan covers Revela, bought here or in another app.
    private(set) var owned = false
    /// That plan is the one-time Ultimate Lifetime.
    private(set) var ownsLifetime = false

    @ObservationIgnored private let access: SuiteAccess?
    @ObservationIgnored private var updates: Task<Void, Never>?

    init(access: SuiteAccess? = SuiteConfig.access()) {
        self.access = access
        paywall.onPurchased = { [weak self] in await self?.refresh() }
    }

    var showsEntry: Bool {
        SuiteConfig.showsEntry(plansListed: !paywall.plans.isEmpty, owned: owned)
    }

    /// Call once at launch: finishes Suite purchases that arrive outside a
    /// buy button (offer codes, approvals, renewals) and shares what is owned.
    func start() async {
        if updates == nil {
            updates = Task { [weak self] in
                for await update in Transaction.updates {
                    guard case .verified(let transaction) = update,
                          SuiteProductID.parse(transaction.productID) != nil else { continue }
                    await transaction.finish()
                    await self?.refresh()
                }
            }
        }
        await refresh()
    }

    func refresh() async {
        guard let access else { return }
        let entitlement = await access.refresh()
        owned = await access.covers(bundleID: SuiteConfig.bundleID)
        ownsLifetime = owned && (entitlement?.isLifetime ?? false)
    }

    /// Prices from StoreKit; safe to call again if the first try found none.
    func loadPlans() async {
        if paywall.plans.isEmpty { await paywall.load() }
    }
}
