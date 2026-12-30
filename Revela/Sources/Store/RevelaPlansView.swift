import SwiftUI

/// The film counter: everything Revela sells, on one screen. The bundle comes
/// first and stays in reach at the bottom; each part can be bought by itself.
struct RevelaPlansView: View {
    /// What the person reached for; the screen opens there.
    var focus: RevelaOffer = .everything

    @Environment(\.dismiss) private var dismiss
    private let shop = RevelaShop.shared
    private let gate = RevelaGate.shared
    private let membership = SuiteMembership.shared
    /// Redraws when a roll comes home while the screen is up.
    @ObservedObject private var ledger = Ledger.shared
    @State private var showSuite = false
    @State private var choosingFree = false

    private var access: RevelaAccess { gate.access }
    private var rollsHome: Int { gate.rollsHome }

    var body: some View {
        VStack(spacing: 0) {
            if gate.hasAnswer {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 26) {
                            hero
                            VStack(spacing: 26) {
                                if case .film(let id) = focus, !access.ownsFilm(id) {
                                    wantedFilm(FilmStock.stock(for: id))
                                }
                                everything
                            }
                            .padding(.horizontal, 20)
                            films.id("film")
                            VStack(spacing: 26) {
                                darkroom.id(RevelaOffer.darkroom.id)
                                fasterLab.id("lab")
                                plans
                                smallPrint
                            }
                            .padding(.horizontal, 20)
                        }
                        .padding(.bottom, 28)
                        .frame(maxWidth: 760)
                        .frame(maxWidth: .infinity)
                    }
                    .onAppear { jump(proxy) }
                }
                if !access.hasEverything { bottomBar }
            } else {
                // First launch only: nobody is thanked or charged on a guess.
                ProgressView().tint(.white).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background {
            ZStack {
                ShopTheme.room
                RadialGradient(colors: [ShopTheme.glow.opacity(0.30), .clear],
                               center: .top, startRadius: 10, endRadius: 520)
            }
            .ignoresSafeArea()
        }
        .overlay(alignment: .topTrailing) { closeButton }
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("plans.root")
        .onAppear { PlansOffer.center.plansOpened() }
        .task { await shop.refresh() }
        .task {
            shop.clearMessage()
            await shop.load()
            await membership.loadPlans()
        }
        .sheet(isPresented: $showSuite) { SuiteView() }
        .sheet(isPresented: $choosingFree) { FilmChoiceView() }
    }

    private func jump(_ proxy: ScrollViewProxy) {
        switch focus {
        case .darkroom: proxy.scrollTo(focus.id, anchor: .top)
        case .oneHour, .instant: proxy.scrollTo("lab", anchor: .top)
        case .everything, .film, .freeFilm: break
        }
    }

    private var closeButton: some View {
        Button { dismiss() } label: {
            Image(systemName: "xmark")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(.white)
                .padding(10)
                .background(.black.opacity(0.55), in: Circle())
        }
        .accessibilityLabel(Text("Close"))
        .accessibilityIdentifier("plans.close")
        .padding(14)
        .clearOfStatusColumn()
    }

    // MARK: - Hero

    private var hero: some View {
        VStack(spacing: 16) {
            FilmStripArt()
                .rotationEffect(.degrees(-2))
                .padding(.top, 34)
            VStack(spacing: 6) {
                Text("Every film. Every look.")
                    .font(Theme.display(31))
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("plans.title")
                Text("One photo on \(FilmStock.catalog.count) films from seven decades. Load the one the moment deserves.")
                    .font(.callout)
                    .foregroundStyle(ShopTheme.quiet)
                    .multilineTextAlignment(.center)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 24)
        }
    }

    // MARK: - The film they reached for

    private func wantedFilm(_ stock: FilmStock) -> some View {
        card {
            StockSampleView(stock: stock, side: 1000)
                .frame(height: 260)
                .overlay(alignment: .bottomLeading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: stock.name).font(Theme.display(28))
                        Text(verbatim: "\(stock.year)  ·  ISO \(stock.iso)").font(Theme.edge(12)).opacity(0.85)
                    }
                    .shadow(color: .black.opacity(0.8), radius: 5)
                    .padding(16)
                }
                .overlay(alignment: .bottomTrailing) {
                    FilmBoxView(stock: stock, scale: 1).rotationEffect(.degrees(7)).padding(14)
                }
            VStack(alignment: .leading, spacing: 14) {
                Text(verbatim: stock.blurb).font(.callout).foregroundStyle(.white.opacity(0.9))
                BuyButton("Put it in my fridge", productID: RevelaProducts.film(stock.id),
                          owned: "In your fridge")
            }
            .padding(18)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("plans.wanted")
    }

    // MARK: - Everything

    private var everything: some View {
        card(highlighted: true) {
            FilmFanArt().padding(.top, 26).padding(.horizontal, 12)
            VStack(alignment: .leading, spacing: 14) {
                Text("Everything, now and later")
                    .font(Theme.display(25))
                    .accessibilityAddTraits(.isHeader)
                VStack(alignment: .leading, spacing: 9) {
                    point("All \(FilmStock.catalog.count) films, for photos and reels")
                    point("The darkroom, open today")
                    point("Instant and one-hour developing")
                    point("Every film and extra added later")
                }
                if gate.access.hasEverything {
                    ownedNote
                } else {
                    BuyButton("Get everything", productID: RevelaProducts.everything)
                    Group {
                        if let separate = shop.separatePrice {
                            Text("One payment, no subscription. Bought one by one, it’s \(separate).")
                        } else {
                            Text("One payment, no subscription.")
                        }
                    }
                    .font(.footnote)
                    .foregroundStyle(ShopTheme.quiet)
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
                }
            }
            .padding(18)
        }
    }

    private var ownedNote: some View {
        Label("Everything in Revela is yours, now and later. Thank you.", systemImage: "checkmark.seal.fill")
            .font(.system(size: 16, weight: .bold, design: .rounded))
            .foregroundStyle(ShopTheme.light)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("plans.owned")
    }

    private func point(_ text: LocalizedStringKey) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(ShopTheme.light)
                .frame(width: 24)
                .accessibilityHidden(true)
            Text(text).font(.callout.weight(.medium))
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - Films

    private var films: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("One box at a time").font(Theme.display(22)).accessibilityAddTraits(.isHeader)
                Text("Yours for good, for as many rolls as you shoot.")
                    .font(.subheadline).foregroundStyle(ShopTheme.quiet)
            }
            .padding(.horizontal, 20)
            if access.needsFilmChoice {
                Button { choosingFree = true } label: { Text("Pick your free film first") }
                    .buttonStyle(ShopButtonStyle(prominent: false))
                    .accessibilityIdentifier("plans.chooseFree")
                    .padding(.horizontal, 20)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 14) {
                    ForEach(FilmStock.catalog) { filmCard($0) }
                }
                .padding(.horizontal, 20)
            }
            .frame(height: 316)
        }
    }

    private func filmCard(_ stock: FilmStock) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            StockSampleView(stock: stock)
                .frame(width: 176, height: 204)
                .overlay(alignment: .bottomLeading) {
                    Text(verbatim: stock.year)
                        .font(Theme.edge(10))
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .background(.black.opacity(0.55), in: Capsule())
                        .padding(8)
                }
            VStack(alignment: .leading, spacing: 8) {
                Text(verbatim: stock.name)
                    .font(Theme.display(16)).lineLimit(1).minimumScaleFactor(0.7)
                filmAction(stock)
            }
            .padding(12)
        }
        .frame(width: 176)
        .background(ShopTheme.card)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(ShopTheme.edge))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("plans.film.\(stock.id)")
    }

    @ViewBuilder
    private func filmAction(_ stock: FilmStock) -> some View {
        let id = RevelaProducts.film(stock.id)
        if access.ownsFilm(stock.id) {
            Label(access.freeStockID == stock.id && !access.has(id) ? "Your free film" : "In your fridge",
                  systemImage: "checkmark.circle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(ShopTheme.light)
                .frame(height: 44)
        } else {
            Button {
                Task { await shop.buy(id) }
            } label: {
                Group {
                    if shop.buying == id {
                        ProgressView().tint(.white)
                    } else if let price = shop.price(id) {
                        Text(verbatim: price).monospacedDigit()
                    } else {
                        Image(systemName: "lock.fill")
                    }
                }
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Color(red: 0.76, green: 0.17, blue: 0.13), in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(shop.busy)
            .accessibilityLabel(Text("Buy \(stock.name)"))
            .accessibilityValue(Text(verbatim: shop.price(id) ?? ""))
            .accessibilityIdentifier("shop.buy.\(id)")
        }
    }

    // MARK: - The darkroom

    private var darkroom: some View {
        let open = gate.darkroomOpen
        return card {
            DarkroomArt()
            VStack(alignment: .leading, spacing: 14) {
                Text("The darkroom")
                    .font(Theme.display(23)).accessibilityAddTraits(.isHeader)
                Text("Bring in any photo you’ve ever taken. Rock the tray under the red light and watch it come up on your film.")
                    .font(.callout).foregroundStyle(.white.opacity(0.9))
                if open {
                    Label("The darkroom is open to you", systemImage: "checkmark.seal.fill")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(ShopTheme.light)
                        .accessibilityIdentifier("plans.darkroomOpen")
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        DarkroomProgress(rollsHome: rollsHome)
                        Text("It opens by itself after \(RevelaAccess.rollsToOpenDarkroom) developed rolls. You have \(rollsHome).")
                            .font(.footnote).foregroundStyle(ShopTheme.quiet)
                    }
                    BuyButton("Open it now", productID: RevelaProducts.darkroom)
                }
            }
            .padding(18)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("plans.darkroom")
    }

    // MARK: - A faster lab

    private var fasterLab: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text("A faster lab").font(Theme.display(22)).accessibilityAddTraits(.isHeader)
                Text("Overnight and send-away are always free.")
                    .font(.subheadline).foregroundStyle(ShopTheme.quiet)
            }
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 14) { oneHour; instant }.frame(minWidth: 620)
                VStack(spacing: 14) { oneHour; instant }
            }
        }
    }

    private var oneHour: some View {
        card {
            labRow("One-hour lab", "Drop off your roll and have the envelope back in an hour, on every roll.") { OneHourArt() }
            Group {
                if access.developsInstantly && !access.has(RevelaProducts.oneHour) {
                    Label("Comes with instant developing", systemImage: "checkmark.seal.fill")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(ShopTheme.light)
                        .frame(maxWidth: .infinity, minHeight: 50)
                } else {
                    BuyButton("Get the one-hour lab", productID: RevelaProducts.oneHour)
                }
            }
            .padding([.horizontal, .bottom], 18)
        }
    }

    private var instant: some View {
        card {
            labRow("Instant developing", "See each roll the moment you finish it. The one-hour lab comes with it.") { InstantArt() }
            BuyButton("Get instant developing", productID: RevelaProducts.instant)
                .padding([.horizontal, .bottom], 18)
        }
    }

    private func labRow(_ title: LocalizedStringKey, _ detail: LocalizedStringKey,
                        @ViewBuilder art: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            art()
                .frame(maxWidth: .infinity)
                .frame(height: 128)
            Text(title).font(Theme.display(19)).accessibilityAddTraits(.isHeader)
            Text(detail).font(.callout).foregroundStyle(.white.opacity(0.9))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
    }

    // MARK: - Miller Suite, Player Won, Ultimate

    @ViewBuilder
    private var plans: some View {
        if membership.showsEntry {
            card {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Use more of my apps?")
                        .font(Theme.display(21)).accessibilityAddTraits(.isHeader)
                    Text("Miller Suite, Player Won and Ultimate each include everything in Revela, plus the paid features of my other apps or games.")
                        .font(.callout).foregroundStyle(.white.opacity(0.9))
                    Button { showSuite = true } label: { Text("See the plans") }
                        .buttonStyle(ShopButtonStyle(prominent: false))
                        .accessibilityIdentifier("plans.suite")
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(18)
            }
        }
    }

    // MARK: - Small print

    private var smallPrint: some View {
        VStack(spacing: 16) {
            Text("Paid features are completely optional. This is one of more than 24 apps that one person makes as a hobby project, not as a full-time job. Your support funds new features and the fixes each new device and software update requires. If you find it useful, it is appreciated, and the app keeps working either way.")
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("plans.supportNote")
            Button {
                Task { await shop.restore() }
            } label: {
                if shop.restoring { ProgressView().tint(.white) } else { Text("Restore purchases").underline() }
            }
            .disabled(shop.busy)
            .accessibilityIdentifier("plans.restore")
            if access.hasEverything { ShopMessage() }
            HStack(spacing: 24) {
                Link("Terms of Use", destination: SuiteView.termsURL)
                Link("Privacy Policy", destination: SuiteView.privacyURL)
            }
        }
        .font(.footnote)
        .foregroundStyle(ShopTheme.quiet)
        .tint(ShopTheme.quiet)
    }

    private var bottomBar: some View {
        VStack(spacing: 8) {
            ShopMessage()       // here it's in sight, whichever button was pressed
            BuyButton("Get everything", productID: RevelaProducts.everything)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
        .background(ShopTheme.room.opacity(0.97).ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Rectangle().fill(ShopTheme.edge).frame(height: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("plans.bottomBar")
    }

    // MARK: - Card

    private func card(highlighted: Bool = false, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 0, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(ShopTheme.card)
            .clipShape(RoundedRectangle(cornerRadius: 22))
            .overlay {
                RoundedRectangle(cornerRadius: 22)
                    .strokeBorder(highlighted ? AnyShapeStyle(LinearGradient(colors: [ShopTheme.light, ShopTheme.glow],
                                                                             startPoint: .top, endPoint: .bottom))
                                              : AnyShapeStyle(ShopTheme.edge),
                                  lineWidth: highlighted ? 2 : 1)
            }
    }
}
