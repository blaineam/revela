import CryptoKit
import MillerSuite
import XCTest
@testable import Revela

/// Who sees the way in, and whose plan counts.
@MainActor
final class SuiteMembershipTests: XCTestCase {
    /// Stands in for Apple's certificate chain: trusts one test key.
    private struct KeyTrust: SuiteTrust {
        let key: P256.Signing.PublicKey
        func leafKey(chain: [Data], at date: Date) throws -> P256.Signing.PublicKey { key }
    }

    private let signer = P256.Signing.PrivateKey()

    private func encode(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private func transaction(_ product: String, expires: Bool = true) throws -> String {
        var payload: [String: Any] = ["bundleId": "com.blainemiller.Blip",
                                      "productId": "com.blainemiller.Blip.suite.\(product)",
                                      "originalTransactionId": "1", "environment": "Production"]
        if expires { payload["expiresDate"] = Date().addingTimeInterval(86_400).timeIntervalSince1970 * 1000 }
        let header = try JSONSerialization.data(withJSONObject: ["alg": "ES256", "x5c": ["AAAA", "BBBB"]])
        let body = try JSONSerialization.data(withJSONObject: payload)
        let input = encode(header) + "." + encode(body)
        let signature = try signer.signature(for: Data(input.utf8))
        return input + "." + encode(signature.rawRepresentation)
    }

    /// Membership over an entitlement another app left in the shared store.
    private func makeMembership(holding product: String?, expires: Bool = true) async throws -> SuiteMembership {
        let catalog = try XCTUnwrap(SuiteConfig.catalog())
        let verifier = SuiteVerifier(trust: KeyTrust(key: signer.publicKey),
                                     allowedBundleIDs: catalog.sellingBundleIDs)
        let store = InMemoryEntitlementStore()
        if let product {
            let entitlement = try verifier.verify(transactionJWS: transaction(product, expires: expires),
                                                  renewalJWS: nil)
            try await store.save(entitlement)
        }
        let membership = SuiteMembership(access: SuiteAccess(verifier: verifier, stores: [store], catalog: catalog))
        await membership.refresh()
        return membership
    }

    func testEntryNeedsListedPlansOrAnOwnedOne() {
        XCTAssertFalse(SuiteConfig.showsEntry(plansListed: false, owned: false))
        XCTAssertTrue(SuiteConfig.showsEntry(plansListed: true, owned: false))
        XCTAssertTrue(SuiteConfig.showsEntry(plansListed: false, owned: true))
    }

    func testNothingOwned() async throws {
        let membership = try await makeMembership(holding: nil)
        XCTAssertFalse(membership.owned)
        XCTAssertFalse(membership.showsEntry)
    }

    /// Revela is as much a game as a utility: every plan opens it.
    func testEveryPlanCoversRevela() async throws {
        for product in ["suite.monthly", "suite.yearly", "playerwon.monthly", "playerwon.yearly",
                        "ultimate.monthly", "ultimate.yearly"] {
            let membership = try await makeMembership(holding: product)
            XCTAssertTrue(membership.owned, product)
            XCTAssertFalse(membership.ownsLifetime, product)
            XCTAssertTrue(membership.showsEntry, product)
        }
        let lifetime = try await makeMembership(holding: "ultimate.lifetime", expires: false)
        XCTAssertTrue(lifetime.owned)
        XCTAssertTrue(lifetime.ownsLifetime)
    }

    /// Nobody is offered what their plan already includes.
    func testWhatAPlanIncludes() async throws {
        let id = { (plan: String) in "com.blaineam.revela.suite.\(plan)" }
        let none = try await makeMembership(holding: nil)
        XCTAssertFalse(none.includes(planID: id("suite.monthly")))
        let suite = try await makeMembership(holding: "suite.monthly")
        XCTAssertTrue(suite.includes(planID: id("suite.yearly")))
        XCTAssertFalse(suite.includes(planID: id("playerwon.monthly")))
        XCTAssertFalse(suite.includes(planID: id("ultimate.lifetime")))
        let ultimate = try await makeMembership(holding: "ultimate.yearly")
        XCTAssertTrue(ultimate.includes(planID: id("playerwon.monthly")))
        XCTAssertTrue(ultimate.includes(planID: id("ultimate.monthly")))
        XCTAssertFalse(ultimate.includes(planID: id("ultimate.lifetime")), "a subscriber may still pay once")
        let lifetime = try await makeMembership(holding: "ultimate.lifetime", expires: false)
        XCTAssertTrue(lifetime.includes(planID: id("ultimate.lifetime")))
        XCTAssertTrue(lifetime.includes(planID: id("suite.yearly")))
    }

    func testRevelaSellsPlayerWonToo() {
        let ids = StoreKitSuiteSource.productIDs(bundleID: SuiteConfig.bundleID, family: SuiteConfig.family)
        let playerWon = ids.filter { SuiteProductID.parse($0)?.tier == .playerWon }
        XCTAssertEqual(playerWon, ["com.blaineam.revela.suite.playerwon.monthly",
                                   "com.blaineam.revela.suite.playerwon.yearly"])
        XCTAssertEqual(ids.count, 7, "both smaller plans, and Ultimate with its lifetime")
    }

    func testAnEndedPlanCoversNothing() throws {
        XCTAssertFalse(SuiteConfig.covers(nil))
        let ended = SuiteEntitlement(tier: .ultimate, productID: "com.blaineam.revela.suite.ultimate.yearly",
                                     sourceBundleID: SuiteConfig.bundleID, originalTransactionID: "1",
                                     expiresAt: Date().addingTimeInterval(-60), willAutoRenew: false,
                                     environment: .production, transactionJWS: "")
        XCTAssertFalse(SuiteConfig.covers(ended))
    }

    func testBundledRegistryAndRootShip() throws {
        XCTAssertEqual(SuiteConfig.catalog()?.family(of: SuiteConfig.bundleID), .both)
        XCTAssertEqual(SuiteConfig.catalog()?.family(of: "com.cenode.TechyOwlFlyer"), .game)
        XCTAssertNotNil(Bundle.main.url(forResource: "AppleRootCA-G3", withExtension: "cer"))
        XCTAssertNotNil(SuiteConfig.access())
    }

    /// The words on the buy button have to be readable over both ends of its color.
    @MainActor
    func testBuyButtonTextPassesContrast() throws {
        func luminance(_ hex: String) throws -> Double {
            let value = try XCTUnwrap(UInt32(hex.dropFirst(), radix: 16))
            let channels = [16, 8, 0].map { shift -> Double in
                let c = Double((value >> UInt32(shift)) & 255) / 255
                return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2]
        }
        let theme = RevelaPlansView.theme
        let text = try luminance(theme.onAccent)
        for accent in theme.accent {
            let ground = try luminance(accent)
            XCTAssertGreaterThanOrEqual((max(text, ground) + 0.05) / (min(text, ground) + 0.05), 4.5, accent)
        }
    }
}
