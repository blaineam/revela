import SwiftUI

/// The one free film: every box out of the fridge, the same photograph
/// developed on each, and a single choice that stands.
struct FilmChoiceView: View {
    @Environment(\.dismiss) private var dismiss
    private let gate = RevelaGate.shared
    private let shop = RevelaShop.shared

    @State private var stock: FilmStock
    @State private var scene: SampleScene
    @State private var confirming = false
    /// Hands the chosen stock to whoever asked. Without one the screen closes.
    private let onChosen: ((FilmStock) -> Void)?

    init(initial: FilmStock? = nil, onChosen: ((FilmStock) -> Void)? = nil) {
        // A film they already bought would waste the free choice.
        let access = RevelaGate.shared.access
        let wished = initial ?? FilmStock.stock(for: "sungold200")
        let first = access.ownsFilm(wished.id)
            ? FilmStock.catalog.first { !access.ownsFilm($0.id) } ?? wished
            : wished
        _stock = State(initialValue: first)
        _scene = State(initialValue: .best(for: first))
        self.onChosen = onChosen
    }

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width > 700
            ZStack {
                backdrop
                VStack(spacing: 0) {
                    header
                    if wide {
                        HStack(alignment: .center, spacing: 32) {
                            photoPrint(maxHeight: geo.size.height * 0.62)
                            VStack(spacing: 18) { story; boxes; footer }
                                .frame(maxWidth: 420)
                        }
                        .padding(.horizontal, 32)
                        .frame(maxHeight: .infinity)
                    } else {
                        ScrollView {
                            VStack(spacing: 14) {
                                photoPrint(maxHeight: max(210, geo.size.height * 0.40))
                                story
                            }
                            .padding(.top, 4)
                            .padding(.bottom, 10)
                        }
                        .scrollBounceBehavior(.basedOnSize)
                        boxes
                        footer
                    }
                }
            }
        }
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("choice.root")
        .task { await shop.load() }
        .confirmationDialog(Text("Make \(stock.name) your free film?"), isPresented: $confirming,
                            titleVisibility: .visible) {
            Button("Choose \(stock.name)") { choose() }
            Button("Keep looking", role: .cancel) {}
        } message: {
            Text("It’s yours for good, as many rolls as you like. You choose once.")
        }
    }

    private func choose() {
        gate.chooseFreeFilm(stock)
        SoundEngine.shared.play(.boxOpen)
        Haptics.shutter()
        if let onChosen { onChosen(stock) } else { dismiss() }
    }

    // MARK: Pieces

    private var backdrop: some View {
        ZStack {
            ShopTheme.room
            RadialGradient(colors: [ShopTheme.glow.opacity(0.42), .clear],
                           center: .init(x: 0.5, y: 0.30), startRadius: 10, endRadius: 460)
        }
        .ignoresSafeArea()
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Pick your free film")
                    .font(Theme.display(26))
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("choice.title")
                Text("One box is on the house. Shoot as many rolls of it as you like.")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.82))
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 12)
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .bold))
                    .padding(10)
                    .background(.black.opacity(0.35), in: Circle())
            }
            .accessibilityLabel(Text("Close"))
            .accessibilityIdentifier("choice.close")
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
        .padding(.bottom, 10)
        .clearOfStatusColumn()
    }

    /// The photograph as a paper print. Tapping it puts the next one on the
    /// same film.
    private func photoPrint(maxHeight: CGFloat) -> some View {
        Button {
            let all = SampleScene.allCases
            let next = ((all.firstIndex(of: scene) ?? 0) + 1) % all.count
            SoundEngine.shared.play(.photoFlip, volume: 0.5)
            withAnimation(.snappy) { scene = all[next] }
        } label: {
            StockSampleView(stock: stock, scene: scene, side: 1000)
                .aspectRatio(3.0 / 4.0, contentMode: .fit)
                .overlay(alignment: .bottomTrailing) {
                    Label("Another photo", systemImage: "arrow.triangle.2.circlepath")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(.black.opacity(0.55), in: Capsule())
                        .padding(8)
                }
                .padding(9)
                .padding(.bottom, 22)
                .background(Theme.paper)
                .overlay(alignment: .bottom) {
                    Text(verbatim: "REVELA  ·  \(stock.name.uppercased())")
                        .font(Theme.edge(9))
                        .foregroundStyle(Theme.ink.opacity(0.65))
                        .padding(.bottom, 9)
                }
                .clipShape(RoundedRectangle(cornerRadius: 3))
                .shadow(color: .black.opacity(0.55), radius: 18, y: 10)
        }
        .buttonStyle(.plain)
        .frame(maxHeight: maxHeight)
        .rotationEffect(.degrees(-1.2))
        .accessibilityLabel(Text("A photo on \(stock.name). Shows another photo."))
        .accessibilityIdentifier("choice.print")
    }

    private var story: some View {
        VStack(spacing: 6) {
            Text(verbatim: stock.name)
                .font(Theme.display(27))
                .contentTransition(.opacity)
                .accessibilityIdentifier("choice.name")
            Text(verbatim: "\(stock.year)  ·  ISO \(stock.iso)")
                .font(Theme.edge(12))
                .foregroundStyle(.white.opacity(0.75))
            Text(verbatim: stock.blurb)
                .font(.callout)
                .multilineTextAlignment(.center)
                .foregroundStyle(.white.opacity(0.9))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 24)
        }
        .animation(.easeInOut(duration: 0.2), value: stock)
    }

    private var boxes: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .bottom, spacing: 12) {
                    ForEach(FilmStock.catalog.filter { $0 == stock || !gate.access.ownsFilm($0.id) }) { candidate in
                        box(candidate).id(candidate.id)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 12)
            }
            .onAppear { proxy.scrollTo(stock.id, anchor: .center) }
            .onChange(of: stock) { _, chosen in
                withAnimation(.snappy) { proxy.scrollTo(chosen.id, anchor: .center) }
            }
        }
        .frame(height: 124)
    }

    private func box(_ candidate: FilmStock) -> some View {
        let picked = candidate == stock
        return Button {
            Haptics.detent()
            withAnimation(.snappy) { stock = candidate }
        } label: {
            FilmBoxView(stock: candidate)
                .scaleEffect(picked ? 1.12 : 0.9, anchor: .bottom)
                .opacity(picked ? 1 : 0.72)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: candidate.name))
        .accessibilityAddTraits(picked ? .isSelected : [])
        .accessibilityIdentifier("choice.stock.\(candidate.id)")
    }

    private var footer: some View {
        VStack(spacing: 8) {
            Button {
                confirming = true
            } label: {
                Text("Choose \(stock.name), free")
            }
            .buttonStyle(ShopButtonStyle())
            .accessibilityIdentifier("choice.choose")
            Group {
                if let price = shop.price(RevelaProducts.film(stock.id)) {
                    Text("The other films are \(price) each, whenever you want one.")
                } else {
                    Text("The other films can join it whenever you want one.")
                }
            }
            .font(.footnote)
            .foregroundStyle(.white.opacity(0.75))
            .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 14)
        .frame(maxWidth: 520)
    }
}

/// What comes up when a box is picked up in the fridge: the free choice, a
/// film that's for sale, or the back of a box that's theirs. It turns into the
/// next one by itself, so choosing or buying leads straight to loading it.
struct FridgeBoxSheet: View {
    let stock: FilmStock
    private let gate = RevelaGate.shared
    @State private var chosen: FilmStock?
    @State private var showEverything = false

    var body: some View {
        Group {
            if gate.access.needsFilmChoice, !gate.access.ownsFilm(stock.id) {
                FilmChoiceView(initial: stock) { chosen = $0 }
            } else if gate.isForSale(stock), chosen == nil {
                FilmForSaleView(stock: stock, showEverything: $showEverything)
            } else {
                StockDetailView(stock: chosen ?? stock)
            }
        }
        // Held here, so buying from the counter doesn't pull it away along
        // with the page that opened it.
        .sheet(isPresented: $showEverything) { RevelaPlansView() }
        .animation(.easeInOut(duration: 0.3), value: gate.access)
    }
}

/// One film with a price on it.
struct FilmForSaleView: View {
    let stock: FilmStock
    @Environment(\.dismiss) private var dismiss
    @State private var scene: SampleScene
    @Binding private var showEverything: Bool

    init(stock: FilmStock, showEverything: Binding<Bool>) {
        self.stock = stock
        _showEverything = showEverything
        _scene = State(initialValue: .best(for: stock))
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 18) {
                    StockSampleView(stock: stock, scene: scene, side: 1200)
                        .aspectRatio(4.0 / 4.6, contentMode: .fit)
                        .overlay {
                            LinearGradient(colors: [.clear, .clear, ShopTheme.room],
                                           startPoint: .top, endPoint: .bottom)
                        }
                        .overlay(alignment: .bottom) {
                            HStack(alignment: .bottom, spacing: 16) {
                                FilmBoxView(stock: stock, scale: 1.0).rotationEffect(.degrees(-5))
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(verbatim: stock.name)
                                        .font(Theme.display(30))
                                        .accessibilityAddTraits(.isHeader)
                                        .accessibilityIdentifier("sale.name")
                                    Text(verbatim: "\(stock.year)  ·  ISO \(stock.iso)")
                                        .font(Theme.edge(12)).opacity(0.85)
                                }
                                .shadow(color: .black.opacity(0.8), radius: 5)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 20)
                        }
                    Text(verbatim: stock.blurb)
                        .font(.title3)
                        .foregroundStyle(.white.opacity(0.92))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 20)
                    HStack(spacing: 10) {
                        ForEach(SampleScene.allCases) { other in
                            Button { withAnimation(.snappy) { scene = other } } label: {
                                StockSampleView(stock: stock, scene: other, side: 240)
                                    .frame(height: 76)
                                    .clipShape(RoundedRectangle(cornerRadius: 9))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 9)
                                            .strokeBorder(other == scene ? ShopTheme.light : .clear, lineWidth: 2.5)
                                    }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Text("Another photo"))
                            .accessibilityAddTraits(other == scene ? .isSelected : [])
                        }
                    }
                    .padding(.horizontal, 20)
                }
                .padding(.bottom, 16)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            VStack(spacing: 9) {
                ShopMessage()
                BuyButton("Put it in my fridge", productID: RevelaProducts.film(stock.id), owned: "In your fridge")
                Button { showEverything = true } label: { Text("Or get every film and the darkroom") }
                    .buttonStyle(ShopButtonStyle(prominent: false))
                    .accessibilityIdentifier("sale.everything")
                Text("One payment. Yours for good, for as many rolls as you shoot.")
                    .font(.footnote)
                    .foregroundStyle(ShopTheme.quiet)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(maxWidth: 560)
        }
        .background(ShopTheme.room.ignoresSafeArea())
        .overlay(alignment: .topTrailing) {
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .bold))
                    .padding(10)
                    .background(.black.opacity(0.55), in: Circle())
            }
            .accessibilityLabel(Text("Close"))
            .accessibilityIdentifier("sale.close")
            .padding(14)
            .clearOfStatusColumn()
        }
        .foregroundStyle(.white)
        .preferredColorScheme(.dark)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("sale.root")
        .task {
            RevelaShop.shared.clearMessage()
            await RevelaShop.shared.load()
        }
        .task { await RevelaShop.shared.refresh() }
    }
}
