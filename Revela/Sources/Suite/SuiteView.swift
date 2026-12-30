import SwiftUI
import MillerSuite

/// The plans that cover Revela and more: Miller Suite, Player Won and Ultimate.
/// Reached from the film counter and the owner's manual. Every price comes
/// from StoreKit.
struct SuiteView: View {
    static let termsURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    static let privacyURL = URL(string: "https://wemiller.com/privacy/")!

    @Environment(\.dismiss) private var dismiss
    private let membership = SuiteMembership.shared
    private var paywall: SuitePaywallModel { membership.paywall }

    private let surface = Color.white.opacity(0.07)
    private let secondary = Color.white.opacity(0.72)

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(verbatim: "MILLER SUITE")
                    .font(.caption.weight(.heavy))
                    .kerning(2)
                    .foregroundStyle(secondary)
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .semibold))
                        .padding(9)
                        .background(surface, in: Circle())
                }
                .accessibilityLabel(Text("Close"))
                .accessibilityIdentifier("suite.close")
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)
            .padding(.bottom, 6)
            .clearOfStatusColumn()

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("One plan, many apps")
                            .font(Theme.display(22))
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("suite.title")
                        Text("Every plan includes everything in Revela, plus the paid features of my other apps or games.")
                            .font(.footnote)
                            .foregroundStyle(secondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)

                    if membership.owned {
                        Label("Your plan is active, and everything in Revela is yours. Thank you.", systemImage: "checkmark.seal.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.green)
                            .accessibilityIdentifier("suite.owned")
                    }

                    ForEach(plans) { row($0) }

                    if let message = paywall.message {
                        // The package reports in English; the app's catalog carries each sentence.
                        Text(LocalizedStringKey(message))
                            .font(.footnote)
                            .foregroundStyle(secondary)
                            .accessibilityIdentifier("suite.message")
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Suite covers my utility apps, Player Won covers my games, and Ultimate covers them all. Revela is in every one.")
                        Text("A subscription renews until you cancel it in your Apple Account settings. Ultimate Lifetime is one payment with nothing to cancel.")
                        Text("Paid features are completely optional. This is one of more than 24 apps that one person makes as a hobby project, not as a full-time job. Your support funds new features and the fixes each new device and software update requires. If you find it useful, it is appreciated, and the app keeps working either way.")
                            .accessibilityIdentifier("suite.supportNote")
                    }
                    .font(.footnote)
                    .foregroundStyle(secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 20)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }

            footer
        }
        .foregroundStyle(.white)
        .background(Theme.darkroom.ignoresSafeArea())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("suite.root")
        .preferredColorScheme(.dark)
        .task {
            await RevelaShop.shared.refresh()
            await membership.loadPlans()
        }
    }

    // MARK: - Plans

    /// The package lists Player Won as Revela's own plan; its id says which it is.
    private func tier(_ plan: SuitePaywallModel.Plan) -> SuiteTier? {
        plan.tier ?? SuiteProductID.parse(plan.id)?.tier
    }

    /// Suite, Player Won, Ultimate; monthly before yearly before lifetime.
    private var plans: [SuitePaywallModel.Plan] {
        paywall.plans.sorted { a, b in
            let one = tier(a) ?? .suite, two = tier(b) ?? .suite
            return one == two ? a.kind.rawValue < b.kind.rawValue : one < two
        }
    }

    private func row(_ plan: SuitePaywallModel.Plan) -> some View {
        let selected = paywall.selected == plan.id
        return Button {
            paywall.selected = plan.id
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    title(plan).font(.subheadline.weight(.semibold))
                    subtitle(plan).font(.caption).foregroundStyle(secondary)
                }
                Spacer(minLength: 8)
                Text(verbatim: plan.displayPrice).font(.headline)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? Theme.stopBath : secondary)
                    .accessibilityHidden(true)
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(selected ? Theme.stopBath : .white.opacity(0.12), lineWidth: selected ? 2 : 1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("suite.plan.\(tier(plan)?.rawValue ?? "own").\(period(plan))")
    }

    private func period(_ plan: SuitePaywallModel.Plan) -> String {
        switch plan.kind {
        case .monthly: "monthly"
        case .yearly: "yearly"
        case .lifetime: "lifetime"
        }
    }

    private func title(_ plan: SuitePaywallModel.Plan) -> Text {
        switch (plan.kind, tier(plan)) {
        case (.lifetime, _): Text("Ultimate Lifetime")
        case (.monthly, .ultimate): Text("Ultimate Monthly")
        case (.yearly, .ultimate): Text("Ultimate Yearly")
        case (.monthly, .playerWon): Text("Player Won Monthly")
        case (.yearly, .playerWon): Text("Player Won Yearly")
        case (.monthly, _): Text("Suite Monthly")
        case (.yearly, _): Text("Suite Yearly")
        }
    }

    private func subtitle(_ plan: SuitePaywallModel.Plan) -> Text {
        switch plan.kind {
        case .monthly: Text("Billed monthly")
        case .yearly:
            if let days = plan.trialDays { Text("\(days)-day free trial, then yearly") } else { Text("Billed yearly") }
        case .lifetime: Text("One payment. Every app and game, for good.")
        }
    }

    // MARK: - Buy, restore, legal

    private var footer: some View {
        VStack(spacing: 7) {
            if !membership.ownsLifetime, !paywall.plans.isEmpty {
                Button {
                    Task { await paywall.buySelected() }
                } label: {
                    Group {
                        if paywall.busy {
                            ProgressView().tint(.white)
                        } else if paywall.selectedPlan?.kind == .lifetime {
                            Text("Buy once")
                        } else if let days = paywall.selectedPlan?.trialDays {
                            Text("Try \(days) days free")
                        } else {
                            Text("Subscribe")
                        }
                    }
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 3)
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.stopBath)
                .controlSize(.large)
                .disabled(paywall.busy || paywall.selectedPlan == nil)
                .accessibilityIdentifier("suite.buy")

                if let line = renewalLine {
                    Text(verbatim: line)
                        .font(.caption2)
                        .foregroundStyle(secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("suite.renewal")
                }
            }
            HStack(spacing: 24) {
                Button("Restore purchases") { Task { await paywall.restore() } }
                    .disabled(paywall.busy)
                    .accessibilityIdentifier("suite.restore")
                Button("Redeem offer code") { Task { await SuiteOfferCode.present() } }
                    .accessibilityIdentifier("suite.redeem")
            }
            .font(.footnote.weight(.semibold))
            HStack(spacing: 24) {
                Link("Terms of Use", destination: Self.termsURL)
                Link("Privacy Policy", destination: Self.privacyURL)
            }
            .font(.caption)
        }
        .tint(.white)
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
        .background(Theme.surface.ignoresSafeArea(edges: .bottom))
    }

    /// Trial, the price billed afterwards, renewal and where to cancel (App Review 3.1.2(c)).
    private var renewalLine: String? {
        guard let plan = paywall.selectedPlan, plan.kind != .lifetime else { return nil }
        return SuiteCopy.renewalLine(period: plan.kind == .yearly ? .year : .month,
                                     trialDays: plan.trialDays, price: plan.displayPrice)
    }
}
