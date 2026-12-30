import SwiftUI

// The pictures on the plans screen. Every photograph is developed live by
// Revela's own pipeline (`StockSampleView`), so what sells a film is the film.

/// A strip of 35mm running past: the same photograph, a different film in
/// every frame.
struct FilmStripArt: View {
    var frameHeight: CGFloat = 168
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var stripWidth: CGFloat { FilmStripLength.width(frameHeight: frameHeight) }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { timeline in
            let t = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
            let travel = CGFloat((t * 14).truncatingRemainder(dividingBy: Double(stripWidth)))
            Color.clear
                .overlay(alignment: .leading) {
                    HStack(spacing: 0) {
                        FilmStripLength(frameHeight: frameHeight)
                        FilmStripLength(frameHeight: frameHeight)
                    }
                        .fixedSize()
                        .offset(x: -travel)
                }
        }
        .frame(height: frameHeight + 44)
        .clipped()
        .accessibilityHidden(true)
    }
}

/// One length of the strip. Its own view, so the running film only moves it
/// and never lays it out again.
private struct FilmStripLength: View {
    let frameHeight: CGFloat
    static let gap: CGFloat = 10

    static func width(frameHeight: CGFloat) -> CGFloat {
        (frameHeight * 0.75 + gap) * CGFloat(FilmStock.catalog.count)
    }

    var body: some View {
        VStack(spacing: 0) {
            FilmPerforations().frame(height: 22)
            HStack(spacing: Self.gap) {
                ForEach(FilmStock.catalog) { stock in
                    StockSampleView(stock: stock, scene: .street, side: 480)
                        .frame(width: frameHeight * 0.75, height: frameHeight)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                        .overlay(alignment: .bottomLeading) {
                            Text(verbatim: stock.name.uppercased())
                                .font(Theme.edge(8))
                                .foregroundStyle(.white)
                                .shadow(color: .black, radius: 2)
                                .padding(6)
                        }
                }
            }
            .padding(.trailing, Self.gap)
            FilmPerforations().frame(height: 22)
        }
        .frame(width: Self.width(frameHeight: frameHeight))
        .background(Color(red: 0.045, green: 0.03, blue: 0.028))
    }
}

/// Sprocket holes along one edge of the strip.
struct FilmPerforations: View {
    var body: some View {
        Canvas { context, size in
            let pitch: CGFloat = 21, hole = CGSize(width: 11, height: 8)
            var x: CGFloat = 5
            while x < size.width {
                let rect = CGRect(x: x, y: (size.height - hole.height) / 2, width: hole.width, height: hole.height)
                context.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(.white.opacity(0.16)))
                x += pitch
            }
        }
    }
}

/// Every box in the fridge, fanned like a hand of cards.
struct FilmFanArt: View {
    var body: some View {
        GeometryReader { geo in
            let films = FilmStock.catalog
            let middle = Double(films.count - 1) / 2
            let step = min(27, (geo.size.width - 90) / CGFloat(films.count - 1))
            ZStack {
                ForEach(Array(films.enumerated()), id: \.element.id) { i, stock in
                    let from = Double(i) - middle
                    FilmBoxView(stock: stock, scale: 1.0)
                        .rotationEffect(.degrees(from * 4.2), anchor: .bottom)
                        .offset(x: CGFloat(from) * step, y: CGFloat(from * from) * 1.1)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .frame(height: 142)
        .accessibilityHidden(true)
    }
}

/// The darkroom under its safelight: prints coming up in red on the line.
struct DarkroomArt: View {
    var body: some View {
        ZStack(alignment: .top) {
            Color(red: 0.10, green: 0.02, blue: 0.02)
            RadialGradient(colors: [ShopTheme.glow.opacity(0.75), .clear],
                           center: .init(x: 0.5, y: 0.0), startRadius: 4, endRadius: 260)
            // The line, and what hangs on it
            Capsule().fill(Color(white: 0.4)).frame(height: 1.5).padding(.top, 34)
            HStack(alignment: .top, spacing: 18) {
                hanging(.redwoods, FilmStock.stock(for: "panchro400"), tilt: -3)
                hanging(.street, FilmStock.stock(for: "silver3200"), tilt: 1.5)
                hanging(.harbor, FilmStock.stock(for: "chrome25"), tilt: 4)
            }
            .padding(.top, 28)
            // The tray on the bench
            VStack {
                Spacer()
                UnevenRoundedRectangle(topLeadingRadius: 5, bottomLeadingRadius: 16,
                                       bottomTrailingRadius: 16, topTrailingRadius: 5)
                    .fill(LinearGradient(colors: [Color(red: 0.52, green: 0.16, blue: 0.12),
                                                  Color(red: 0.26, green: 0.07, blue: 0.05)],
                                         startPoint: .top, endPoint: .bottom))
                    .frame(width: 210, height: 30)
                    .overlay(alignment: .top) {
                        Ellipse().fill(ShopTheme.light.opacity(0.35)).frame(width: 190, height: 8).offset(y: 2)
                    }
            }
        }
        .frame(height: 210)
        .clipped()
        .accessibilityHidden(true)
    }

    private func hanging(_ scene: SampleScene, _ stock: FilmStock, tilt: Double) -> some View {
        VStack(spacing: -3) {
            RoundedRectangle(cornerRadius: 1.5).fill(Color(red: 0.72, green: 0.56, blue: 0.40))
                .frame(width: 7, height: 15)
                .zIndex(1)
            StockSampleView(stock: stock, scene: scene, side: 320)
                .frame(width: 78, height: 100)
                .saturation(0)
                .colorMultiply(Color(red: 1.0, green: 0.36, blue: 0.28))
                .padding(4)
                .background(Color(red: 0.92, green: 0.42, blue: 0.34))
        }
        .rotationEffect(.degrees(tilt), anchor: .top)
        .shadow(color: .black.opacity(0.6), radius: 5, y: 4)
    }
}

/// The lab's clock, with one hour of it lit.
struct OneHourArt: View {
    var body: some View {
        ZStack {
            Circle().fill(Theme.paper)
            Path { path in
                path.move(to: CGPoint(x: 52, y: 52))
                path.addArc(center: CGPoint(x: 52, y: 52), radius: 43,
                            startAngle: .degrees(-90), endAngle: .degrees(-60), clockwise: false)
                path.closeSubpath()
            }
            .fill(ShopTheme.glow)
            ForEach(0..<12, id: \.self) { hour in
                Capsule()
                    .fill(Theme.ink.opacity(hour % 3 == 0 ? 0.9 : 0.4))
                    .frame(width: hour % 3 == 0 ? 3.5 : 2, height: hour % 3 == 0 ? 10 : 6)
                    .offset(y: -41)
                    .rotationEffect(.degrees(Double(hour) * 30))
            }
            Capsule().fill(Theme.ink).frame(width: 4, height: 26).offset(y: -12).rotationEffect(.degrees(30))
            Capsule().fill(Theme.ink).frame(width: 3, height: 38).offset(y: -18)
            Circle().fill(Theme.stopBath).frame(width: 9, height: 9)
        }
        .frame(width: 104, height: 104)
        .overlay(Circle().strokeBorder(Theme.stopBath, lineWidth: 5))
        .shadow(color: .black.opacity(0.5), radius: 8, y: 5)
        .accessibilityHidden(true)
    }
}

/// Prints straight out of the camera, still warm.
struct InstantArt: View {
    var body: some View {
        ZStack {
            card(.harbor, "sungold200").rotationEffect(.degrees(-13)).offset(x: -34, y: 4)
            card(.redwoods, "velvet50").rotationEffect(.degrees(11)).offset(x: 34, y: 5)
            card(.street, "instantsun").rotationEffect(.degrees(-1.5))
        }
        .frame(width: 168, height: 112)
        .accessibilityHidden(true)
    }

    private func card(_ scene: SampleScene, _ stock: String) -> some View {
        StockSampleView(stock: FilmStock.stock(for: stock), scene: scene, side: 320)
            .frame(width: 70, height: 72)
            .padding(5)
            .padding(.bottom, 14)
            .background(Theme.paper)
            .clipShape(RoundedRectangle(cornerRadius: 2))
            .shadow(color: .black.opacity(0.5), radius: 5, y: 3)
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
