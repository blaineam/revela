import Foundation
import CoreImage

/// Bakes a stock's color response into a 64³ LUT for CIColorCube.
///
/// The cube models, in order: white-balance shift, per-channel characteristic
/// curve (toe + filmic S + gamma), luminance split-toning, and saturation.
/// Grain, halation, and optics are applied outside the cube because they are
/// spatial, not per-pixel-color.
enum CubeBuilder {
    static let dimension = 64

    private static var cache: [String: Data] = [:]
    private static let lock = NSLock()

    static func cubeData(for stock: FilmStock) -> Data {
        lock.lock()
        defer { lock.unlock() }
        if let cached = cache[stock.id] { return cached }

        let n = dimension
        var cube = [Float](repeating: 0, count: n * n * n * 4)
        var offset = 0
        for b in 0..<n {
            for g in 0..<n {
                for r in 0..<n {
                    var red = Double(r) / Double(n - 1)
                    var green = Double(g) / Double(n - 1)
                    var blue = Double(b) / Double(n - 1)

                    // 1. Warmth: the stock's balance vs. the scene's light.
                    red *= stock.warmth.r
                    green *= stock.warmth.g
                    blue *= stock.warmth.b

                    // 2. Characteristic curve per channel.
                    red = curve(red, gamma: stock.gamma.r, s: stock.sCurve, toe: stock.toe)
                    green = curve(green, gamma: stock.gamma.g, s: stock.sCurve, toe: stock.toe)
                    blue = curve(blue, gamma: stock.gamma.b, s: stock.sCurve, toe: stock.toe)

                    // 3. Split-toning by luminance.
                    let luma = 0.299 * red + 0.587 * green + 0.114 * blue
                    red *= lerp(stock.shadowTint.r, stock.highlightTint.r, luma)
                    green *= lerp(stock.shadowTint.g, stock.highlightTint.g, luma)
                    blue *= lerp(stock.shadowTint.b, stock.highlightTint.b, luma)

                    // 4. Saturation, or a panchromatic monochrome mix.
                    if let mix = stock.bwMix {
                        let mono = red * mix.r + green * mix.g + blue * mix.b
                        red = mono; green = mono; blue = mono
                    } else {
                        let mean = 0.299 * red + 0.587 * green + 0.114 * blue
                        red = lerp(mean, red, stock.saturation)
                        green = lerp(mean, green, stock.saturation)
                        blue = lerp(mean, blue, stock.saturation)
                    }

                    cube[offset] = Float(red.clamped01); offset += 1
                    cube[offset] = Float(green.clamped01); offset += 1
                    cube[offset] = Float(blue.clamped01); offset += 1
                    cube[offset] = 1; offset += 1
                }
            }
        }
        let data = cube.withUnsafeBufferPointer { Data(buffer: $0) }
        cache[stock.id] = data
        return data
    }

    /// Toe (shadow lift/crush) → smoothstep S-curve → gamma.
    private static func curve(_ x: Double, gamma: Double, s: Double, toe: Double) -> Double {
        var y = x.clamped01
        if toe > 0 {
            y = toe + (1 - toe) * y              // faded lift, negative-film style
        } else if toe < 0 {
            y = max(0, (y + toe) / (1 + toe))    // crushed shadows, slide style
        }
        let smooth = y * y * (3 - 2 * y)
        y = y + s * (smooth - y)
        return pow(y.clamped01, gamma)
    }

    private static func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double {
        a + (b - a) * t.clamped01
    }
}

private extension Double {
    var clamped01: Double { Swift.min(1, Swift.max(0, self)) }
}
