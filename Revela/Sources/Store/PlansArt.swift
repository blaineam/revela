import SwiftUI

// The pictures on the plans screen. Every photograph is developed live by
// Revela's own pipeline (`StockSampleView`), so what sells a film is the film.

/// The top of the screen: fresh prints on the line, under the safelight.
struct RevelaHeroArt: View {
    private struct Hung: Identifiable {
        let id: Int
        let scene: SampleScene
        let stock: String
        /// Where the print's middle sits and how wide it is, as fractions of the picture.
        let x, y, width: CGFloat
        let tilt: Double
    }

    private static let narrow = [
        Hung(id: 0, scene: .redwoods, stock: "velvet50", x: 0.12, y: 0.45, width: 0.40, tilt: -5),
        Hung(id: 1, scene: .harbor, stock: "chrome25", x: 0.90, y: 0.43, width: 0.40, tilt: 5),
        Hung(id: 2, scene: .street, stock: "velvet50", x: 0.50, y: 0.50, width: 0.48, tilt: -1.5)
    ]
    private static let wide = [
        Hung(id: 0, scene: .redwoods, stock: "velvet50", x: 0.09, y: 0.44, width: 0.18, tilt: -4),
        Hung(id: 1, scene: .harbor, stock: "chrome25", x: 0.91, y: 0.43, width: 0.18, tilt: 4),
        Hung(id: 2, scene: .street, stock: "silver3200", x: 0.28, y: 0.48, width: 0.20, tilt: 3),
        Hung(id: 3, scene: .redwoods, stock: "portrait400", x: 0.72, y: 0.48, width: 0.20, tilt: -3),
        Hung(id: 4, scene: .street, stock: "velvet50", x: 0.50, y: 0.50, width: 0.24, tilt: -1.5)
    ]

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let prints = size.width > size.height * 1.35 ? Self.wide : Self.narrow
            ZStack {
                Color(red: 0.05, green: 0.02, blue: 0.03)
                RadialGradient(colors: [Color(red: 1.0, green: 0.25, blue: 0.14),
                                        Color(red: 0.74, green: 0.10, blue: 0.10),
                                        Color(red: 0.36, green: 0.04, blue: 0.07), .clear],
                               center: .init(x: 0.5, y: -0.02), startRadius: 0, endRadius: size.height * 0.95)
                Path { line in
                    line.move(to: CGPoint(x: 0, y: size.height * 0.17))
                    line.addQuadCurve(to: CGPoint(x: size.width, y: size.height * 0.14),
                                      control: CGPoint(x: size.width / 2, y: size.height * 0.26))
                }
                .stroke(Color(red: 1.0, green: 0.62, blue: 0.52).opacity(0.7), lineWidth: 1.5)
                ForEach(prints) { hung in
                    // A tall phone hangs them by its width, a wide window by its height.
                    let width = min(size.width * hung.width, size.height * 0.52)
                    print(hung, width: width)
                        .position(x: size.width * hung.x, y: size.height * hung.y)
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func print(_ hung: Hung, width: CGFloat) -> some View {
        StockSampleView(stock: FilmStock.stock(for: hung.stock), scene: hung.scene, side: 900)
            .padding(width * 0.055)
            .background(Color(red: 0.96, green: 0.95, blue: 0.93))
            .frame(width: width, height: width * 1.28)
            .overlay(alignment: .top) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(LinearGradient(colors: [Color(red: 1.0, green: 0.54, blue: 0.43),
                                                  Color(red: 0.80, green: 0.20, blue: 0.14)],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: width * 0.07, height: width * 0.15)
                    .offset(y: -width * 0.07)
            }
            .rotationEffect(.degrees(hung.tilt), anchor: .top)
            .shadow(color: .black.opacity(0.55), radius: 12, y: 8)
    }
}

/// One photograph, a different film in every strip of it.
struct FilmMoodsArt: View {
    private static let stocks = ["velvet50", "panchro400", "portrait400", "tungsten500t"].map(FilmStock.stock(for:))

    var body: some View {
        GeometryReader { geo in
            let strip = geo.size.width / CGFloat(Self.stocks.count)
            HStack(spacing: 0) {
                ForEach(Self.stocks) { stock in
                    StockSampleView(stock: stock, scene: .street, side: 900)
                        .frame(width: strip, height: geo.size.height)
                        .overlay(alignment: .bottom) {
                            Text(verbatim: stock.name)
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                                .lineLimit(2)
                                .minimumScaleFactor(0.7)
                                .multilineTextAlignment(.center)
                                .foregroundStyle(.white)
                                .shadow(color: .black, radius: 3)
                                .padding(.horizontal, 4)
                                .padding(.bottom, 10)
                                .frame(width: strip)
                                .background(alignment: .bottom) {
                                    LinearGradient(colors: [.clear, .black.opacity(0.65)],
                                                   startPoint: .top, endPoint: .bottom)
                                        .frame(height: 80)
                                }
                        }
                        .overlay(alignment: .leading) {
                            if stock != Self.stocks.first { Rectangle().fill(.white.opacity(0.9)).frame(width: 1.5) }
                        }
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// A roll of one film in front of a photograph taken on it.
struct FilmRollArt: View {
    let stock: FilmStock

    var body: some View {
        StockSampleView(stock: stock, side: 480)
            .overlay {
                LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .center, endPoint: .bottom)
            }
            .overlay(alignment: .bottomLeading) {
                FilmRoll(stock: stock)
                    .frame(width: 44, height: 80)
                    .rotationEffect(.degrees(-7))
                    .padding(10)
            }
            .accessibilityHidden(true)
    }
}

/// A 35mm cassette in the stock's own colors.
private struct FilmRoll: View {
    let stock: FilmStock

    /// "Velvet 50" is Velvet, 50.
    private var words: (name: String, number: String) {
        guard let gap = stock.name.lastIndex(of: " ") else { return (stock.name, "\(stock.iso)") }
        return (String(stock.name[..<gap]), String(stock.name[stock.name.index(after: gap)...]))
    }

    var body: some View {
        VStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 1.5).fill(Color(white: 0.3)).frame(width: 16, height: 7)
            ZStack {
                RoundedRectangle(cornerRadius: 4)
                    .fill(LinearGradient(colors: [Color(white: 0.28), Color(white: 0.9), Color(white: 0.55), Color(white: 0.22)],
                                         startPoint: .leading, endPoint: .trailing))
                VStack(spacing: 2) {
                    Text(verbatim: words.number)
                        .font(Theme.display(17))
                        .minimumScaleFactor(0.5)
                    Text(verbatim: words.name.uppercased())
                        .font(.system(size: 6.5, weight: .heavy))
                        .minimumScaleFactor(0.6)
                }
                .lineLimit(1)
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.5), radius: 1.5)
                .padding(.horizontal, 3)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background {
                    ZStack {
                        LinearGradient(colors: stock.swatch, startPoint: .top, endPoint: .bottom)
                        // Round, not flat.
                        LinearGradient(colors: [.black.opacity(0.55), .clear, .white.opacity(0.18), .black.opacity(0.5)],
                                       startPoint: .leading, endPoint: .trailing)
                    }
                }
                .padding(.vertical, 6)
            }
        }
        .shadow(color: .black.opacity(0.6), radius: 5, y: 3)
    }
}

/// A print coming up in the tray, under red light.
struct DarkroomTrayArt: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                Color(red: 0.06, green: 0.02, blue: 0.03)
                RadialGradient(colors: [ShopTheme.glow, Color(red: 0.70, green: 0.09, blue: 0.10).opacity(0.5), .clear],
                               center: .top, startRadius: 2, endRadius: h * 1.1)
                Capsule().fill(Color(red: 1.0, green: 0.70, blue: 0.63))
                    .frame(width: 48, height: 14)
                    .shadow(color: ShopTheme.glow, radius: 18)
                    .position(x: w / 2, y: 5)
                tray(width: min(w * 0.76, h * 1.5), height: h * 0.52)
                    .position(x: w / 2, y: h * 0.69)
            }
        }
        .clipped()
        .accessibilityHidden(true)
    }

    private func tray(width: CGFloat, height: CGFloat) -> some View {
        ZStack {
            Tray(inset: 0)
                .fill(LinearGradient(colors: [Color(red: 0.37, green: 0.10, blue: 0.13), Color(red: 0.63, green: 0.17, blue: 0.18)],
                                     startPoint: .top, endPoint: .bottom))
            Tray(inset: 0.04)
                .fill(LinearGradient(colors: [Color(red: 0.16, green: 0.03, blue: 0.05), Color(red: 0.29, green: 0.05, blue: 0.08)],
                                     startPoint: .top, endPoint: .bottom))
            StockSampleView(stock: FilmStock.stock(for: "panchro400"), scene: .harbor, side: 700)
                .colorMultiply(Color(red: 1.0, green: 0.42, blue: 0.34))
                .padding(5)
                .background(Color(red: 1.0, green: 0.62, blue: 0.54))
                .frame(width: width * 0.50, height: height * 0.68)
                .rotationEffect(.degrees(-3))
            // The developer, rocking over it.
            VStack(spacing: height * 0.11) {
                ForEach(0..<6, id: \.self) { i in
                    Ripple(phase: Double(i) * 1.9)
                        .stroke(Color(red: 1.0, green: 0.69, blue: 0.61).opacity(0.24), lineWidth: 1.3)
                        .frame(height: 3)
                }
            }
            .padding(.horizontal, width * 0.09)
        }
        .frame(width: width, height: height)
        .shadow(color: .black.opacity(0.6), radius: 14, y: 6)
    }

    /// Wider at the near edge.
    private struct Tray: Shape {
        let inset: CGFloat
        func path(in rect: CGRect) -> Path {
            let side = rect.width * inset, edge = rect.height * inset * 1.4, lean = rect.width * 0.08
            return Path { p in
                p.move(to: CGPoint(x: rect.minX + lean + side, y: rect.minY + edge))
                p.addLine(to: CGPoint(x: rect.maxX - lean - side, y: rect.minY + edge))
                p.addLine(to: CGPoint(x: rect.maxX - side, y: rect.maxY - edge))
                p.addLine(to: CGPoint(x: rect.minX + side, y: rect.maxY - edge))
                p.closeSubpath()
            }
        }
    }

    private struct Ripple: Shape {
        let phase: Double
        func path(in rect: CGRect) -> Path {
            Path { p in
                for step in 0...40 {
                    let x = rect.minX + rect.width * CGFloat(step) / 40
                    let y = rect.midY + CGFloat(sin(Double(step) * 0.7 + phase)) * 2.2
                    if step == 0 { p.move(to: CGPoint(x: x, y: y)) } else { p.addLine(to: CGPoint(x: x, y: y)) }
                }
            }
        }
    }
}

/// The same print three times, coming up out of nothing.
struct InstantDevelopingArt: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height, side = min(w * 0.30, h * 0.62)
            ZStack {
                LinearGradient(colors: [Color(red: 1.0, green: 0.35, blue: 0.24), Color(red: 0.84, green: 0.14, blue: 0.42),
                                        Color(red: 0.36, green: 0.11, blue: 0.56)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                card(side, shown: 0.14).rotationEffect(.degrees(-8)).position(x: w * 0.20, y: h * 0.52)
                card(side, shown: 0.5).rotationEffect(.degrees(2)).position(x: w * 0.50, y: h * 0.49)
                card(side, shown: 1).rotationEffect(.degrees(9)).position(x: w * 0.80, y: h * 0.52)
            }
        }
        .clipped()
        .accessibilityHidden(true)
    }

    private func card(_ side: CGFloat, shown: Double) -> some View {
        StockSampleView(stock: FilmStock.stock(for: "instantsun"), scene: .street, side: 600)
            .opacity(shown)
            .background(Color(red: 0.89, green: 0.84, blue: 0.80))
            .padding(side * 0.07)
            .padding(.bottom, side * 0.15)
            .background(Theme.paper)
            .frame(width: side, height: side * 1.2)
            .shadow(color: .black.opacity(0.4), radius: 9, y: 5)
    }
}

/// How far the free way into the darkroom has come: one film canister for
/// each roll that has to come home.
struct DarkroomProgress: View {
    let rollsHome: Int

    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<RevelaAccess.rollsToOpenDarkroom, id: \.self) { i in
                let home = i < rollsHome
                VStack(spacing: 1) {
                    RoundedRectangle(cornerRadius: 1).frame(width: 6, height: 3)
                    RoundedRectangle(cornerRadius: 2.5).frame(height: 19)
                }
                .foregroundStyle(home ? ShopTheme.light : .white.opacity(0.16))
                .shadow(color: home ? ShopTheme.glow.opacity(0.8) : .clear, radius: 4)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(min(rollsHome, RevelaAccess.rollsToOpenDarkroom)) of \(RevelaAccess.rollsToOpenDarkroom) rolls developed"))
    }
}
