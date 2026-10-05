import XCTest
import CoreImage
import ImageIO
@testable import Revela

/// The emulsion (colour cube) and the full still develop.
final class FilmPipelineTests: XCTestCase {

    private let n = CubeBuilder.dimension

    private func floats(_ data: Data) -> [Float] {
        data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
    }

    /// RGBA at cube coordinate (r, g, b) — red varies fastest, as CIColorCube expects.
    private func entry(_ cube: [Float], r: Int, g: Int, b: Int) -> (Float, Float, Float, Float) {
        let i = ((b * n + g) * n + r) * 4
        return (cube[i], cube[i + 1], cube[i + 2], cube[i + 3])
    }

    func test_everyCubeIsWellFormed() {
        for stock in FilmStock.catalog {
            let data = CubeBuilder.cubeData(for: stock)
            XCTAssertEqual(data.count, n * n * n * 4 * MemoryLayout<Float>.size, stock.id)
            let cube = floats(data)
            XCTAssertTrue(cube.allSatisfy { $0 >= 0 && $0 <= 1 && $0.isFinite },
                          "\(stock.id): every value in [0, 1]")
            for i in stride(from: 3, to: cube.count, by: 4) where cube[i] != 1 {
                return XCTFail("\(stock.id): alpha must stay opaque")
            }
        }
    }

    func test_cubesAreDeterministicAndDistinctPerStock() {
        let a = CubeBuilder.cubeData(for: FilmStock.stock(for: "chrome25"))
        XCTAssertEqual(a, CubeBuilder.cubeData(for: FilmStock.stock(for: "chrome25")))
        XCTAssertNotEqual(a, CubeBuilder.cubeData(for: FilmStock.stock(for: "sungold200")),
                          "two stocks must not share a look")
    }

    /// Along the neutral axis brighter scenes never print darker — the
    /// characteristic curve is monotone for every stock.
    func test_theNeutralAxisNeverInverts() {
        for stock in FilmStock.catalog {
            let cube = floats(CubeBuilder.cubeData(for: stock))
            var lastLuma: Float = -1
            for k in 0..<n {
                let (r, g, b, _) = entry(cube, r: k, g: k, b: k)
                let luma = 0.299 * r + 0.587 * g + 0.114 * b
                XCTAssertGreaterThanOrEqual(luma, lastLuma - 1e-5, "\(stock.id) inverts at grey \(k)")
                lastLuma = luma
            }
            let (r0, g0, b0, _) = entry(cube, r: 0, g: 0, b: 0)
            let (r1, g1, b1, _) = entry(cube, r: n - 1, g: n - 1, b: n - 1)
            XCTAssertGreaterThan((r1 + g1 + b1) - (r0 + g0 + b0), 1.5,
                                 "\(stock.id): black and white stay far apart")
        }
    }

    func test_monochromeCubesHaveNoColour() {
        for stock in FilmStock.catalog where stock.bwMix != nil {
            let cube = floats(CubeBuilder.cubeData(for: stock))
            for i in stride(from: 0, to: cube.count, by: 4) {
                if cube[i] != cube[i + 1] || cube[i + 1] != cube[i + 2] {
                    return XCTFail("\(stock.id): colour leaked into a B&W cube at \(i / 4)")
                }
            }
        }
    }

    func test_colourCubesKeepColour() {
        let cube = floats(CubeBuilder.cubeData(for: FilmStock.stock(for: "velvet50")))
        let (r, g, b, _) = entry(cube, r: n - 1, g: 0, b: 0)
        XCTAssertGreaterThan(r, g + 0.3, "pure red stays red")
        XCTAssertGreaterThan(r, b + 0.3)
    }

    // MARK: - FilmRenderer

    private func decodedPixels(_ data: Data) throws -> (bytes: [UInt8], width: Int, height: Int) {
        try XCTUnwrap(Fixtures.rgba(of: data))
    }

    func test_developReturnsAFullResolutionHEIC() throws {
        let latent = Fixtures.heicData(width: 120, height: 80)
        for stock in FilmStock.catalog {
            let out = try XCTUnwrap(FilmRenderer.shared.develop(latent: latent, isRaw: false, stock: stock),
                                    stock.id)
            XCTAssertEqual(Fixtures.pixelSize(of: out), CGSize(width: 120, height: 80), stock.id)
            let src = try XCTUnwrap(CGImageSourceCreateWithData(out as CFData, nil))
            XCTAssertEqual(CGImageSourceGetType(src) as String?, "public.heic", stock.id)
        }
    }

    func test_monochromeStocksDevelopToGrey() throws {
        let latent = Fixtures.jpegData(width: 96, height: 64)
        for stock in FilmStock.catalog where stock.bwMix != nil {
            let out = try XCTUnwrap(FilmRenderer.shared.develop(latent: latent, isRaw: false, stock: stock))
            let px = try decodedPixels(out)
            var worst = 0
            for i in stride(from: 0, to: px.bytes.count, by: 4) {
                let r = Int(px.bytes[i]), g = Int(px.bytes[i + 1]), b = Int(px.bytes[i + 2])
                worst = max(worst, abs(r - g), abs(g - b), abs(r - b))
            }
            // HEIF's chroma subsampling allows a whisper of tint; colour does not survive.
            XCTAssertLessThanOrEqual(worst, 6, "\(stock.id) printed in colour")
        }
    }

    func test_colourStocksDevelopInColour() throws {
        let latent = Fixtures.jpegData(width: 96, height: 64)
        let out = try XCTUnwrap(FilmRenderer.shared.develop(
            latent: latent, isRaw: false, stock: FilmStock.stock(for: "velvet50")))
        let px = try decodedPixels(out)
        var spread = 0
        for i in stride(from: 0, to: px.bytes.count, by: 4) {
            spread = max(spread, abs(Int(px.bytes[i]) - Int(px.bytes[i + 2])))
        }
        XCTAssertGreaterThan(spread, 60)
    }

    func test_theStockChangesThePrint() throws {
        let latent = Fixtures.jpegData(width: 64, height: 64)
        let a = try decodedPixels(XCTUnwrap(FilmRenderer.shared.develop(
            latent: latent, isRaw: false, stock: FilmStock.stock(for: "chrome25"))))
        let b = try decodedPixels(XCTUnwrap(FilmRenderer.shared.develop(
            latent: latent, isRaw: false, stock: FilmStock.stock(for: "instantsun"))))
        let diff = zip(a.bytes, b.bytes).reduce(0) { $0 + abs(Int($1.0) - Int($1.1)) }
        XCTAssertGreaterThan(diff / a.bytes.count, 4, "two stocks gave near-identical prints")
    }

    func test_garbageDoesNotDevelop() {
        XCTAssertNil(FilmRenderer.shared.develop(latent: Data("nope".utf8), isRaw: false,
                                                 stock: FilmStock.catalog[0]))
        XCTAssertNil(FilmRenderer.shared.develop(latent: Data(), isRaw: true,
                                                 stock: FilmStock.catalog[0]),
                     "an unreadable RAW falls back and still refuses")
    }

    func test_applyKeepsTheFrameExtent() {
        let input = Fixtures.gradientImage(width: 200, height: 100)
        for stock in FilmStock.catalog {
            let out = FilmRenderer.shared.apply(stock: stock, to: input,
                                                grainOffset: CGPoint(x: 17, y: 9))
            XCTAssertEqual(out.extent, input.extent, "\(stock.id): halation/bloom must not grow the frame")
        }
    }

    func test_thumbnailsFitTheBox() throws {
        let developed = Fixtures.heicData(width: 300, height: 200)
        let thumb = try XCTUnwrap(FilmRenderer.shared.thumbnail(from: developed, maxDimension: 60))
        XCTAssertEqual(thumb.size.width * thumb.scale, 60, accuracy: 1)
        XCTAssertEqual(thumb.size.height * thumb.scale, 40, accuracy: 1)
        XCTAssertNil(FilmRenderer.shared.thumbnail(from: Data("x".utf8)))
    }
}
