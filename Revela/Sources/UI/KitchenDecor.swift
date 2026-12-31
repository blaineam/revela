import SwiftUI
import CoreMotion


/// A collar drawn perpendicular to the neck line, computed from the actual
/// shoulder→head geometry of each pose — with the tag hanging off its low end.
struct PetCollar: View {
    let mid: CGPoint
    let neckAngle: Double
    let length: CGFloat
    let width: CGFloat
    let tagSize: CGFloat

    var body: some View {
        // Band axis is perpendicular to the neck; the tag hangs snug off
        // whichever end of the band is LOWER on screen — gravity's end.
        let phi = (neckAngle + 90) * .pi / 180
        let ax = CGFloat(cos(phi)), ay = CGFloat(sin(phi))
        let sign: CGFloat = ay >= 0 ? 1 : -1
        let endX = mid.x + ax * sign * length / 2
        let endY = mid.y + ay * sign * length / 2
        Capsule()
            .fill(Theme.stopBath)
            .frame(width: width, height: length)
            .rotationEffect(.degrees(neckAngle))
            .offset(x: mid.x, y: mid.y)
        Circle()
            .fill(Color(red: 0.95, green: 0.8, blue: 0.4))
            .frame(width: tagSize, height: tagSize)
            .offset(x: endX + ax * sign * (tagSize / 2 + 0.5),
                    y: endY + ay * sign * (tagSize / 2 + 0.5))
    }
}

/// A tail with an actual curve in it: an arc whose START sits exactly on the
/// rump, swinging around that root.
struct TailArc: View {
    let color: Color
    let lineWidth: CGFloat
    let diameter: CGFloat
    let from: CGFloat
    let to: CGFloat
    let baseRotation: Double
    let swing: Double
    let root: CGPoint

    var body: some View {
        let startAngle = (Double(from) * 360 + baseRotation) * .pi / 180
        let r = diameter / 2
        let startX = CGFloat(cos(startAngle)) * r
        let startY = CGFloat(sin(startAngle)) * r
        Circle()
            .trim(from: from, to: to)
            .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
            .frame(width: diameter, height: diameter)
            .rotationEffect(.degrees(baseRotation))
            .rotationEffect(.degrees(swing),
                            anchor: UnitPoint(x: 0.5 + startX / diameter,
                                              y: 0.5 + startY / diameter))
            .offset(x: root.x - startX, y: root.y - startY)
    }
}

// MARK: - Stillness

/// The room's animals freeze while a print is in hand (they are behind the
/// blur, and every frame of theirs would redraw it) and in the UI tests.
@MainActor
enum Room {
    static var holdsStill: Bool {
        #if DEBUG
        if UITestMode.isOn { return true }
        #endif
        return PickupRouter.shared.selection != nil
    }
}

// MARK: - Parallax


/// Tilting the phone shifts the room's layers — the single strongest cue
/// that this is a space, not a picture.
@MainActor
final class ParallaxMotion: ObservableObject {
    static let shared = ParallaxMotion()

    @Published private(set) var x: CGFloat = 0   // -1…1
    @Published private(set) var y: CGFloat = 0

    private let manager = CMMotionManager()
    private var running = false

    private init() {
        resume()
    }

    /// The accelerometer only spins while a parallax room is on screen and
    /// the app is frontmost — it's a real battery line-item otherwise.
    func resume() {
        #if DEBUG
        if UITestMode.isOn { return }   // the UI tests' room holds still
        #endif
        guard manager.isDeviceMotionAvailable, !running else { return }
        running = true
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

    func pause() {
        guard running else { return }
        running = false
        manager.stopDeviceMotionUpdates()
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

    /// A soft pool of shadow that plants an object on its surface. `raise`
    /// lifts the pool up to the object's actual contact line when its feet
    /// don't reach the bottom of its layout box.
    func contactShadow(width: CGFloat, opacity: Double = 0.45,
                       raise: CGFloat = 0) -> some View {
        background(alignment: .bottom) {
            Ellipse()
                .fill(.black.opacity(opacity))
                .frame(width: width, height: width * 0.16)
                .blur(radius: 5)
                .offset(y: width * 0.05 - raise)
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

// MARK: - The radio (it decides whether music plays)

@MainActor
final class RadioState: ObservableObject {
    static let shared = RadioState()
    @Published var isOn: Bool {
        didSet { UserDefaults.standard.set(isOn, forKey: "radio.isOn") }
    }
    private init() {
        isOn = UserDefaults.standard.object(forKey: "radio.isOn") as? Bool ?? true
    }

    func toggle() {
        isOn.toggle()
        if isOn {
            SoundEngine.shared.startLoop(.kitchenRadio, volume: 0.22)
        } else {
            SoundEngine.shared.stopLoop(.kitchenRadio)
        }
    }
}

/// The little radio playing the kitchen music. Tap it to turn the music off
/// and on — the dial lamp tells you which.
struct RadioKnickknack: View {
    @ObservedObject private var radio = RadioState.shared
    @State private var wobble = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 7)
                .fill(LinearGradient(colors: [Color(red: 0.76, green: 0.55, blue: 0.34),
                                              Color(red: 0.55, green: 0.37, blue: 0.22)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 66, height: 42)
                .overlay(RoundedRectangle(cornerRadius: 7)
                    .strokeBorder(.white.opacity(0.18), lineWidth: 1))
            HStack(spacing: 5) {
                VStack(spacing: 2.5) {
                    ForEach(0..<5, id: \.self) { _ in
                        Capsule().fill(.black.opacity(0.4)).frame(width: 27, height: 1.8)
                    }
                }
                VStack(spacing: 4) {
                    Circle().fill(Color(red: 0.93, green: 0.88, blue: 0.76))
                        .frame(width: 10, height: 10)
                        .overlay(Circle().stroke(.black.opacity(0.3), lineWidth: 0.6))
                    Circle().fill(radio.isOn ? Theme.amber : Color(white: 0.3))
                        .frame(width: 4, height: 4)
                        .shadow(color: radio.isOn ? Theme.amber : .clear, radius: 2)
                }
            }
            Rectangle()
                .fill(Color(white: 0.7))
                .frame(width: 1.4, height: 22)
                .rotationEffect(.degrees(24), anchor: .bottom)
                .offset(x: 22, y: -26)
        }
        .rotationEffect(.degrees(wobble ? 2.5 : 0), anchor: .bottom)
        .contactShadow(width: 62)
        .onTapGesture {
            SoundEngine.shared.play(.windTick, volume: 0.7)   // the power click
            Haptics.detent()
            radio.toggle()
            withAnimation(.spring(duration: 0.28, bounce: 0.6)) { wobble = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                withAnimation(.spring(duration: 0.3, bounce: 0.5)) { wobble = false }
            }
        }
        .accessibilityLabel("Radio — tap to toggle the music")
    }
}

// MARK: - Tappable knick-knacks

struct MugKnickknack: View {
    var tint = Color(red: 0.45, green: 0.55, blue: 0.60)
    @State private var jiggle = false

    var body: some View {
        ZStack {
            // Handle: half a ring, open side against the mug
            Circle()
                .trim(from: 0.0, to: 0.5)
                .stroke(tint.opacity(0.9), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .frame(width: 17, height: 17)
                .rotationEffect(.degrees(-90))
                .offset(x: 14)
            UnevenRoundedRectangle(topLeadingRadius: 2, bottomLeadingRadius: 6,
                                   bottomTrailingRadius: 6, topTrailingRadius: 2)
                .fill(LinearGradient(colors: [tint, tint.opacity(0.75)],
                                     startPoint: .topLeading, endPoint: .bottom))
                .frame(width: 26, height: 31)
            // A cylindrical top: elliptical rim with the inside showing
            Ellipse()
                .fill(tint)
                .frame(width: 26, height: 8)
                .offset(y: -15.5)
            Ellipse()
                .fill(.black.opacity(0.35))
                .frame(width: 21, height: 5.5)
                .offset(y: -15.5)
        }
        .rotationEffect(.degrees(jiggle ? 7 : 0), anchor: .bottom)
        .contactShadow(width: 31)
        .onTapGesture {
            SoundEngine.shared.play(.clink)
            Haptics.detent()
            withAnimation(.spring(duration: 0.2, bounce: 0.7)) { jiggle = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                withAnimation(.spring(duration: 0.35, bounce: 0.65)) { jiggle = false }
            }
        }
        .accessibilityLabel("Mug")
    }
}

struct CookieJarKnickknack: View {
    @State private var lidHop = false

    var body: some View {
        VStack(spacing: -2) {
            VStack(spacing: -2) {
                Circle().fill(Color(red: 0.85, green: 0.80, blue: 0.68)).frame(width: 8, height: 8)
                RoundedRectangle(cornerRadius: 5)
                    .fill(LinearGradient(colors: [Color(red: 0.90, green: 0.85, blue: 0.72),
                                                  Color(red: 0.74, green: 0.69, blue: 0.56)],
                                         startPoint: .top, endPoint: .bottom))
                    .frame(width: 40, height: 12)
            }
            .offset(y: lidHop ? -7 : 0)
            .rotationEffect(.degrees(lidHop ? -6 : 0))

            UnevenRoundedRectangle(topLeadingRadius: 4, bottomLeadingRadius: 9,
                                   bottomTrailingRadius: 9, topTrailingRadius: 4)
                .fill(LinearGradient(colors: [Color(red: 0.92, green: 0.87, blue: 0.75),
                                              Color(red: 0.70, green: 0.65, blue: 0.52)],
                                     startPoint: .topLeading, endPoint: .bottom))
                .frame(width: 45, height: 37)
                .overlay {
                    Text("COOKIES")
                        .font(.system(size: 5.5, weight: .bold))
                        .kerning(0.5)
                        .foregroundStyle(Color(red: 0.45, green: 0.35, blue: 0.24))
                }
        }
        .contactShadow(width: 42)
        .onTapGesture {
            SoundEngine.shared.play(.jarRattle)
            Haptics.detent()
            withAnimation(.spring(duration: 0.16, bounce: 0.7)) { lidHop = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
                withAnimation(.spring(duration: 0.4, bounce: 0.55)) { lidHop = false }
            }
        }
        .accessibilityLabel("Cookie jar")
    }
}

struct BookStackKnickknack: View {
    @State private var lean = false

    var body: some View {
        HStack(alignment: .bottom, spacing: 1.5) {
            book(h: 58, c: Color(red: 0.52, green: 0.30, blue: 0.22))
            book(h: 68, c: Color(red: 0.30, green: 0.38, blue: 0.30))
            book(h: 50, c: Color(red: 0.66, green: 0.52, blue: 0.28), lean: lean ? 16 : 9)
        }
        .contactShadow(width: 34)
        .onTapGesture {
            SoundEngine.shared.play(.bookThump)
            Haptics.detent()
            withAnimation(.spring(duration: 0.18, bounce: 0.5)) { lean = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                withAnimation(.spring(duration: 0.4, bounce: 0.6)) { lean = false }
            }
        }
        .accessibilityLabel("Books")
    }

    private func book(h: CGFloat, c: Color, lean: Double = 0) -> some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 1.5, bottomLeadingRadius: 0.5,
                                           bottomTrailingRadius: 0.5, topTrailingRadius: 1.5)
        // SOLID spine: fill opaque, then shade the spine ON TOP (the old
        // c.opacity(0.7) gradient let the wall show straight through).
        return shape
            .fill(c)
            .frame(width: 14, height: h)
            .overlay {
                shape.fill(LinearGradient(colors: [.white.opacity(0.16), .clear,
                                                   .black.opacity(0.22)],
                                          startPoint: .leading, endPoint: .trailing))
            }
            .overlay(alignment: .top) {
                Rectangle().fill(.white.opacity(0.25)).frame(height: 1.6).padding(.horizontal, 1)
                    .offset(y: 3)
            }
            .rotationEffect(.degrees(lean), anchor: .bottom)
    }
}

/// Warm bulbs strung across the top of the shelf wall. Tap one and it
/// flickers like a loose filament for a moment.
struct StringLights: View {
    @State private var flickering: Set<Int> = []

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            ZStack {
                Path { p in
                    p.move(to: CGPoint(x: -4, y: 6))
                    p.addQuadCurve(to: CGPoint(x: w / 2, y: 26), control: CGPoint(x: w * 0.25, y: 24))
                    p.addQuadCurve(to: CGPoint(x: w + 4, y: 4), control: CGPoint(x: w * 0.75, y: 26))
                }
                .stroke(Color(white: 0.22), lineWidth: 1.4)

                ForEach(0..<6, id: \.self) { i in
                    let t = CGFloat(i + 1) / 7.0
                    let y = 6 + sin(t * .pi) * 18
                    Bulb(isFlickering: flickering.contains(i))
                        .position(x: t * w, y: y + 5)
                        .onTapGesture {
                            guard !flickering.contains(i) else { return }
                            SoundEngine.shared.play(.clink, volume: 0.35)
                            Haptics.detent()
                            flickering.insert(i)
                            DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
                                _ = flickering.remove(i)
                            }
                        }
                }
            }
        }
        .frame(height: 36)
    }

    private struct Bulb: View {
        let isFlickering: Bool

        var body: some View {
            TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: !isFlickering)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let on = !isFlickering
                    || (sin(t * 31) + sin(t * 47) + Double((Int(t * 1000) % 7)) / 7) > 0.6
                Circle()
                    .fill(Color(red: 1.0, green: 0.82, blue: 0.5)
                        .opacity(on ? 1 : 0.18))
                    .frame(width: 6, height: 6)
                    .shadow(color: Color(red: 1.0, green: 0.75, blue: 0.4)
                        .opacity(on ? 0.9 : 0), radius: 5)
                    .contentShape(Circle().inset(by: -10))
            }
        }
    }
}

struct WallClock: View {
    @State private var winding = false
    @State private var lapOffset: Double = 0   // whole laps land back on time

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { timeline in
            let comps = Calendar.current.dateComponents([.hour, .minute], from: timeline.date)
            let minute = Double(comps.minute ?? 0)
            let hour = Double((comps.hour ?? 0) % 12)
            let minuteAngle = minute * 6 + lapOffset * 4320          // 12 laps per wind
            let hourAngle = hour * 30 + minute * 0.5 + lapOffset * 360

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
                // Hour hand
                Rectangle().fill(.black.opacity(0.75)).frame(width: 1.8, height: 12)
                    .offset(y: -6).rotationEffect(.degrees(hourAngle))
                // Minute hand
                Rectangle().fill(.black.opacity(0.75)).frame(width: 1.4, height: 16)
                    .offset(y: -8).rotationEffect(.degrees(minuteAngle))
                Circle().fill(Theme.stopBath).frame(width: 3, height: 3)
            }
        }
        .frame(width: 52, height: 52)
        .shadow(color: .black.opacity(0.5), radius: 4, y: 3)
        .onTapGesture {
            guard !winding else { return }
            winding = true
            SoundEngine.shared.play(.gears)
            Haptics.detent()
            // One full hour-hand lap = twelve minute-hand laps; whole laps
            // mean the hands land right back on the real time.
            withAnimation(.easeInOut(duration: 1.35)) { lapOffset += 1 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
                lapOffset = 0   // fold the laps away without moving the hands
                winding = false
            }
        }
        .accessibilityLabel("Wall clock — tap to wind")
    }
}

/// A frame on the wall or shelf holding one of the user's own photos,
/// hung the way the photo was shot.
struct FramedUserPhoto: View {
    @Environment(\.displayScale) private var displayScale
    let roll: Roll
    let frame: Frame
    var maxSide: CGFloat = 62
    var onTap: (() -> Void)? = nil

    @EnvironmentObject private var store: RollStore
    @State private var image: UIImage?
    @State private var swingKick = false

    private var isPortrait: Bool { (image?.size.height ?? 2) > (image?.size.width ?? 3) }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 2)
                .fill(LinearGradient(colors: [Color(red: 0.45, green: 0.33, blue: 0.2),
                                              Color(red: 0.32, green: 0.23, blue: 0.14)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
            ZStack {
                Color(white: 0.15)
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                }
            }
            .padding(5)
            .clipped()
        }
        .frame(width: isPortrait ? maxSide * 0.78 : maxSide,
               height: isPortrait ? maxSide : maxSide * 0.78)
        .rotationEffect(.degrees(swingKick ? 4 : 1.5), anchor: .top)
        .shadow(color: .black.opacity(0.5), radius: 3, y: 2)
        .onTapGesture {
            SoundEngine.shared.play(.photoFlip, volume: 0.6)
            Haptics.detent()
            withAnimation(.spring(duration: 0.5, bounce: 0.65)) { swingKick = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                withAnimation(.spring(duration: 0.6, bounce: 0.55)) { swingKick = false }
            }
            onTap?()
        }
        .task(id: store.frameTick[frame.id] ?? 0) {
            let url = store.frameURL(roll, index: frame.index)
            let scale = displayScale
            image = await Task.detached {
                ImageLoading.downsampled(url: url, maxDimension: 160, displayScale: scale)
            }.value
        }
        .accessibilityLabel("Framed photo")
    }
}

/// A tiny framed print for walls with no user photos yet.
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

// MARK: - The dog

/// The house dog: wanders the kitchen floor, sits when he feels like it,
/// jingles his collar, yips when petted, and clears out of the door's swing
/// when the fridge opens.
/// Where the dog may walk while the fridge door is open. Pure geometry so it
/// can be unit-tested: while the door is open its swing footprint on the
/// floor is off limits; a dog already inside steps out (outward only), and
/// one outside stops short of the edge and waits.
enum DogLane {
    /// Half the dog's body: his centre must stay this far outside the swing.
    static let bodyMargin: CGFloat = 30

    /// Door-swing footprint: the fridge's x-range plus the hinge-side swing.
    static func blockedZone(fridgeMinX: CGFloat, fridgeMaxX: CGFloat) -> ClosedRange<CGFloat> {
        (fridgeMinX - 60 - bodyMargin)...(fridgeMaxX + bodyMargin)
    }

    /// May a dog at `x` take a step in `direction` (+1 right, -1 left)?
    static func dogCanAdvance(x: CGFloat, direction: CGFloat, doorOpen: Bool,
                              zone: ClosedRange<CGFloat>) -> Bool {
        guard doorOpen else { return true }
        if zone.contains(x) {
            // Inside: only stepping toward the nearer edge (out) is allowed.
            let outward: CGFloat = (x - zone.lowerBound) < (zone.upperBound - x) ? -1 : 1
            return direction == outward
        }
        return !zone.contains(x + direction)
    }

    /// How far (up to `want`) a dog may move this stride without entering
    /// the zone while the door is open. 0 = wait.
    static func allowedStep(x: CGFloat, direction: CGFloat, want: CGFloat, doorOpen: Bool,
                            zone: ClosedRange<CGFloat>) -> CGFloat {
        guard doorOpen else { return want }
        if zone.contains(x) {
            return dogCanAdvance(x: x, direction: direction, doorOpen: true, zone: zone) ? want : 0
        }
        let edgeDistance = direction > 0 ? zone.lowerBound - x : x - zone.upperBound
        // Already facing away from the zone: free; toward it: stop at the edge.
        let towardZone = (direction > 0 && x < zone.lowerBound) || (direction < 0 && x > zone.upperBound)
        return towardZone ? max(0, min(want, edgeDistance - 1)) : want
    }

    /// A target the dog can actually walk to without entering the zone.
    static func reachableTarget(from x: CGFloat, target: CGFloat, doorOpen: Bool,
                                zone: ClosedRange<CGFloat>) -> CGFloat {
        guard doorOpen, target != x else { return target }
        let dir: CGFloat = target > x ? 1 : -1
        if zone.contains(x) {
            if dogCanAdvance(x: x, direction: dir, doorOpen: true, zone: zone) { return target }
            // Wrong way: step out through the nearer edge first.
            return (x - zone.lowerBound) < (zone.upperBound - x)
                ? zone.lowerBound - 1 : zone.upperBound + 1
        }
        if x < zone.lowerBound, target >= zone.lowerBound { return zone.lowerBound - 1 }
        if x > zone.upperBound, target <= zone.upperBound { return zone.upperBound + 1 }
        return target
    }
}

struct RoamingDog: View {
    let doorAngle: Double
    var breed: DogBreed = .golden
    /// Fridge scene only: centre Y for the dog (feet on the floor in front of
    /// the fridge) and the door-swing zone he waits out. Nil = legacy lane.
    var anchorY: CGFloat? = nil
    var avoidZone: ClosedRange<CGFloat>? = nil
    @State private var doorBlocked = false

    @State private var excited = false
    @State private var x: CGFloat = 90
    @State private var facingRight = true
    @State private var walking = false
    @State private var sitting = false
    @State private var hop = false
    @State private var fleeing = false

    var body: some View {
        GeometryReader { geo in
            DogFigure(breed: breed, walking: walking, sitting: sitting, excited: excited)
                .scaleEffect(x: facingRight ? 1 : -1)
                // Hit area is shaped on the figure BEFORE .position — after
                // it, the positioned wrapper spans the whole floor and the
                // dog inhales every tap in the room.
                .contentShape(Rectangle().inset(by: 6))
                .onTapGesture { pet() }
                .offset(y: hop ? -14 : 0)
                .position(x: x, y: anchorY ?? (geo.size.height - 66))
                .task {
                    // Launch/route states can open the door before the dog
                    // exists, so read it now rather than waiting for a change.
                    doorBlocked = avoidZone != nil && doorAngle < -12
                    if let zone = avoidZone, zone.contains(x) {
                        // Spawn outside the swing (nothing is on screen yet).
                        x = zone.lowerBound > 60 ? zone.lowerBound - 30 : zone.upperBound + 30
                    }
                    await roam(width: geo.size.width)
                }
                .onChange(of: doorAngle) { _, angle in
                    doorBlocked = avoidZone != nil && angle < -12
                    if avoidZone == nil { fleeIfNeeded(angle: angle, width: geo.size.width) }
                }
        }
        .allowsHitTesting(true)
    }

    private func pet() {
        SoundEngine.shared.play(.dogPant, volume: 0.45)
        Haptics.advance()
        excited = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { excited = false }

        // A petted dog is a HAPPY dog, and happy dogs don't bolt. He answers
        // where he stands — pant, big wag, one bounce on the spot — and that
        // is the whole of it. He never relocates on a touch: being moved
        // across the room by a hand reads as a startled animal fleeing, which
        // is the opposite of the affection being offered.
        guard !sitting else { return }

        withAnimation(.spring(duration: 0.22, bounce: 0.6)) { hop = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
            withAnimation(.spring(duration: 0.3, bounce: 0.4)) { hop = false }
        }
    }

    private func roam(width: CGFloat) async {
        try? await Task.sleep(for: .seconds(1.2))
        while !Task.isCancelled {
            guard !Room.holdsStill else {
                try? await Task.sleep(for: .seconds(0.5))
                continue
            }
            guard !fleeing else {
                try? await Task.sleep(for: .seconds(0.5))
                continue
            }
            let idle = Double.random(in: 1.6...4.5)
            try? await Task.sleep(for: .seconds(idle))
            guard !fleeing else { continue }

            // Never change posture mid-hop or mid-stride — that way lies
            // the sliding sitting dog.
            guard !excited, !walking, !hop else { continue }
            if sitting {
                withAnimation(.spring(duration: 0.3)) { sitting = false }
                continue
            }
            if Double.random(in: 0...1) < 0.28 {
                withAnimation(.spring(duration: 0.35)) { sitting = true }
                continue
            }

            var target = CGFloat.random(in: 60...(width - 60))
            if let zone = avoidZone {
                target = DogLane.reachableTarget(from: x, target: target,
                                                 doorOpen: doorBlocked, zone: zone)
            } else if doorAngle < -12 {
                // Door's moving — stay out of its swing.
                target = max(target, width * 0.62)
            }
            await walk(to: target, speed: 42)
        }
    }

    @State private var moveSeq = 0

    private func walk(to target: CGFloat, speed: Double) async {
        moveSeq += 1
        let seq = moveSeq
        facingRight = target > x
        withAnimation(.spring(duration: 0.25)) { sitting = false }
        walking = true
        guard let zone = avoidZone else {
            let duration = Double(abs(target - x)) / speed
            withAnimation(.linear(duration: duration)) { x = target }
            try? await Task.sleep(for: .seconds(duration))
            if moveSeq == seq { walking = false }
            return
        }
        // In short strides, so a door that opens mid-walk stops him at the
        // edge of its swing (or lets him finish stepping out) instead of
        // sliding him through it.
        let stride: CGFloat = 24
        var target = target
        while !Task.isCancelled, moveSeq == seq, abs(target - x) > 0.5 {
            if doorBlocked {
                // The door opened mid-walk: re-aim so he never crosses, or
                // steps out through the nearer edge if already inside.
                let safe = DogLane.reachableTarget(from: x, target: target, doorOpen: true, zone: zone)
                if safe != target { target = safe; facingRight = target > x }
                if abs(target - x) <= 0.5 { break }
            }
            let dir: CGFloat = target > x ? 1 : -1
            let step = DogLane.allowedStep(x: x, direction: dir, want: min(stride, abs(target - x)),
                                           doorOpen: doorBlocked, zone: zone)
            guard step > 0.5 else {
                // Wait at the edge until the door closes.
                walking = false
                try? await Task.sleep(for: .seconds(0.4))
                if moveSeq == seq, !doorBlocked { walking = true }
                continue
            }
            let dur = Double(step) / speed
            withAnimation(.linear(duration: dur)) { x += step * dir }
            try? await Task.sleep(for: .seconds(dur))
        }
        if moveSeq == seq { walking = false }
    }

    private func fleeIfNeeded(angle: Double, width: CGFloat) {
        // Not a fright — just a dog who knows the door routine and
        // ambles over to see what's in the fridge from a better angle.
        guard angle < -12, x < width * 0.58, !fleeing else { return }
        fleeing = true
        Task {
            withAnimation(.spring(duration: 0.3)) { sitting = false }
            try? await Task.sleep(for: .seconds(0.2))
            await walk(to: width * 0.76, speed: 72)
            fleeing = false
        }
    }
}


// MARK: - The pet household

enum DogBreed: String, CaseIterable, Codable, Identifiable {
    case golden, aussie, german, pug, dalmatian
    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .golden: return "Golden Retriever"
        case .aussie: return "Australian Shepherd"
        case .german: return "German Shepherd"
        case .pug: return "Pug"
        case .dalmatian: return "Dalmatian"
        }
    }
}

enum CatCoat: String, CaseIterable, Codable, Identifiable {
    case gray, orange, black, siamese, calico
    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .gray: return "Gray Tabby"
        case .orange: return "Orange Tabby"
        case .black: return "Black Cat"
        case .siamese: return "Siamese"
        case .calico: return "Calico"
        }
    }
}

/// Who lives here. Adoptions are forever — new arrivals join the family,
/// nobody ever leaves. One pet is "about" at a time, re-picked per visit,
/// so the pack takes turns in the room.
@MainActor
final class PetHousehold: ObservableObject {
    static let shared = PetHousehold()

    @Published var dogsEnabled: Bool {
        didSet { defaults.set(dogsEnabled, forKey: "pets.dogsEnabled") }
    }
    @Published var catsEnabled: Bool {
        didSet { defaults.set(catsEnabled, forKey: "pets.catsEnabled") }
    }
    @Published private(set) var ownedDogs: [DogBreed]
    @Published private(set) var ownedCats: [CatCoat]

    private let defaults: UserDefaults
    private let ledger: Ledger

    /// Production uses `.shared` (standard defaults, the real ledger); tests
    /// hand in an isolated suite and an in-memory ledger.
    init(defaults: UserDefaults = .standard, ledger: Ledger? = nil) {
        self.defaults = defaults
        self.ledger = ledger ?? .shared
        let d = defaults
        dogsEnabled = d.object(forKey: "pets.dogsEnabled") as? Bool ?? true
        catsEnabled = d.object(forKey: "pets.catsEnabled") as? Bool ?? true
        ownedDogs = (d.stringArray(forKey: "pets.ownedDogs") ?? []).compactMap(DogBreed.init)
        ownedCats = (d.stringArray(forKey: "pets.ownedCats") ?? []).compactMap(CatCoat.init)
    }

    /// First dog after the first developed roll, first cat after the third;
    /// a new (random, unowned) family member every three rolls after that.
    func syncWithProgress(developedRolls: Int) {
        let targetDogs = developedRolls >= 1
            ? min(DogBreed.allCases.count, 1 + (developedRolls - 1) / 3) : 0
        while ownedDogs.count < targetDogs,
              let newcomer = DogBreed.allCases.filter({ !ownedDogs.contains($0) }).randomElement() {
            ownedDogs.append(newcomer)
        }
        let targetCats = developedRolls >= 3
            ? min(CatCoat.allCases.count, 1 + (developedRolls - 3) / 3) : 0
        while ownedCats.count < targetCats,
              let newcomer = CatCoat.allCases.filter({ !ownedCats.contains($0) }).randomElement() {
            ownedCats.append(newcomer)
        }
        let d = defaults
        d.set(ownedDogs.map(\.rawValue), forKey: "pets.ownedDogs")
        d.set(ownedCats.map(\.rawValue), forKey: "pets.ownedCats")
        ledger.record(.petsRegistered(total: ownedDogs.count + ownedCats.count))
    }

    func pickDog() -> DogBreed? { dogsEnabled ? ownedDogs.randomElement() : nil }
    func pickCat() -> CatCoat? { catsEnabled ? ownedCats.randomElement() : nil }
}

/// The studio cat: unlocked once you've developed a few rolls. Lives on the
/// shelf floor, because of course she does. Sits more than she walks.
struct RoamingCat: View {
    var coat: CatCoat = .gray
    @State private var x: CGFloat = 260
    @State private var facingRight = false
    @State private var walking = false
    @State private var sitting = true
    @State private var hop = false

    var body: some View {
        GeometryReader { geo in
            CatFigure(coat: coat, walking: walking, sitting: sitting)
                .scaleEffect(x: facingRight ? 1 : -1)
                .contentShape(Rectangle().inset(by: 6))
                .onTapGesture { pet() }
                .offset(y: hop ? -10 : 0)
                .position(x: x, y: geo.size.height - 62)
                .task { await roam(width: geo.size.width) }
        }
        .allowsHitTesting(true)
    }

    private func pet() {
        SoundEngine.shared.play(.catMeow)
        Haptics.advance()
        withAnimation(.spring(duration: 0.24, bounce: 0.55)) { hop = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
            withAnimation(.spring(duration: 0.3, bounce: 0.4)) { hop = false }
        }
    }

    private func roam(width: CGFloat) async {
        try? await Task.sleep(for: .seconds(2))
        while !Task.isCancelled {
            guard !Room.holdsStill else {
                try? await Task.sleep(for: .seconds(0.5))
                continue
            }
            let idle = Double.random(in: 3...8)          // cats have nowhere to be
            try? await Task.sleep(for: .seconds(idle))
            if sitting {
                if Double.random(in: 0...1) < 0.5 { continue }   // …still sitting
                withAnimation(.spring(duration: 0.35)) { sitting = false }
                continue
            }
            if Double.random(in: 0...1) < 0.45 {
                withAnimation(.spring(duration: 0.4)) { sitting = true }
                continue
            }
            let target = CGFloat.random(in: 50...(width - 50))
            facingRight = target > x
            walking = true
            let duration = Double(abs(target - x)) / 34   // unhurried
            withAnimation(.linear(duration: duration)) { x = target }
            try? await Task.sleep(for: .seconds(duration))
            walking = false
        }
    }
}

private struct CoatSpec {
    let fur: Color
    let furDark: Color
    let eye: Color
    let mask: Bool       // siamese points
    let stripes: Bool    // tabby
    let patches: Bool    // calico
    var farFur: Color {
        furDark.mix(with: .black, by: 0.22)
    }

    static func of(_ coat: CatCoat) -> CoatSpec {
        switch coat {
        case .gray:
            return CoatSpec(fur: Color(red: 0.45, green: 0.42, blue: 0.44),
                            furDark: Color(red: 0.32, green: 0.30, blue: 0.33),
                            eye: Color(red: 0.55, green: 0.75, blue: 0.4),
                            mask: false, stripes: true, patches: false)
        case .orange:
            return CoatSpec(fur: Color(red: 0.82, green: 0.52, blue: 0.24),
                            furDark: Color(red: 0.64, green: 0.38, blue: 0.16),
                            eye: Color(red: 0.75, green: 0.65, blue: 0.3),
                            mask: false, stripes: true, patches: false)
        case .black:
            return CoatSpec(fur: Color(red: 0.16, green: 0.15, blue: 0.17),
                            furDark: Color(red: 0.08, green: 0.08, blue: 0.10),
                            eye: Color(red: 0.85, green: 0.75, blue: 0.3),
                            mask: false, stripes: false, patches: false)
        case .siamese:
            return CoatSpec(fur: Color(red: 0.88, green: 0.83, blue: 0.72),
                            furDark: Color(red: 0.38, green: 0.30, blue: 0.26),
                            eye: Color(red: 0.45, green: 0.65, blue: 0.85),
                            mask: true, stripes: false, patches: false)
        case .calico:
            return CoatSpec(fur: Color(red: 0.92, green: 0.90, blue: 0.86),
                            furDark: Color(red: 0.72, green: 0.68, blue: 0.64),
                            eye: Color(red: 0.55, green: 0.75, blue: 0.4),
                            mask: false, stripes: false, patches: true)
        }
    }
}

private struct CatFigure: View {
    @ObservedObject private var pickup = PickupRouter.shared
    let coat: CatCoat
    let walking: Bool
    let sitting: Bool

    private var spec: CoatSpec { .of(coat) }
    private var fur: Color { spec.fur }
    private var furDark: Color { spec.furDark }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: Room.holdsStill || !walking && !sitting)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let legSwing = walking ? sin(t * 10) * 11 : 0
            let bob = walking ? sin(t * 20) * 1.2 : 0
            let tailSway = sin(t * (walking ? 5 : 1.6)) * (sitting ? 8 : 12)

            ZStack {
                if sitting {
                    // Tail wrapped along the ground around the front
                    // Anchored at the visible tip, curling back under the
                    // body — the classic wrapped-around-the-paws sit.
                    TailArc(color: furDark, lineWidth: 4.2, diameter: 28,
                            from: 0.14, to: 0.32, baseRotation: 0,
                            swing: tailSway * 0.15, root: CGPoint(x: 13, y: 15))
                    farLeg(swing: 0, x: 10, y: 11)
                    ZStack {
                        Ellipse()                       // haunch, modest
                            .frame(width: 22, height: 25)
                            .offset(x: -1, y: 3)
                        Capsule()                       // torso upright, fused
                            .frame(width: 16, height: 34)
                            .rotationEffect(.degrees(-3))
                            .offset(x: 3, y: -9)
                    }
                    .foregroundStyle(fur)
                    nearLeg(swing: 0, x: 3, y: 10)
                    nearLeg(swing: 0, x: 8, y: 10)
                    head(bob: 0, x: 7, y: -30)
                    PetCollar(mid: CGPoint(x: 5.5, y: -21.5), neckAngle: -74,
                              length: 13, width: 3.8, tagSize: 3.8)
                } else {
                    // The question-mark tail, rooted at the rump
                    TailArc(color: furDark, lineWidth: 4.6, diameter: 26,
                            from: 0.28, to: 0.58, baseRotation: -6,
                            swing: tailSway, root: CGPoint(x: -21, y: -4))
                    farLeg(swing: legSwing, x: -11, y: 8)
                    farLeg(swing: -legSwing, x: 14, y: 8)
                    Capsule()
                        .fill(LinearGradient(colors: [fur, furDark],
                                             startPoint: .top, endPoint: .bottom))
                        .frame(width: 44, height: 20)
                        .overlay { markings }
                        .clipShape(Capsule())
                        .offset(y: bob)
                    nearLeg(swing: -legSwing, x: -15, y: 11)
                    nearLeg(swing: legSwing, x: 10, y: 11)
                    head(bob: bob, x: 22, y: -16)
                    PetCollar(mid: CGPoint(x: 15.5, y: -10.5 + bob * 0.4), neckAngle: -38,
                              length: 13.5, width: 3.8, tagSize: 3.8)
                }
            }
            .frame(width: 80, height: 58)
            .contactShadow(width: 46, opacity: 0.38, raise: 8)
            .scaleEffect(1.42)
            .frame(width: 114, height: 82)
        }
    }

    @ViewBuilder
    private var markings: some View {
        if spec.stripes {
            ForEach(0..<3, id: \.self) { i in
                Capsule().fill(furDark.opacity(0.8))
                    .frame(width: 3, height: 13)
                    .rotationEffect(.degrees(8))
                    .offset(x: CGFloat(i) * 9 - 10, y: -2)
            }
        }
        if spec.patches {
            Ellipse().fill(Color(red: 0.80, green: 0.48, blue: 0.20).opacity(0.9))
                .frame(width: 13, height: 10).offset(x: 8, y: -4)
            Ellipse().fill(Color(red: 0.15, green: 0.14, blue: 0.16).opacity(0.85))
                .frame(width: 11, height: 9).offset(x: -8, y: 4)
        }
    }

    /// Head, ears, face as one unit.
    private func head(bob: Double, x: CGFloat, y: CGFloat) -> some View {
        Group {
            // Far ear: opaque shadow tone, tucked behind the crown
            Triangle().fill(spec.farFur).frame(width: 7.4, height: 8.4)
                .rotationEffect(.degrees(-10))
                .offset(x: -5.5, y: -10)
            // Near ear: fur-colored with a pink inner
            ZStack {
                Triangle().fill(fur).frame(width: 8.4, height: 9.4)
                Triangle().fill(Color(red: 0.85, green: 0.62, blue: 0.60))
                    .frame(width: 4, height: 5)
                    .offset(y: 1.6)
            }
            .rotationEffect(.degrees(14))
            .offset(x: 4, y: -11)
            Circle().fill(fur).frame(width: 19, height: 19)
            if spec.mask {
                Ellipse().fill(furDark.opacity(0.85))
                    .frame(width: 12, height: 9)
                    .offset(x: 5, y: 1)
            }
            Circle().fill(spec.eye)
                .frame(width: 3, height: 3).offset(x: 2, y: -2)
            Circle().fill(spec.eye)
                .frame(width: 3, height: 3).offset(x: 7, y: -2)
            Triangle().fill(Color(red: 0.85, green: 0.6, blue: 0.6))
                .frame(width: 3.4, height: 2.6)
                .rotationEffect(.degrees(180))
                .offset(x: 4.5, y: 2)
        }
        .offset(x: x, y: y + bob * 0.7)
    }

    private func farLeg(swing: Double, x: CGFloat, y: CGFloat) -> some View {
        // The far side is in shadow but OPAQUE — translucency reads as
        // missing legs against a dark room.
        Capsule()
            .fill(spec.farFur)
            .frame(width: 4.6, height: 13)
            .rotationEffect(.degrees(swing), anchor: .top)
            .offset(x: x, y: y)
    }

    private func nearLeg(swing: Double, x: CGFloat, y: CGFloat) -> some View {
        Capsule()
            .fill(LinearGradient(colors: [fur, furDark],
                                 startPoint: .top, endPoint: .bottom))
            .frame(width: 5, height: 15)
            .rotationEffect(.degrees(swing), anchor: .top)
            .offset(x: x, y: y)
    }
}

private struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

/// Every breed shares a skeleton; fur, ears, tails, and markings differ.
private struct BreedSpec {
    let fur: Color
    let furDark: Color
    /// The far side of the body: furDark pushed further into shadow, OPAQUE.
    var farFur: Color {
        furDark.mix(with: .black, by: 0.22)
    }
    let snout: Color
    let pointyEars: Bool
    let curlTail: Bool
    let featheredTail: Bool
    let bodyScale: CGFloat
    let spots: Bool      // dalmatian
    let saddle: Bool     // german shepherd
    let mask: Bool       // pug
    let merle: Bool      // aussie patches

    static func of(_ breed: DogBreed) -> BreedSpec {
        switch breed {
        case .golden:
            return BreedSpec(fur: Color(red: 0.85, green: 0.68, blue: 0.38),
                             furDark: Color(red: 0.70, green: 0.52, blue: 0.26),
                             snout: Color(red: 0.90, green: 0.76, blue: 0.50),
                             pointyEars: false, curlTail: false, featheredTail: true,
                             bodyScale: 1.05, spots: false, saddle: false, mask: false, merle: false)
        case .aussie:
            return BreedSpec(fur: Color(red: 0.58, green: 0.55, blue: 0.56),
                             furDark: Color(red: 0.38, green: 0.34, blue: 0.36),
                             snout: Color(red: 0.82, green: 0.74, blue: 0.64),
                             pointyEars: true, curlTail: false, featheredTail: false,
                             bodyScale: 1.0, spots: false, saddle: false, mask: false, merle: true)
        case .german:
            return BreedSpec(fur: Color(red: 0.72, green: 0.54, blue: 0.30),
                             furDark: Color(red: 0.28, green: 0.24, blue: 0.20),
                             snout: Color(red: 0.24, green: 0.20, blue: 0.17),
                             pointyEars: true, curlTail: false, featheredTail: false,
                             bodyScale: 1.08, spots: false, saddle: true, mask: false, merle: false)
        case .pug:
            return BreedSpec(fur: Color(red: 0.82, green: 0.71, blue: 0.54),
                             furDark: Color(red: 0.66, green: 0.55, blue: 0.40),
                             snout: Color(red: 0.25, green: 0.21, blue: 0.19),
                             pointyEars: false, curlTail: true, featheredTail: false,
                             bodyScale: 0.82, spots: false, saddle: false, mask: true, merle: false)
        case .dalmatian:
            return BreedSpec(fur: Color(red: 0.93, green: 0.92, blue: 0.90),
                             furDark: Color(red: 0.78, green: 0.77, blue: 0.75),
                             snout: Color(red: 0.88, green: 0.86, blue: 0.84),
                             pointyEars: false, curlTail: false, featheredTail: false,
                             bodyScale: 1.0, spots: true, saddle: false, mask: false, merle: false)
        }
    }
}

private struct DogFigure: View {
    @ObservedObject private var pickup = PickupRouter.shared
    let breed: DogBreed
    let walking: Bool
    let sitting: Bool
    var excited: Bool = false

    private var spec: BreedSpec { .of(breed) }
    private var fur: Color { spec.fur }
    private var furDark: Color { spec.furDark }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0,
                                paused: Room.holdsStill || !walking && !sitting && !excited)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let legSwing = walking ? sin(t * 11) * 12 : 0
            let bob = walking ? sin(t * 22) * 1.6 : 0
            let wag = sin(t * (excited ? 18 : (walking ? 9 : 4))) * (excited ? 34 : 18)

            ZStack {
                if sitting {
                    // Haunch low and modest, chest longer and upright,
                    // everything one solid color so it fuses.
                    tailView(wag: wag, grounded: true)
                    farLeg(swing: 0, x: 14, y: 11)
                    ZStack {
                        Ellipse()                       // haunch
                            .frame(width: 26, height: 26)
                            .offset(x: -3, y: 4)
                        Capsule()                       // chest, nearly upright
                            .frame(width: 21, height: 40)
                            .rotationEffect(.degrees(-5))
                            .offset(x: 4, y: -10)
                    }
                    .foregroundStyle(fur)
                    nearLeg(swing: 0, x: 6, y: 12)
                    nearLeg(swing: 0, x: 12, y: 12)
                    head(x: 13, y: -33, bob: 0)
                    PetCollar(mid: CGPoint(x: 8.5, y: -24), neckAngle: -70,
                              length: 16, width: 4.6, tagSize: 4.4)
                } else {
                    tailView(wag: wag, grounded: false)
                    farLeg(swing: legSwing, x: -14, y: 10)
                    farLeg(swing: -legSwing, x: 16, y: 10)
                    Capsule()
                        .fill(LinearGradient(colors: [fur, furDark],
                                             startPoint: .top, endPoint: .bottom))
                        .frame(width: 52, height: 26)
                        .overlay { bodyMarkings }
                        .clipShape(Capsule())
                        .offset(y: bob)
                    nearLeg(swing: -legSwing, x: -18, y: 13)
                    nearLeg(swing: legSwing, x: 12, y: 13)
                    head(x: 26, y: -18, bob: bob * 0.7)
                    PetCollar(mid: CGPoint(x: 17.5, y: -11.5 + bob * 0.4), neckAngle: -35,
                              length: 17, width: 4.8, tagSize: 4.6)
                }
            }
            .frame(width: 90, height: 64)
            // Shadow lives INSIDE the scaled space, pinned to the foot line
            // (paws bottom out ~11 pt above the layout box) — outside it,
            // small breeds hover over a shadow parked at the wrapper floor.
            .contactShadow(width: 56, opacity: 0.4, raise: 9)
            .scaleEffect(1.55 * spec.bodyScale)
            .frame(width: 140, height: 100)
        }
    }

    @ViewBuilder
    private func tailView(wag: Double, grounded: Bool) -> some View {
        if spec.curlTail {
            // A pug's tail is a cinnamon roll: nearly the whole circle.
            TailArc(color: furDark, lineWidth: 4.6, diameter: 12,
                    from: 0.02, to: 0.94, baseRotation: -30,
                    swing: wag * 0.3,
                    root: grounded ? CGPoint(x: -13, y: -4) : CGPoint(x: -21, y: -7))
        } else if grounded {
            // Resting on the floor beside the haunch, sweeping
            // Start at the rump's ground line and sweep LEFT along the
            // floor, curling gently up at the tip.
            TailArc(color: furDark, lineWidth: spec.featheredTail ? 6.5 : 5,
                    diameter: 34, from: 0.25, to: 0.40, baseRotation: 0,
                    swing: wag * 0.3, root: CGPoint(x: -14, y: 14))
        } else {
            // Up and curving over the back
            TailArc(color: furDark, lineWidth: spec.featheredTail ? 6.5 : 5,
                    diameter: 34, from: 0.30, to: 0.55, baseRotation: 0,
                    swing: wag, root: CGPoint(x: -24, y: -6))
        }
    }

    @ViewBuilder
    private var bodyMarkings: some View {
        if spec.spots {
            ForEach(0..<5, id: \.self) { i in
                Circle()
                    .fill(.black.opacity(0.8))
                    .frame(width: [5.0, 4, 6, 4, 5][i],
                           height: [5.0, 4, 6, 4, 5][i])
                    .offset(x: [-14.0, -2, 8, 16, -8][i],
                            y: [-4.0, 5, -6, 3, 6][i])
            }
        }
        if spec.saddle {
            Ellipse()
                .fill(furDark.opacity(0.9))
                .frame(width: 34, height: 16)
                .offset(x: -6, y: -5)
        }
        if spec.merle {
            Ellipse().fill(Color(red: 0.72, green: 0.48, blue: 0.30).opacity(0.7))
                .frame(width: 13, height: 9).offset(x: 12, y: 4)
            Ellipse().fill(.white.opacity(0.5))
                .frame(width: 10, height: 7).offset(x: -12, y: -5)
            Ellipse().fill(Color(red: 0.72, green: 0.48, blue: 0.30).opacity(0.6))
                .frame(width: 8, height: 6).offset(x: -2, y: 6)
        }
    }

    /// Head, ears, face, and collar as one unit so nothing drifts apart.
    private func head(x: CGFloat, y: CGFloat, bob: Double) -> some View {
        Group {
            if spec.pointyEars {
                // Far ear darker and tucked back; near ear catches the light
                DogEarTriangle().fill(spec.farFur).frame(width: 8.4, height: 10.4)
                    .rotationEffect(.degrees(-8))
                    .offset(x: -6, y: -13)
                DogEarTriangle().fill(furDark).frame(width: 9, height: 11)
                    .rotationEffect(.degrees(12))
                    .offset(x: 3, y: -15)
            } else {
                // The far floppy ear peeks past the back of the head
                Capsule()
                    .fill(spec.farFur)
                    .frame(width: 8, height: spec.bodyScale < 0.9 ? 10 : 14)
                    .rotationEffect(.degrees(-30), anchor: .top)
                    .offset(x: -9, y: -7)
            }
            Circle()
                .fill(fur)
                .frame(width: 24, height: 24)
            Capsule()
                .fill(spec.snout)
                .frame(width: spec.mask ? 10 : 13, height: spec.mask ? 10 : 9)
                .offset(x: spec.mask ? 8 : 10, y: 3)
            Circle().fill(.black).frame(width: 3.4, height: 3.4)
                .offset(x: spec.mask ? 13 : 16, y: 2)
            Circle().fill(.black).frame(width: 2.6, height: 2.6)
                .offset(x: 4, y: -3)
            if !spec.pointyEars {
                Capsule()
                    .fill(furDark)
                    .frame(width: 9, height: spec.bodyScale < 0.9 ? 11 : 15)
                    .rotationEffect(.degrees(24), anchor: .top)
                    .offset(x: -4, y: -8)
            }
        }
        .offset(x: x, y: y + bob)
    }

    private func farLeg(swing: Double, x: CGFloat, y: CGFloat) -> some View {
        Capsule()
            .fill(spec.farFur)
            .frame(width: 5.5, height: 16)
            .rotationEffect(.degrees(swing), anchor: .top)
            .offset(x: x, y: y)
    }

    private func nearLeg(swing: Double, x: CGFloat, y: CGFloat) -> some View {
        Capsule()
            .fill(LinearGradient(colors: [fur, furDark],
                                 startPoint: .top, endPoint: .bottom))
            .frame(width: 6, height: 18)
            .rotationEffect(.degrees(swing), anchor: .top)
            .offset(x: x, y: y)
    }
}

private struct DogEarTriangle: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}


#if DEBUG
/// Debug-only fixed-pose wrappers for the showcase screen.
struct DebugDog: View {
    let walking: Bool
    let sitting: Bool
    var body: some View {
        DogFigure(breed: .golden, walking: walking, sitting: sitting, excited: false)
    }
}

struct DebugCat: View {
    let walking: Bool
    let sitting: Bool
    var body: some View {
        CatFigure(coat: .gray, walking: walking, sitting: sitting)
    }
}
#endif
