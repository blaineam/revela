import Foundation
import SwiftUI

/// Split-tone tint applied by scene luminance inside the color cube.
struct Tint {
    var r: Double
    var g: Double
    var b: Double
}

/// A film stock: the story on the box and the recipe behind it.
/// Recipe parameters feed `CubeBuilder` (color response) and `FilmRenderer`
/// (grain, halation, optics). Values are first-pass tunings; each stock gets
/// a dedicated calibration pass against reference scans before release.
struct FilmStock: Identifiable, Hashable {
    enum Kind: String, Codable {
        case colorNegative, slide, blackAndWhite, instant, cine
    }

    let id: String
    let name: String
    let year: String
    let iso: Int
    let kind: Kind
    let blurb: String

    // Color response (baked into a 64³ cube)
    var warmth: Tint            // per-channel exposure multipliers
    var gamma: Tint             // per-channel contrast shaping
    var sCurve: Double          // 0…1 strength of the filmic S
    var toe: Double             // shadow lift/crush: negative crushes
    var saturation: Double      // 1 = neutral
    var shadowTint: Tint        // multiplied in at luma 0
    var highlightTint: Tint     // multiplied in at luma 1
    var bwMix: Tint?            // non-nil = monochrome, panchromatic weights

    // Texture & optics
    var bloom: Double           // 0…1 highlight diffusion (era optics glow)
    var grainAmount: Double     // 0…1 blend strength
    var grainSize: Double       // blur radius of the grain plate, px @ 4032w
    var halation: Double        // 0…1 red highlight bleed
    var vignette: Double        // 0…1

    // Fridge presentation
    var swatch: [Color]

    static func == (lhs: FilmStock, rhs: FilmStock) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

extension FilmStock {
    static let catalog: [FilmStock] = [
        FilmStock(
            id: "chrome25", name: "Chrome 25", year: "1954", iso: 25, kind: .slide,
            blurb: "The projector-tray legend. Reds like nothing since, shadows like ink.",
            warmth: Tint(r: 1.07, g: 1.0, b: 0.90),
            gamma: Tint(r: 1.10, g: 1.13, b: 1.18), sCurve: 0.66, toe: -0.1,
            saturation: 1.32,
            shadowTint: Tint(r: 0.90, g: 0.94, b: 1.05), highlightTint: Tint(r: 1.07, g: 1.0, b: 0.93),
            bwMix: nil,
            bloom: 0.1, grainAmount: 0.11, grainSize: 1.0, halation: 0.08, vignette: 0.19,
            swatch: [Color(red: 0.11, green: 0.23, blue: 0.29), Color(red: 0.78, green: 0.25, blue: 0.16), Color(red: 0.91, green: 0.71, blue: 0.29)]
        ),
        FilmStock(
            id: "panchro400", name: "Panchro 400", year: "1962", iso: 400, kind: .blackAndWhite,
            blurb: "Reportage in a can. Charcoal blacks, silver sparkle, grain you can lean on.",
            warmth: Tint(r: 1.0, g: 1.0, b: 1.0),
            gamma: Tint(r: 1.0, g: 1.0, b: 1.0), sCurve: 0.74, toe: -0.08,
            saturation: 0,
            shadowTint: Tint(r: 1.0, g: 1.0, b: 1.0), highlightTint: Tint(r: 1.0, g: 1.0, b: 1.0),
            bwMix: Tint(r: 0.30, g: 0.55, b: 0.15),
            bloom: 0.08, grainAmount: 0.32, grainSize: 1.5, halation: 0, vignette: 0.24,
            swatch: [Color(red: 0.07, green: 0.07, blue: 0.07), Color(red: 0.47, green: 0.47, blue: 0.47), Color(red: 0.91, green: 0.91, blue: 0.89)]
        ),
        FilmStock(
            id: "instantsun", name: "Instant Sun", year: "1974", iso: 640, kind: .instant,
            blurb: "Cream border, cyan shadows, develops in your hand.",
            warmth: Tint(r: 1.0, g: 1.02, b: 1.06),
            gamma: Tint(r: 1.18, g: 1.12, b: 1.02), sCurve: 0.39, toe: 0.1,
            saturation: 0.72,
            shadowTint: Tint(r: 0.86, g: 1.0, b: 1.08), highlightTint: Tint(r: 1.08, g: 1.02, b: 0.90),
            bwMix: nil,
            bloom: 0.18, grainAmount: 0.09, grainSize: 1.8, halation: 0, vignette: 0.12,
            swatch: [Color(red: 0.62, green: 0.77, blue: 0.74), Color(red: 0.91, green: 0.87, blue: 0.76), Color(red: 0.96, green: 0.93, blue: 0.85)]
        ),
        FilmStock(
            id: "chrome64", name: "Chrome 64", year: "1978", iso: 64, kind: .slide,
            blurb: "The stock that went to the moon. Cool, exact, quietly professional.",
            warmth: Tint(r: 0.95, g: 1.0, b: 1.07),
            gamma: Tint(r: 1.14, g: 1.11, b: 1.06), sCurve: 0.56, toe: -0.07,
            saturation: 1.14,
            shadowTint: Tint(r: 0.92, g: 0.97, b: 1.08), highlightTint: Tint(r: 1.02, g: 1.0, b: 0.98),
            bwMix: nil,
            bloom: 0.07, grainAmount: 0.11, grainSize: 1.0, halation: 0.06, vignette: 0.14,
            swatch: [Color(red: 0.13, green: 0.19, blue: 0.24), Color(red: 0.36, green: 0.49, blue: 0.58), Color(red: 0.85, green: 0.87, blue: 0.88)]
        ),
        FilmStock(
            id: "sungold200", name: "Sungold 200", year: "1986", iso: 200, kind: .colorNegative,
            blurb: "Backyard birthdays and honeyed 4pm light. The people's film.",
            warmth: Tint(r: 1.10, g: 1.03, b: 0.86),
            gamma: Tint(r: 0.96, g: 1.0, b: 1.08), sCurve: 0.46, toe: 0.06,
            saturation: 1.12,
            shadowTint: Tint(r: 1.0, g: 0.98, b: 0.93), highlightTint: Tint(r: 1.09, g: 1.02, b: 0.86),
            bwMix: nil,
            bloom: 0.13, grainAmount: 0.19, grainSize: 1.2, halation: 0.1, vignette: 0.15,
            swatch: [Color(red: 0.35, green: 0.29, blue: 0.14), Color(red: 0.78, green: 0.60, blue: 0.24), Color(red: 0.94, green: 0.85, blue: 0.56)]
        ),
        FilmStock(
            id: "drugstore400", name: "Drugstore 400", year: "1994", iso: 400, kind: .colorNegative,
            blurb: "One-hour-lab greens and heroic latitude. Forgives everything.",
            warmth: Tint(r: 1.0, g: 1.05, b: 0.95),
            gamma: Tint(r: 1.0, g: 0.98, b: 1.05), sCurve: 0.4, toe: 0.09,
            saturation: 1.02,
            shadowTint: Tint(r: 0.94, g: 1.05, b: 0.98), highlightTint: Tint(r: 1.04, g: 1.02, b: 0.93),
            bwMix: nil,
            bloom: 0.11, grainAmount: 0.22, grainSize: 1.3, halation: 0.08, vignette: 0.14,
            swatch: [Color(red: 0.18, green: 0.27, blue: 0.20), Color(red: 0.49, green: 0.60, blue: 0.42), Color(red: 0.89, green: 0.85, blue: 0.72)]
        ),
        FilmStock(
            id: "flash99", name: "Flash '99", year: "1999", iso: 800, kind: .colorNegative,
            blurb: "Hard flash, deep vignette, party chrome. Y2K in a cardboard shell.",
            warmth: Tint(r: 0.97, g: 1.0, b: 1.08),
            gamma: Tint(r: 1.12, g: 1.09, b: 1.02), sCurve: 0.64, toe: -0.05,
            saturation: 1.2,
            shadowTint: Tint(r: 0.90, g: 0.99, b: 1.09), highlightTint: Tint(r: 1.04, g: 1.03, b: 1.0),
            bwMix: nil,
            bloom: 0.16, grainAmount: 0.3, grainSize: 1.4, halation: 0.1, vignette: 0.41,
            swatch: [Color(red: 0.10, green: 0.18, blue: 0.22), Color(red: 0.29, green: 0.54, blue: 0.60), Color(red: 0.94, green: 0.96, blue: 0.94)]
        ),
        FilmStock(
            id: "portrait400", name: "Portrait 400", year: "2003", iso: 400, kind: .colorNegative,
            blurb: "Skin like velvet. The wedding photographer's security blanket.",
            warmth: Tint(r: 1.05, g: 1.01, b: 0.95),
            gamma: Tint(r: 0.94, g: 0.97, b: 1.0), sCurve: 0.38, toe: 0.1,
            saturation: 0.94,
            shadowTint: Tint(r: 1.0, g: 0.99, b: 0.97), highlightTint: Tint(r: 1.05, g: 1.0, b: 0.93),
            bwMix: nil,
            bloom: 0.11, grainAmount: 0.14, grainSize: 1.0, halation: 0.08, vignette: 0.09,
            swatch: [Color(red: 0.42, green: 0.33, blue: 0.28), Color(red: 0.79, green: 0.60, blue: 0.50), Color(red: 0.95, green: 0.87, blue: 0.82)]
        ),
        FilmStock(
            id: "velvet50", name: "Velvet 50", year: "1990", iso: 50, kind: .slide,
            blurb: "The landscape drug. Saturation at the edge of legal.",
            warmth: Tint(r: 1.03, g: 1.0, b: 1.0),
            gamma: Tint(r: 1.15, g: 1.13, b: 1.13), sCurve: 0.69, toe: -0.11,
            saturation: 1.5,
            shadowTint: Tint(r: 0.93, g: 0.96, b: 1.06), highlightTint: Tint(r: 1.02, g: 1.0, b: 0.98),
            bwMix: nil,
            bloom: 0.07, grainAmount: 0.09, grainSize: 0.9, halation: 0.06, vignette: 0.14,
            swatch: [Color(red: 0.08, green: 0.26, blue: 0.12), Color(red: 0.24, green: 0.60, blue: 0.29), Color(red: 0.84, green: 0.29, blue: 0.54)]
        ),
        FilmStock(
            id: "tungsten500t", name: "Tungsten 500T", year: "Cine", iso: 500, kind: .cine,
            blurb: "Neon nights with red halation halos. The cinema stock that ate the internet.",
            warmth: Tint(r: 0.93, g: 1.0, b: 1.12),
            gamma: Tint(r: 1.0, g: 1.0, b: 0.95), sCurve: 0.42, toe: 0.08,
            saturation: 0.92,
            shadowTint: Tint(r: 0.88, g: 1.0, b: 1.10), highlightTint: Tint(r: 1.09, g: 1.0, b: 0.90),
            bwMix: nil,
            bloom: 0.14, grainAmount: 0.21, grainSize: 1.1, halation: 0.65, vignette: 0.15,
            swatch: [Color(red: 0.05, green: 0.11, blue: 0.18), Color(red: 0.16, green: 0.29, blue: 0.37), Color(red: 0.88, green: 0.35, blue: 0.23)]
        ),
        FilmStock(
            id: "silver3200", name: "Silver 3200", year: "B&W", iso: 3200, kind: .blackAndWhite,
            blurb: "Available-light grain blizzard. Jazz clubs, kitchens, 2am.",
            warmth: Tint(r: 1.0, g: 1.0, b: 1.0),
            gamma: Tint(r: 1.0, g: 1.0, b: 1.0), sCurve: 0.59, toe: 0.08,
            saturation: 0,
            shadowTint: Tint(r: 1.0, g: 1.0, b: 1.0), highlightTint: Tint(r: 1.0, g: 1.0, b: 1.0),
            bwMix: Tint(r: 0.34, g: 0.5, b: 0.16),
            bloom: 0.12, grainAmount: 0.53, grainSize: 2.0, halation: 0, vignette: 0.2,
            swatch: [Color(red: 0.05, green: 0.05, blue: 0.05), Color(red: 0.24, green: 0.24, blue: 0.24), Color(red: 0.60, green: 0.60, blue: 0.58)]
        ),
        FilmStock(
            id: "motion8", name: "Motion 8 '65", year: "Super 8", iso: 100, kind: .cine,
            blurb: "Home-movie amber, gate weave, someone waving at the camera in 1971.",
            warmth: Tint(r: 1.12, g: 1.03, b: 0.84),
            gamma: Tint(r: 1.06, g: 1.06, b: 1.12), sCurve: 0.49, toe: 0.05,
            saturation: 1.1,
            shadowTint: Tint(r: 1.02, g: 0.98, b: 0.90), highlightTint: Tint(r: 1.10, g: 1.0, b: 0.84),
            bwMix: nil,
            bloom: 0.18, grainAmount: 0.34, grainSize: 1.6, halation: 0.14, vignette: 0.29,
            swatch: [Color(red: 0.29, green: 0.20, blue: 0.09), Color(red: 0.66, green: 0.48, blue: 0.24), Color(red: 0.91, green: 0.79, blue: 0.54)]
        ),
    ]

    static func stock(for id: String) -> FilmStock {
        catalog.first { $0.id == id } ?? catalog[0]
    }
}
