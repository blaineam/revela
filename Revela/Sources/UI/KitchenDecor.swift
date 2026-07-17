import SwiftUI
import CoreMotion

// MARK: - Parallax

/// Tilting the phone shifts the room's layers — the single strongest cue
/// that this is a space, not a picture.
@MainActor
final class ParallaxMotion: ObservableObject {
    static let shared = ParallaxMotion()

    @Published private(set) var x: CGFloat = 0   // -1…1
    @Published private(set) var y: CGFloat = 0

    private let manager = CMMotionManager()

    private init() {
        guard manager.isDeviceMotionAvailable else { return }
        manager.deviceMotionUpdateInterval = 1.0 / 30.0
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self, let motion else { return }
            let roll = max(-0.6, min(0.6, motion.attitude.roll))
            // Phones are held ~35–50° pitched back; treat that as neutral.
            let pitch = max(-0.6, min(0.6, motion.attitude.pitch - 0.72))
            // Low-pass so the room breathes instead of jittering.
            x = x * 0.88 + CGFloat(roll / 0.6) * 0.12
            y = y * 0.88 + CGFloat(pitch / 0.6) * 0.12
        }
    }
}

private struct Parallax: ViewModifier {
    @ObservedObject private var motion = ParallaxMotion.shared
    let depth: CGFloat

    func body(content: Content) -> some View {
        content.offset(x: motion.x * depth, y: motion.y * depth * 0.55)
    }
}

extension View {
    /// `depth` is the maximum drift in points; nearer things drift more.
    func parallax(_ depth: CGFloat) -> some View { modifier(Parallax(depth: depth)) }

    /// A soft pool of shadow that plants an object on its surface.
    func contactShadow(width: CGFloat, opacity: Double = 0.45) -> some View {
        background(alignment: .bottom) {
            Ellipse()
                .fill(.black.opacity(opacity))
                .frame(width: width, height: width * 0.16)
                .blur(radius: 5)
                .offset(y: width * 0.05)
        }
    }
}

// MARK: - Surface texture

/// Deterministic speckle that kills the flat-vector look on any surface.
struct Speckle: View {
    var density: Int = 700
    var lightAlpha: Double = 0.03
    var darkAlpha: Double = 0.05
    var seed: UInt64 = 0x5EED

    var body: some View {
        Canvas { context, size in
            var state = seed
            func rand() -> CGFloat {
                state = state &* 6364136223846793005 &+ 1442695040888963407
                return CGFloat((state >> 33) % 1000) / 1000
            }
            for _ in 0..<density {
                let x = rand() * size.width
                let y = rand() * size.height
                let r = 0.5 + rand() * 1.2
                let bright = rand() > 0.55
                context.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r)),
                             with: .color(bright ? .white.opacity(lightAlpha)
                                                 : .black.opacity(darkAlpha)))
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Knick-knacks

/// The little radio that's playing the kitchen music.
struct RadioKnickknack: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 7)
                .fill(LinearGradient(colors: [Color(red: 0.76, green: 0.55, blue: 0.34),
                                              Color(red: 0.55, green: 0.37, blue: 0.22)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 56, height: 36)
                .overlay(RoundedRectangle(cornerRadius: 7)
                    .strokeBorder(.white.opacity(0.18), lineWidth: 1))
            HStack(spacing: 5) {
                // Speaker grille
                VStack(spacing: 2.5) {
                    ForEach(0..<5, id: \.self) { _ in
                        Capsule().fill(.black.opacity(0.4)).frame(width: 22, height: 1.6)
                    }
                }
                VStack(spacing: 4) {
                    Circle().fill(Color(red: 0.93, green: 0.88, blue: 0.76))
                        .frame(width: 10, height: 10)
                        .overlay(Circle().stroke(.black.opacity(0.3), lineWidth: 0.6))
                    Circle().fill(Theme.amber).frame(width: 4, height: 4)
                        .shadow(color: Theme.amber, radius: 2)
                }
            }
            // Antenna
            Rectangle()
                .fill(Color(white: 0.7))
                .frame(width: 1.4, height: 22)
                .rotationEffect(.degrees(24), anchor: .bottom)
                .offset(x: 22, y: -26)
        }
        .contactShadow(width: 52)
    }
}

struct MugKnickknack: View {
    var tint = Color(red: 0.45, green: 0.55, blue: 0.60)

    var body: some View {
        ZStack {
            // Handle
            Circle()
                .strokeBorder(tint.opacity(0.9), lineWidth: 3.4)
                .frame(width: 15, height: 15)
                .offset(x: 12)
            UnevenRoundedRectangle(topLeadingRadius: 2, bottomLeadingRadius: 6,
                                   bottomTrailingRadius: 6, topTrailingRadius: 2)
                .fill(LinearGradient(colors: [tint, tint.opacity(0.75)],
                                     startPoint: .topLeading, endPoint: .bottom))
                .frame(width: 20, height: 24)
                .overlay(alignment: .top) {
                    Ellipse().fill(.black.opacity(0.3)).frame(width: 16, height: 4).offset(y: 1.5)
                }
        }
        .contactShadow(width: 24)
    }
}

struct CookieJarKnickknack: View {
    var body: some View {
        VStack(spacing: -2) {
            Circle().fill(Color(red: 0.85, green: 0.80, blue: 0.68)).frame(width: 8, height: 8)
            RoundedRectangle(cornerRadius: 5)
                .fill(LinearGradient(colors: [Color(red: 0.90, green: 0.85, blue: 0.72),
                                              Color(red: 0.74, green: 0.69, blue: 0.56)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: 32, height: 10)
            UnevenRoundedRectangle(topLeadingRadius: 4, bottomLeadingRadius: 9,
                                   bottomTrailingRadius: 9, topTrailingRadius: 4)
                .fill(LinearGradient(colors: [Color(red: 0.92, green: 0.87, blue: 0.75),
                                              Color(red: 0.70, green: 0.65, blue: 0.52)],
                                     startPoint: .topLeading, endPoint: .bottom))
                .frame(width: 36, height: 30)
                .overlay {
                    Text("COOKIES")
                        .font(.system(size: 4.5, weight: .bold))
                        .kerning(0.5)
                        .foregroundStyle(Color(red: 0.45, green: 0.35, blue: 0.24))
                }
        }
        .contactShadow(width: 34)
    }
}

struct BookStackKnickknack: View {
    var body: some View {
        HStack(alignment: .bottom, spacing: 1.5) {
            book(h: 34, c: Color(red: 0.52, green: 0.30, blue: 0.22))
            book(h: 40, c: Color(red: 0.30, green: 0.38, blue: 0.30))
            book(h: 30, c: Color(red: 0.66, green: 0.52, blue: 0.28), lean: 9)
        }
        .contactShadow(width: 34)
    }

    private func book(h: CGFloat, c: Color, lean: Double = 0) -> some View {
        UnevenRoundedRectangle(topLeadingRadius: 1.5, bottomLeadingRadius: 0.5,
                               bottomTrailingRadius: 0.5, topTrailingRadius: 1.5)
            .fill(LinearGradient(colors: [c, c.opacity(0.7)], startPoint: .leading, endPoint: .trailing))
            .frame(width: 9, height: h)
            .overlay(alignment: .top) {
                Rectangle().fill(.white.opacity(0.25)).frame(height: 1.6).padding(.horizontal, 1)
                    .offset(y: 3)
            }
            .rotationEffect(.degrees(lean), anchor: .bottom)
    }
}

/// Warm bulbs strung across the top of the shelf wall.
struct StringLights: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            ZStack {
                // The wire
                Path { p in
                    p.move(to: CGPoint(x: -4, y: 6))
                    p.addQuadCurve(to: CGPoint(x: w / 2, y: 26), control: CGPoint(x: w * 0.25, y: 24))
                    p.addQuadCurve(to: CGPoint(x: w + 4, y: 4), control: CGPoint(x: w * 0.75, y: 26))
                }
                .stroke(Color(white: 0.22), lineWidth: 1.4)

                ForEach(0..<6, id: \.self) { i in
                    let t = CGFloat(i + 1) / 7.0
                    let y = 6 + sin(t * .pi) * 18
                    Circle()
                        .fill(Color(red: 1.0, green: 0.82, blue: 0.5))
                        .frame(width: 6, height: 6)
                        .shadow(color: Color(red: 1.0, green: 0.75, blue: 0.4).opacity(0.9), radius: 5)
                        .position(x: t * w, y: y + 5)
                }
            }
        }
        .frame(height: 36)
        .allowsHitTesting(false)
    }
}

struct WallClock: View {
    var body: some View {
        ZStack {
            Circle()
                .fill(Color(red: 0.92, green: 0.89, blue: 0.8))
                .overlay(Circle().strokeBorder(
                    LinearGradient(colors: [Color(white: 0.85), Color(white: 0.45)],
                                   startPoint: .top, endPoint: .bottom), lineWidth: 3))
            ForEach(0..<12, id: \.self) { i in
                Rectangle()
                    .fill(.black.opacity(0.55))
                    .frame(width: 1.2, height: i % 3 == 0 ? 5 : 3)
                    .offset(y: -18)
                    .rotationEffect(.degrees(Double(i) * 30))
            }
            // Ten past ten, like every clock ever sold
            Rectangle().fill(.black.opacity(0.75)).frame(width: 1.8, height: 12)
                .offset(y: -6).rotationEffect(.degrees(-55))
            Rectangle().fill(.black.opacity(0.75)).frame(width: 1.4, height: 16)
                .offset(y: -8).rotationEffect(.degrees(55))
            Circle().fill(Theme.stopBath).frame(width: 3, height: 3)
        }
        .frame(width: 52, height: 52)
        .shadow(color: .black.opacity(0.5), radius: 4, y: 3)
    }
}

/// A braided rug for the fridge to stand on.
struct BraidedRug: View {
    var body: some View {
        ZStack {
            ForEach(0..<4, id: \.self) { i in
                let colors: [Color] = [Color(red: 0.48, green: 0.30, blue: 0.20),
                                       Color(red: 0.62, green: 0.46, blue: 0.28),
                                       Color(red: 0.38, green: 0.33, blue: 0.24),
                                       Color(red: 0.55, green: 0.38, blue: 0.24)]
                Ellipse()
                    .strokeBorder(colors[i], lineWidth: 7)
                    .padding(CGFloat(i) * 13)
            }
        }
        .opacity(0.85)
        .allowsHitTesting(false)
    }
}

/// A tiny framed print hanging on the wall.
struct FramedMiniPrint: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 2)
                .fill(LinearGradient(colors: [Color(red: 0.45, green: 0.33, blue: 0.2),
                                              Color(red: 0.32, green: 0.23, blue: 0.14)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 46, height: 56)
            RoundedRectangle(cornerRadius: 1)
                .fill(Color(red: 0.9, green: 0.87, blue: 0.78))
                .frame(width: 36, height: 46)
            // A little mountain scene
            Path { p in
                p.move(to: CGPoint(x: 0, y: 26))
                p.addLine(to: CGPoint(x: 9, y: 12))
                p.addLine(to: CGPoint(x: 16, y: 22))
                p.addLine(to: CGPoint(x: 23, y: 8))
                p.addLine(to: CGPoint(x: 30, y: 26))
                p.closeSubpath()
            }
            .fill(Color(red: 0.35, green: 0.42, blue: 0.38))
            .frame(width: 30, height: 32)
            .offset(y: 6)
            Circle().fill(Color(red: 0.9, green: 0.7, blue: 0.4)).frame(width: 6, height: 6)
                .offset(x: -8, y: -12)
        }
        .rotationEffect(.degrees(2))
        .shadow(color: .black.opacity(0.5), radius: 3, y: 2)
    }
}
