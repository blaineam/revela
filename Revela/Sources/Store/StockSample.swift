import SwiftUI

/// The photographs the film counter prints on every stock (bundled art).
enum SampleScene: String, CaseIterable, Identifiable {
    case redwoods = "DemoPrint3"
    case street = "DemoPrint1"
    case harbor = "DemoPrint0"

    var id: String { rawValue }

    /// The photograph that shows a stock at its best.
    static func best(for stock: FilmStock) -> SampleScene {
        switch stock.id {
        case "velvet50", "chrome64", "motion8": return .redwoods
        case "tungsten500t", "flash99", "silver3200", "panchro400", "drugstore400": return .street
        default: return .harbor
        }
    }
}

/// Develops the samples once each, off the main thread, and keeps them.
@MainActor
final class StockSamples {
    static let shared = StockSamples()
    private let cache = NSCache<NSString, UIImage>()

    private func key(_ stock: FilmStock, _ scene: SampleScene, _ side: CGFloat) -> NSString {
        "\(stock.id)|\(scene.rawValue)|\(Int(side))" as NSString
    }

    func ready(_ stock: FilmStock, _ scene: SampleScene, side: CGFloat) -> UIImage? {
        cache.object(forKey: key(stock, scene, side))
    }

    func develop(_ stock: FilmStock, _ scene: SampleScene, side: CGFloat) async -> UIImage? {
        if let ready = ready(stock, scene, side: side) { return ready }
        let name = scene.rawValue
        let print = await Task.detached(priority: .userInitiated) { () -> UIImage? in
            guard let photo = UIImage(named: name) else { return nil }
            return FilmRenderer.shared.sample(of: photo, on: stock, maxDimension: side)
        }.value
        if let print { cache.setObject(print, forKey: key(stock, scene, side)) }
        return print
    }
}

/// One photograph on one film, filling whatever frame it's given. Until it's
/// developed the stock's own colors hold the place.
struct StockSampleView: View {
    let stock: FilmStock
    var scene: SampleScene
    /// Longest side of the developed sample, in pixels.
    var side: CGFloat = 480

    @State private var photo: UIImage?

    init(stock: FilmStock, scene: SampleScene? = nil, side: CGFloat = 480) {
        self.stock = stock
        self.scene = scene ?? .best(for: stock)
        self.side = side
    }

    var body: some View {
        Color.clear
            .overlay {
                if let photo {
                    Image(uiImage: photo)
                        .resizable()
                        .scaledToFill()
                        .transition(.opacity)
                } else {
                    LinearGradient(colors: stock.swatch, startPoint: .topLeading, endPoint: .bottomTrailing)
                }
            }
            .clipped()
            .contentShape(Rectangle())
            .accessibilityHidden(true)
            .task(id: "\(stock.id)|\(scene.rawValue)") {
                if let ready = StockSamples.shared.ready(stock, scene, side: side) {
                    photo = ready
                    return
                }
                let developed = await StockSamples.shared.develop(stock, scene, side: side)
                guard !Task.isCancelled else { return }
                withAnimation(.easeInOut(duration: 0.25)) { photo = developed }
            }
    }
}

/// A paper price sticker, the kind a shop puts on a box. A small lock while
/// the App Store hasn't said what it costs.
struct PriceSticker: View {
    let price: String?
    var size: CGFloat = 11

    var body: some View {
        Group {
            if let price {
                Text(verbatim: price)
                    .font(.system(size: size, weight: .heavy, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            } else {
                Image(systemName: "lock.fill").font(.system(size: size * 0.9, weight: .bold))
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, size * 0.55)
        .padding(.vertical, size * 0.3)
        .background(Theme.stopBath, in: RoundedRectangle(cornerRadius: 3))
        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(.white.opacity(0.85), lineWidth: 1))
        .shadow(color: .black.opacity(0.35), radius: 1.5, y: 1)
        .rotationEffect(.degrees(-6))
    }
}
