import SwiftUI

/// The kitchen: the fridge holds fresh film, and the shelf above it holds
/// everything you've shot. Swipe (or tap the hints) to move between them.
struct KitchenView: View {
    @EnvironmentObject private var store: RollStore

    enum Floor { case fridge, shelf }
    @State private var floor: Floor = .fridge
    @State private var dragOffset: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            let h = geo.size.height
            VStack(spacing: 0) {
                ShelfFloor(onNavigateDown: { floor = .fridge; Haptics.detent() })
                    .frame(width: geo.size.width, height: h)
                FridgeFloor(onNavigateUp: { floor = .shelf; Haptics.detent() })
                    .frame(width: geo.size.width, height: h)
            }
            .offset(y: (floor == .fridge ? -h : 0) + dragOffset)
            .animation(.spring(duration: 0.55, bounce: 0.18), value: floor)
            .gesture(
                DragGesture()
                    .onChanged { value in
                        let t = value.translation.height
                        // Only resist at the ends of travel.
                        if (floor == .fridge && t < 0) || (floor == .shelf && t > 0) {
                            dragOffset = t / 3
                        } else {
                            dragOffset = t / 1.2
                        }
                    }
                    .onEnded { value in
                        defer { dragOffset = 0 }
                        let t = value.translation.height
                        if floor == .fridge, t > 90 {
                            floor = .shelf
                            Haptics.detent()
                        } else if floor == .shelf, t < -90 {
                            floor = .fridge
                            Haptics.detent()
                        }
                    }
            )
        }
        .background(Theme.darkroom)
        .ignoresSafeArea()
        .onAppear {
            if RadioState.shared.isOn {
                SoundEngine.shared.startLoop(.kitchenRadio, volume: 0.22)
            }
        }
        .onDisappear {
            SoundEngine.shared.stopLoop(.kitchenRadio)
        }
    }
}

// MARK: - The room

/// Warm plaster wall, baseboard, and worn wood floor — somebody lives here.
private struct RoomBackground: View {
    var lampGlow: Bool = true

    var body: some View {
        GeometryReader { geo in
            let floorTop = geo.size.height * 0.82
            ZStack(alignment: .top) {
                // Plaster wall with a soft lamp pool
                LinearGradient(colors: [Color(red: 0.19, green: 0.15, blue: 0.115),
                                        Color(red: 0.145, green: 0.11, blue: 0.085)],
                               startPoint: .top, endPoint: .bottom)
                if lampGlow {
                    RadialGradient(colors: [Color(red: 1.0, green: 0.8, blue: 0.5).opacity(0.13), .clear],
                                   center: .init(x: 0.5, y: 0.22), startRadius: 30, endRadius: 420)
                }

                // Wallpaper: faint vertical stripes
                Canvas { context, size in
                    var x: CGFloat = 14
                    while x < size.width {
                        context.fill(Path(CGRect(x: x, y: 0, width: 2, height: floorTop)),
                                     with: .color(.white.opacity(0.016)))
                        x += 34
                    }
                }

                // Surface grain on the wall
                Speckle(density: 900, lightAlpha: 0.022, darkAlpha: 0.045, seed: 0xA11)
                    .frame(height: floorTop)

                // Baseboard
                Rectangle()
                    .fill(LinearGradient(colors: [Color(red: 0.32, green: 0.25, blue: 0.18),
                                                  Color(red: 0.24, green: 0.18, blue: 0.13)],
                                         startPoint: .top, endPoint: .bottom))
                    .frame(height: 14)
                    .offset(y: floorTop - 14)
                    .overlay(alignment: .top) {
                        Rectangle().fill(.white.opacity(0.12)).frame(height: 1)
                            .offset(y: floorTop - 14)
                    }

                // Perspective wood floor: boards rush toward you, seams
                // converge on a vanishing point behind the baseboard.
                Canvas { context, size in
                    let fh = size.height - floorTop
                    guard fh > 0 else { return }
                    let vp = CGPoint(x: size.width / 2, y: floorTop - fh * 2.2)

                    // Boards: nearer rows are taller and lighter
                    var y = floorTop
                    var rowH: CGFloat = fh * 0.10
                    var i = 0
                    while y < size.height {
                        let t = (y - floorTop) / fh
                        let base = 0.24 + 0.10 * t
                        context.fill(Path(CGRect(x: 0, y: y, width: size.width, height: rowH + 1)),
                                     with: .color(Color(red: base + 0.05, green: base * 0.72,
                                                        blue: base * 0.45)))
                        context.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1.5)),
                                     with: .color(.black.opacity(0.35)))
                        y += rowH
                        rowH *= 1.55
                        i += 1
                    }

                    // Converging seams
                    for k in stride(from: -3, through: 3, by: 1) {
                        let bottomX = size.width / 2 + CGFloat(k) * size.width * 0.24
                        var path = Path()
                        path.move(to: CGPoint(x: bottomX, y: size.height))
                        path.addLine(to: vp)
                        context.clip(to: Path(CGRect(x: 0, y: floorTop, width: size.width, height: fh)))
                        context.stroke(path, with: .color(.black.opacity(0.22)), lineWidth: 1.2)
                    }
                }

                // Grain on the floor too
                Speckle(density: 350, lightAlpha: 0.02, darkAlpha: 0.05, seed: 0xF10)
                    .frame(height: geo.size.height - floorTop)
                    .offset(y: floorTop)

                // Ambient occlusion where wall meets floor
                LinearGradient(colors: [.black.opacity(0.32), .clear],
                               startPoint: .top, endPoint: .bottom)
                    .frame(height: 34)
                    .offset(y: floorTop)

                // Room vignette: corners fall away
                RadialGradient(colors: [.clear, .black.opacity(0.42)],
                               center: .init(x: 0.5, y: 0.45),
                               startRadius: geo.size.width * 0.42,
                               endRadius: geo.size.width * 1.05)
            }
        }
        .ignoresSafeArea()
    }
}

/// A bobbing, tappable hint between floors.
private struct FloorHint: View {
    let label: String
    let up: Bool
    let action: () -> Void
    @State private var bob = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                if up {
                    Image(systemName: "chevron.compact.up")
                        .font(.system(size: 26))
                        .offset(y: bob ? -4 : 2)
                }
                Text(label)
                    .font(Theme.edge(10))
                if !up {
                    Image(systemName: "chevron.compact.down")
                        .font(.system(size: 26))
                        .offset(y: bob ? 4 : -2)
                }
            }
            .foregroundStyle(Theme.amber.opacity(0.75))
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) {
                bob = true
            }
        }
        .accessibilityLabel(label)
    }
}

// MARK: - The fridge floor

private struct FridgeFloor: View {
    @EnvironmentObject private var store: RollStore
    let onNavigateUp: () -> Void
    @State private var doorAngle: Double = 0        // 0 closed … -104 open
    @State private var selected: FilmStock?
    @State private var magnets: [(roll: Roll, frame: Frame)] = []
    @State private var wallPhoto: (roll: Roll, frame: Frame)?
    @State private var zoomWall: MagnetSelection?

    @ObservedObject private var household = PetHousehold.shared
    @State private var activeDog: DogBreed?
    @State private var showManual = false

    private var developedRolls: Int {
        store.rolls.filter { $0.status == .developed }.count
    }

    /// The studio grows with every roll you develop, up to a point.
    private var growthStage: Int {
        min(4, developedRolls)
    }

    private var doorOpen: Bool { doorAngle < -90 }

    var body: some View {
        ZStack {
            RoomBackground()

            // Wall furniture, drifting a touch slower than the fridge
            GeometryReader { geo in
                WallClock()
                    .position(x: geo.size.width * 0.82, y: geo.size.height * 0.20)
                Group {
                    if let wall = wallPhoto {
                        FramedUserPhoto(roll: wall.roll, frame: wall.frame, maxSide: 66) {
                            zoomWall = MagnetSelection(roll: wall.roll, frame: wall.frame)
                        }
                    } else {
                        FramedMiniPrint()
                    }
                }
                .position(x: geo.size.width * 0.16, y: geo.size.height * 0.24)
            }
            .parallax(4)

            VStack(spacing: 12) {
                FloorHint(label: "SWIPE UP · THE SHELF", up: true, action: onNavigateUp)
                    .padding(.top, 62)

                Text(doorOpen ? "Pick a box." : "Film keeps best in the fridge.")
                    .font(Theme.edge(12))
                    .foregroundStyle(Theme.silver.opacity(0.7))
                    .padding(.top, 2)

                Spacer(minLength: 8)

                HStack(alignment: .bottom, spacing: -6) {
                    FloraColumn(stage: growthStage, leading: true)
                        .padding(.bottom, 4)
                        .parallax(13)
                    FridgeBody(doorAngle: $doorAngle, selected: $selected,
                               magnets: magnets, onManual: { showManual = true })
                        .parallax(9)
                    FloraColumn(stage: growthStage, leading: false)
                        .padding(.bottom, 4)
                        .parallax(13)
                }
                .padding(.horizontal, 6)
                // The fridge stands back at the wall line; the dog's lane is
                // the foreground strip below, clear of the door's swing.
                .padding(.bottom, 128)
            }

            // Whoever's turn it is to be underfoot today
            if let activeDog {
                RoamingDog(doorAngle: doorAngle, breed: activeDog)
                    .parallax(15)
            }
        }
        .fullScreenCover(item: $zoomWall) { selection in
            SinglePrintView(roll: selection.roll, frame: selection.frame)
        }
        .onAppear {
            household.syncWithProgress(developedRolls: developedRolls)
            activeDog = household.pickDog()
            dealMagnets()
        }
        .onChange(of: household.dogsEnabled) { _, _ in
            activeDog = household.pickDog()
        }
        .sheet(isPresented: $showManual) { ManualView() }
        .sheet(item: $selected) { stock in
            StockDetailView(stock: stock)
                .presentationDetents([.large])
        }
    }

    /// 1–3 of the user's own developed frames, re-dealt every visit — plus
    /// one for the frame on the wall.
    private func dealMagnets() {
        let pool = store.fridgeWorthyFrames.shuffled()
        magnets = Array(pool.prefix(pool.count >= 3 ? 3 : min(pool.count, 2)))
        wallPhoto = pool.dropFirst(3).first ?? pool.last
    }
}

/// A tap ruffles any plant: leaves shiver and complain politely.
private struct Ruffleable: ViewModifier {
    @State private var ruffle = false

    func body(content: Content) -> some View {
        content
            .rotationEffect(.degrees(ruffle ? 3 : 0), anchor: .bottom)
            .animation(ruffle
                       ? .interpolatingSpring(stiffness: 300, damping: 4)
                       : .spring(duration: 0.5, bounce: 0.4), value: ruffle)
            .onTapGesture {
                SoundEngine.shared.play(.rustle)
                Haptics.detent()
                ruffle = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { ruffle = false }
            }
    }
}

extension View {
    func ruffleable() -> some View { modifier(Ruffleable()) }
}

private struct PottedPlant: View {
    var stage: Int = 0   // 0…4: the plant fills out with use

    var body: some View {
        VStack(spacing: -6) {
            ZStack {
                leaf(angle: -28, height: 46)
                leaf(angle: 24, height: 52)
                leaf(angle: -4, height: 60)
                if stage >= 1 { leaf(angle: -42, height: 38) }
                if stage >= 1 { leaf(angle: 38, height: 42) }
                if stage >= 2 { leaf(angle: -14, height: 66) }
                if stage >= 3 { leaf(angle: 12, height: 70) }
                if stage >= 4 { leaf(angle: -34, height: 58) }
                if stage >= 4 { leaf(angle: 46, height: 50) }
            }
            .frame(height: 58 + CGFloat(min(stage, 3)) * 5)
            // Terracotta pot
            UnevenRoundedRectangle(topLeadingRadius: 4, bottomLeadingRadius: 10,
                                   bottomTrailingRadius: 10, topTrailingRadius: 4)
                .fill(LinearGradient(colors: [Color(red: 0.63, green: 0.36, blue: 0.24),
                                              Color(red: 0.48, green: 0.26, blue: 0.17)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: 40, height: 34)
        }
        .shadow(color: .black.opacity(0.4), radius: 4, y: 3)
        .ruffleable()
    }

    private func leaf(angle: Double, height: CGFloat) -> some View {
        Ellipse()
            .fill(LinearGradient(colors: [Color(red: 0.24, green: 0.38, blue: 0.22),
                                          Color(red: 0.14, green: 0.25, blue: 0.13)],
                                 startPoint: .top, endPoint: .bottom))
            .frame(width: 16, height: height)
            .rotationEffect(.degrees(angle), anchor: .bottom)
    }
}

/// A spiky snake plant for the maturing studio.
private struct SnakePlant: View {
    var body: some View {
        VStack(spacing: -4) {
            ZStack {
                blade(angle: -16, height: 52)
                blade(angle: -5, height: 64)
                blade(angle: 7, height: 58)
                blade(angle: 18, height: 46)
            }
            .frame(height: 62)
            Capsule()
                .fill(LinearGradient(colors: [Color(red: 0.55, green: 0.42, blue: 0.30),
                                              Color(red: 0.40, green: 0.30, blue: 0.21)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: 34, height: 26)
        }
        .shadow(color: .black.opacity(0.4), radius: 4, y: 3)
        .ruffleable()
    }

    private func blade(angle: Double, height: CGFloat) -> some View {
        UnevenRoundedRectangle(topLeadingRadius: 6, bottomLeadingRadius: 1,
                               bottomTrailingRadius: 1, topTrailingRadius: 6)
            .fill(LinearGradient(colors: [Color(red: 0.35, green: 0.48, blue: 0.26),
                                          Color(red: 0.18, green: 0.30, blue: 0.15)],
                                 startPoint: .top, endPoint: .bottom))
            .frame(width: 9, height: height)
            .rotationEffect(.degrees(angle), anchor: .bottom)
    }
}

/// The greenery flanking the fridge — it fills in as the studio matures.
private struct FloraColumn: View {
    let stage: Int
    let leading: Bool

    var body: some View {
        HStack(alignment: .bottom, spacing: -14) {
            if leading {
                PottedPlant(stage: stage)
                if stage >= 3 { SnakePlant().padding(.bottom, 2) }
            } else {
                if stage >= 2 { SnakePlant().padding(.bottom, 2) }
                if stage >= 3 { PottedPlant(stage: stage - 2) }
                if stage < 2 { Color.clear.frame(width: 54, height: 10) }
            }
        }
    }
}

struct MagnetSelection: Identifiable {
    let roll: Roll
    let frame: Frame
    var id: UUID { frame.id }
}

private struct FridgeBody: View {
    @EnvironmentObject private var store: RollStore
    @Binding var doorAngle: Double
    @Binding var selected: FilmStock?
    let magnets: [(roll: Roll, frame: Frame)]
    var onManual: () -> Void = {}

    @State private var dragging = false
    @State private var sealPopped = false
    @State private var zoomMagnet: MagnetSelection?

    private let mint = Color(red: 0.72, green: 0.82, blue: 0.76)
    private let mintDark = Color(red: 0.55, green: 0.67, blue: 0.60)
    private var doorOpen: Bool { doorAngle < -90 }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                cabinetDepth(size: geo.size)
                interior(size: geo.size)
                door(size: geo.size)
            }
        }
        .aspectRatio(0.62, contentMode: .fit)
        .frame(maxWidth: 316)
        .fullScreenCover(item: $zoomMagnet) { selection in
            SinglePrintView(roll: selection.roll, frame: selection.frame)
        }
    }

    /// The cabinet is a box, not a poster: a lit top and a shaded right
    /// side recede behind the front.
    private func cabinetDepth(size: CGSize) -> some View {
        let d: CGFloat = 15
        return ZStack(alignment: .topLeading) {
            // Top face
            Path { p in
                p.move(to: CGPoint(x: 8, y: 0))
                p.addLine(to: CGPoint(x: 8 + d, y: -d))
                p.addLine(to: CGPoint(x: size.width + d - 8, y: -d))
                p.addLine(to: CGPoint(x: size.width - 8, y: 0))
                p.closeSubpath()
            }
            .fill(LinearGradient(colors: [Color(red: 0.85, green: 0.92, blue: 0.87),
                                          mint],
                                 startPoint: .top, endPoint: .bottom))
            // Right side face
            Path { p in
                p.move(to: CGPoint(x: size.width - 1, y: 4))
                p.addLine(to: CGPoint(x: size.width + d - 1, y: 4 - d))
                p.addLine(to: CGPoint(x: size.width + d - 1, y: size.height - 26))
                p.addLine(to: CGPoint(x: size.width - 1, y: size.height - 8))
                p.closeSubpath()
            }
            .fill(mintDark.opacity(0.75))
            .overlay(
                Path { p in
                    p.move(to: CGPoint(x: size.width - 1, y: 4))
                    p.addLine(to: CGPoint(x: size.width + d - 1, y: 4 - d))
                    p.addLine(to: CGPoint(x: size.width + d - 1, y: size.height - 26))
                    p.addLine(to: CGPoint(x: size.width - 1, y: size.height - 8))
                    p.closeSubpath()
                }
                .fill(.black.opacity(0.28))
            )
        }
    }

    private func interior(size: CGSize) -> some View {
        RoundedRectangle(cornerRadius: 22)
            .fill(
                LinearGradient(colors: [Color(red: 0.16, green: 0.15, blue: 0.13),
                                        Color(red: 0.09, green: 0.085, blue: 0.075)],
                               startPoint: .top, endPoint: .bottom)
            )
            .overlay(alignment: .top) {
                // Interior lamp glow
                Ellipse()
                    .fill(Theme.amber.opacity(doorOpen ? 0.32 : 0))
                    .frame(width: size.width * 0.9, height: 90)
                    .blur(radius: 32)
                    .offset(y: -16)
                    .animation(.easeOut(duration: 0.4).delay(0.1), value: doorOpen)
            }
            .overlay {
                VStack(spacing: 0) {
                    ForEach(Array(stride(from: 0, to: FilmStock.catalog.count, by: 3)), id: \.self) { row in
                        HStack(alignment: .bottom, spacing: 10) {
                            ForEach(FilmStock.catalog[row..<min(row + 3, FilmStock.catalog.count)]) { stock in
                                FilmBoxView(stock: stock)
                                    .onTapGesture {
                                        guard doorOpen else { return }
                                        Haptics.detent()
                                        selected = stock
                                    }
                            }
                        }
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        // Glass shelf under each row
                        Rectangle()
                            .fill(LinearGradient(colors: [.white.opacity(0.35), .white.opacity(0.08)],
                                                 startPoint: .top, endPoint: .bottom))
                            .frame(height: 3)
                            .padding(.horizontal, 8)
                    }
                }
                .padding(.vertical, 14)
                .padding(.horizontal, 10)
            }
            .clipShape(RoundedRectangle(cornerRadius: 22))
    }

    // MARK: The door — tap to toggle, or pull it like you mean it

    private func door(size: CGSize) -> some View {
        DoorFlip(
            angle: doorAngle,
            front: ZStack { doorShell(size: size); doorFront(size: size) },
            back: doorBack(size: size),
            onTap: { toggleDoor() }
        )
        .animation(dragging ? nil : .spring(duration: 0.7, bounce: 0.24), value: doorAngle)
        .compositingGroup()
        .shadow(color: .black.opacity(doorOpen ? 0.55 : 0.3),
                radius: doorOpen ? 18 : 6, x: doorOpen ? 26 : 3, y: 6)
        .highPriorityGesture(doorDrag(size: size))
    }

    private func toggleDoor() {
        let opening = !doorOpen
        doorAngle = opening ? -104 : 0
        if opening {
            SoundEngine.shared.play(.fridgeOpen)
        } else {
            // The thunk belongs to the moment the seal catches, not the tap.
            SoundEngine.shared.play(.fridgeClose, after: 0.42)
        }
        Haptics.advance()
    }

    private func doorDrag(size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 8, coordinateSpace: .global)
            .onChanged { value in
                dragging = true
                // Hinge is on the left: the handle edge sweeps LEFT across
                // the screen as the door opens, so leftward drags open it
                // and rightward drags close it. The full screen width maps
                // to a bit more than the full swing, so the door tracks the
                // finger across the whole display.
                let base: Double = doorOpen ? -104 : 0
                let screenWidth = UIScreen.main.bounds.width
                let proposed = base + Double(value.translation.width / screenWidth) * 120
                doorAngle = min(0, max(-112, proposed))
                if !sealPopped, doorAngle < -8, base == 0 {
                    sealPopped = true
                    SoundEngine.shared.play(.fridgeOpen)
                    Haptics.detent()
                }
            }
            .onEnded { _ in
                dragging = false
                let willOpen = doorAngle < -52
                if !willOpen, doorAngle < -8 {
                    SoundEngine.shared.play(.fridgeClose, after: 0.28)
                }
                doorAngle = willOpen ? -104 : 0
                sealPopped = false
                Haptics.advance()
            }
    }

    private func doorShell(size: CGSize) -> some View {
        RoundedRectangle(cornerRadius: 22)
            .fill(
                LinearGradient(colors: [mint, mintDark],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            )
            .overlay {
                Speckle(density: 400, lightAlpha: 0.05, darkAlpha: 0.03, seed: 0xD00)
                    .clipShape(RoundedRectangle(cornerRadius: 22))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 22)
                    .strokeBorder(
                        LinearGradient(colors: [.white.opacity(0.5), .black.opacity(0.3)],
                                       startPoint: .top, endPoint: .bottom),
                        lineWidth: 2.5)
            }
    }

    private func doorFront(size: CGSize) -> some View {
        ZStack {
            // Raised era panel: light catches the top edge, shadow pools below.
            RoundedRectangle(cornerRadius: 16)
                .fill(
                    LinearGradient(colors: [mint.opacity(0.0), .white.opacity(0.10)],
                                   startPoint: .top, endPoint: .bottom)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 16)
                        .strokeBorder(
                            LinearGradient(colors: [.black.opacity(0.18), .white.opacity(0.45)],
                                           startPoint: .top, endPoint: .bottom),
                            lineWidth: 2)
                        .blur(radius: 0.4)
                }
                .padding(EdgeInsets(top: size.height * 0.055, leading: size.width * 0.09,
                                    bottom: size.height * 0.055, trailing: size.width * 0.09))

            // Chrome trim line across the upper panel
            Capsule()
                .fill(LinearGradient(colors: [Color(white: 0.96), Color(white: 0.6)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(height: 5)
                .padding(.horizontal, size.width * 0.14)
                .offset(y: -size.height * 0.285)
                .shadow(color: .black.opacity(0.25), radius: 1, y: 1)

            // Stamped enamel badge: dark lettering, light catching the lower
            // edge. Hold it down and the owner's manual falls out.
            Text("REVELA")
                .font(Theme.display(size.width * 0.085))
                .foregroundStyle(
                    LinearGradient(colors: [Color(white: 0.30), Color(white: 0.10)],
                                   startPoint: .top, endPoint: .bottom)
                )
                .shadow(color: .white.opacity(0.5), radius: 0.5, y: 1)
                .offset(y: -size.height * 0.37)
                .onLongPressGesture(minimumDuration: 0.6) {
                    Haptics.shutter()
                    SoundEngine.shared.play(.envelope, volume: 0.6)
                    onManual()
                }

            // The user's own prints, pinned with magnets
            if magnets.isEmpty {
                PolaroidMagnet()
                    .rotationEffect(.degrees(-7))
                    .offset(x: -size.width * 0.24, y: -size.height * 0.12)
            } else {
                ForEach(Array(magnets.enumerated()), id: \.element.frame.id) { i, item in
                    MagnetPhoto(roll: item.roll, frame: item.frame)
                        .rotationEffect(.degrees([-7.0, 5.0, -3.0][i % 3]))
                        .offset(magnetOffset(i, size: size))
                        // Take the print off the fridge for a closer look.
                        .onTapGesture {
                            SoundEngine.shared.play(.photoFlip, volume: 0.6)
                            Haptics.detent()
                            zoomMagnet = MagnetSelection(roll: item.roll, frame: item.frame)
                        }
                }
            }

            // Chrome handle, hinge side opposite
            Capsule()
                .fill(LinearGradient(colors: [Color(white: 0.95), Color(white: 0.55)],
                                     startPoint: .leading, endPoint: .trailing))
                .frame(width: 12, height: size.height * 0.34)
                .shadow(color: .black.opacity(0.4), radius: 3, x: 2, y: 3)
                .offset(x: size.width / 2 - 20)
        }
    }

    private func magnetOffset(_ i: Int, size: CGSize) -> CGSize {
        let spots: [CGSize] = [
            CGSize(width: -size.width * 0.22, height: -size.height * 0.13),
            CGSize(width: size.width * 0.16, height: -size.height * 0.02),
            CGSize(width: -size.width * 0.12, height: size.height * 0.20),
        ]
        return spots[i % spots.count]
    }

    /// The inside of the door: cream liner with racks of spare canisters.
    /// Mirrored so it reads correctly once the door has swung around.
    private func doorBack(size: CGSize) -> some View {
        RoundedRectangle(cornerRadius: 22)
            .fill(Color(red: 0.91, green: 0.89, blue: 0.82))
            .overlay {
                VStack(spacing: size.height * 0.16) {
                    doorRack(size: size)
                    doorRack(size: size)
                }
                .offset(y: size.height * 0.12)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 22)
                    .strokeBorder(Color.black.opacity(0.15), lineWidth: 2)
            }
            .clipShape(RoundedRectangle(cornerRadius: 22))
            .scaleEffect(x: -1)
    }

    private func doorRack(size: CGSize) -> some View {
        VStack(spacing: -7) {
            HStack(spacing: 12) {
                ForEach(0..<3, id: \.self) { _ in
                    // Spare 35mm canisters riding in the door
                    RoundedRectangle(cornerRadius: 4)
                        .fill(LinearGradient(colors: [Color(white: 0.35), Color(white: 0.75), Color(white: 0.3)],
                                             startPoint: .leading, endPoint: .trailing))
                        .frame(width: 20, height: 30)
                }
            }
            RoundedRectangle(cornerRadius: 3)
                .fill(LinearGradient(colors: [Color(white: 0.85), Color(white: 0.6)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: size.width * 0.62, height: 9)
                .shadow(color: .black.opacity(0.2), radius: 2, y: 2)
        }
    }
}

/// A hinged door whose two faces swap exactly when the animated angle passes
/// edge-on (90°) — from the viewer's point of view, never on a timer.
private struct DoorFlip<Front: View, Back: View>: View, Animatable {
    var angle: Double        // 0 = closed … -104 = open
    let front: Front
    let back: Back
    let onTap: () -> Void

    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    var body: some View {
        ZStack {
            front.opacity(angle > -90 ? 1 : 0)
            back.opacity(angle <= -90 ? 1 : 0)
        }
        // Hit area and tap live INSIDE the rotation, so when the door swings
        // open its tap target swings away too — leaving the shelves tappable.
        .contentShape(RoundedRectangle(cornerRadius: 22))
        .onTapGesture(perform: onTap)
        .rotation3DEffect(
            .degrees(angle),
            axis: (x: 0, y: 1, z: 0),
            anchor: .leading,
            perspective: 0.32
        )
    }
}

/// One of the user's developed frames, pinned under a magnet dot.
private struct MagnetPhoto: View {
    @EnvironmentObject private var store: RollStore
    let roll: Roll
    let frame: Frame
    @State private var image: UIImage?
    @State private var isPortrait = false

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Color(white: 0.2)
                if let image {
                    Image(uiImage: image).resizable().scaledToFit()
                }
            }
            // The paper matches the shot: portrait prints hang tall.
            .frame(width: isPortrait ? 48 : 66, height: isPortrait ? 62 : 50)
            .clipped()
        }
        .padding(5)
        .background(Color(red: 0.96, green: 0.95, blue: 0.9))
        .overlay(alignment: .top) {
            Circle()
                .fill(LinearGradient(colors: [Theme.stopBath, Theme.stopBath.opacity(0.7)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 13, height: 13)
                .shadow(color: .black.opacity(0.4), radius: 1, y: 1)
                .offset(y: -5)
        }
        .shadow(color: .black.opacity(0.35), radius: 2, x: 1, y: 2)
        .task {
            guard image == nil else { return }
            let url = store.frameURL(roll, index: frame.index)
            let loaded = await Task.detached {
                ImageLoading.downsampled(url: url, maxDimension: 140)
            }.value
            if let loaded {
                image = loaded
                isPortrait = loaded.size.height > loaded.size.width
            }
        }
    }
}

private struct PolaroidMagnet: View {
    var body: some View {
        VStack(spacing: 3) {
            LinearGradient(colors: [Color(red: 0.85, green: 0.6, blue: 0.35),
                                    Color(red: 0.4, green: 0.3, blue: 0.35)],
                           startPoint: .top, endPoint: .bottom)
                .frame(width: 40, height: 34)
            Color.clear.frame(width: 40, height: 9)
        }
        .padding(4)
        .background(Color(red: 0.96, green: 0.95, blue: 0.9))
        .shadow(color: .black.opacity(0.3), radius: 2, x: 1, y: 2)
    }
}

/// A box of film on the fridge shelf, drawn as an actual box: front face,
/// a lit cardboard top, and a shaded side that continues the artwork.
struct FilmBoxView: View {
    let stock: FilmStock

    private let w: CGFloat = 70
    private let h: CGFloat = 62
    private let d: CGFloat = 8   // box depth, receding up-right

    var body: some View {
        ZStack(alignment: .topLeading) {
            // Top face: catching the fridge lamp
            BoxTopFace(w: w, h: h, d: d)
                .fill(LinearGradient(colors: [Color(red: 0.98, green: 0.95, blue: 0.88),
                                              Color(red: 0.86, green: 0.82, blue: 0.72)],
                                     startPoint: .top, endPoint: .bottom))
                .overlay(BoxTopFace(w: w, h: h, d: d).stroke(.black.opacity(0.18), lineWidth: 0.7))

            // Side face: the artwork wraps around, in shadow
            BoxSideFace(w: w, h: h, d: d)
                .fill(LinearGradient(colors: stock.swatch,
                                     startPoint: .top, endPoint: .bottom))
                .overlay(BoxSideFace(w: w, h: h, d: d).fill(.black.opacity(0.45)))

            frontFace
                .frame(width: w, height: h)
                .offset(y: d)
        }
        .frame(width: w + d, height: h + d)
        .shadow(color: .black.opacity(0.5), radius: 3, x: 2, y: 3)
    }

    private var frontFace: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: stock.swatch,
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .frame(height: 26)
                .overlay(alignment: .bottomTrailing) {
                    Text(String(stock.iso))
                        .font(Theme.display(13))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.7), radius: 1, y: 1)
                        .padding(3)
                }
                .overlay(alignment: .top) {
                    // Seam under the lid
                    Rectangle().fill(.black.opacity(0.25)).frame(height: 1.5)
                }
            VStack(spacing: 1) {
                Text(stock.name)
                    .font(Theme.display(9.5))
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Text(kindLine)
                    .font(.system(size: 5.5, weight: .semibold))
                    .kerning(0.4)
                    .foregroundStyle(Theme.ink.opacity(0.65))
            }
            .padding(.vertical, 5)
            .padding(.horizontal, 3)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(red: 0.93, green: 0.89, blue: 0.8))
            .foregroundStyle(Theme.ink)
        }
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: 1, bottomLeadingRadius: 3,
                                          bottomTrailingRadius: 3, topTrailingRadius: 1))
    }

    private var kindLine: String {
        switch stock.kind {
        case .colorNegative: return "COLOR NEGATIVE FILM"
        case .slide: return "COLOR REVERSAL FILM"
        case .blackAndWhite: return "PANCHROMATIC B&W"
        case .instant: return "INSTANT FILM"
        case .cine: return "MOTION PICTURE FILM"
        }
    }
}

/// Top of the box: a parallelogram receding up-right by the box depth.
private struct BoxTopFace: Shape {
    let w: CGFloat, h: CGFloat, d: CGFloat
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 0, y: d))          // front-top-left
        p.addLine(to: CGPoint(x: d, y: 0))       // back-top-left
        p.addLine(to: CGPoint(x: w + d, y: 0))   // back-top-right
        p.addLine(to: CGPoint(x: w, y: d))       // front-top-right
        p.closeSubpath()
        return p
    }
}

/// Right side of the box, between the front and the receded back edge.
private struct BoxSideFace: Shape {
    let w: CGFloat, h: CGFloat, d: CGFloat
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: w, y: d))              // front-top-right
        p.addLine(to: CGPoint(x: w + d, y: 0))       // back-top-right
        p.addLine(to: CGPoint(x: w + d, y: h))       // back-bottom-right
        p.addLine(to: CGPoint(x: w, y: h + d))       // front-bottom-right
        p.closeSubpath()
        return p
    }
}

// MARK: - Stock detail ("the back of the box") + the load ritual

struct StockDetailView: View {
    @EnvironmentObject private var store: RollStore
    @Environment(\.dismiss) private var dismiss
    let stock: FilmStock

    @State private var capacity = 24
    @State private var honest = true
    @State private var audioMode: AudioMode = .silent
    @State private var service: LabService = .rush
    @State private var loading = false

    private var cameraOccupied: Bool { store.currentRoll != nil }

    var body: some View {
        ZStack {
            if loading {
                LoadRitualView(stock: stock) {
                    store.loadRoll(stock: stock, capacity: capacity, honest: honest,
                                   audioMode: audioMode, service: service)
                    dismiss()
                }
                .transition(.opacity)
            } else {
                detail
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.3), value: loading)
        .background(Theme.darkroom)
        .preferredColorScheme(.dark)
        .interactiveDismissDisabled(loading)
    }

    private var detail: some View {
        ScrollView {
            VStack(spacing: 20) {
                LinearGradient(colors: stock.swatch,
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                    .frame(height: 130)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(alignment: .bottomLeading) {
                        Text(stock.name)
                            .font(Theme.display(30))
                            .foregroundStyle(.white)
                            .shadow(color: .black.opacity(0.6), radius: 3, y: 1)
                            .padding(14)
                    }

                HStack(spacing: 10) {
                    tag(stock.year)
                    tag("ISO \(stock.iso)")
                    tag(kindLabel)
                }

                Text(stock.blurb)
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.silver)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Divider().overlay(Theme.amber.opacity(0.3))

                if cameraOccupied {
                    VStack(spacing: 6) {
                        Text("The camera already has a roll in it.")
                            .font(Theme.display(15))
                            .foregroundStyle(Theme.paper)
                        Text("Finish it — or rewind it — before loading another. That's the covenant.")
                            .font(Theme.edge(11))
                            .foregroundStyle(Theme.silver)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.vertical, 12)
                } else {
                    Picker("Exposures", selection: $capacity) {
                        Text("12").tag(12)
                        Text("24").tag(24)
                        Text("36").tag(36)
                    }
                    .pickerStyle(.segmented)

                    Toggle(isOn: $honest) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Honest roll")
                                .font(Theme.display(16))
                                .foregroundStyle(Theme.paper)
                            Text("No preview. No switching. The lab takes its time.")
                                .font(Theme.edge(11))
                                .foregroundStyle(Theme.silver)
                        }
                    }
                    .tint(Theme.stopBath)

                    if honest {
                        Picker("Service", selection: $service) {
                            ForEach(LabService.allCases) { tier in
                                Text(tier.label).tag(tier)
                            }
                        }
                        .pickerStyle(.segmented)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Motion scenes (hold the shutter)")
                            .font(Theme.edge(11))
                            .foregroundStyle(Theme.silver)
                        Picker("Sound", selection: $audioMode) {
                            ForEach(AudioMode.allCases) { mode in
                                Text(mode.label).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)
                    }

                    Button {
                        loading = true
                    } label: {
                        Text("Tear the foil · load the camera")
                            .font(Theme.display(16))
                            .foregroundStyle(Theme.darkroom)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Theme.amber, in: Capsule())
                    }
                    .padding(.top, 4)
                }
            }
            .padding(22)
        }
    }

    private var kindLabel: String {
        switch stock.kind {
        case .colorNegative: return "C-41 NEG"
        case .slide: return "SLIDE"
        case .blackAndWhite: return "B&W"
        case .instant: return "INSTANT"
        case .cine: return "CINE"
        }
    }

    private func tag(_ text: String) -> some View {
        Text(text)
            .font(Theme.edge(11))
            .foregroundStyle(Theme.amber)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .overlay(Capsule().strokeBorder(Theme.amber.opacity(0.4)))
    }
}

/// The load ritual, timed to the film_load sound: foil tears at 0.0s, the
/// canister drops at ~0.34s, the leader catches at ~0.52s.
private struct LoadRitualView: View {
    let stock: FilmStock
    let onLoaded: () -> Void

    private enum Phase { case foil, drop, thread, ready }
    @State private var phase: Phase = .foil
    @State private var foilSplit: CGFloat = 0

    var body: some View {
        VStack(spacing: 34) {
            Spacer()

            ZStack {
                // Camera back silhouette
                RoundedRectangle(cornerRadius: 14)
                    .fill(Color(white: 0.09))
                    .frame(width: 250, height: 160)
                    .overlay {
                        HStack {
                            Circle().strokeBorder(Color(white: 0.3), lineWidth: 3)
                                .frame(width: 62, height: 62)
                            Spacer()
                            RoundedRectangle(cornerRadius: 3)
                                .strokeBorder(Color(white: 0.3), lineWidth: 2)
                                .frame(width: 54, height: 74)
                        }
                        .padding(.horizontal, 36)
                    }
                    .opacity(phase == .foil ? 0 : 1)

                // The canister
                RoundedRectangle(cornerRadius: 7)
                    .fill(LinearGradient(colors: [Color(white: 0.35), Color(white: 0.78), Color(white: 0.3)],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: 46, height: 66)
                    .overlay {
                        LinearGradient(colors: stock.swatch, startPoint: .top, endPoint: .bottom)
                            .frame(width: 46, height: 26)
                            .clipShape(RoundedRectangle(cornerRadius: 2))
                    }
                    .offset(x: phase == .foil ? 0 : -66,
                            y: phase == .foil ? 0 : (phase == .drop ? -8 : 0))
                    .scaleEffect(phase == .foil ? 1.35 : 1)
                    .animation(.spring(duration: 0.45, bounce: 0.3), value: phase)

                // Foil halves tearing apart
                if phase == .foil {
                    HStack(spacing: foilSplit) {
                        foilHalf(leading: true)
                        foilHalf(leading: false)
                    }
                    .transition(.opacity)
                }

                // The leader threading across
                if phase == .thread || phase == .ready {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color(red: 0.75, green: 0.42, blue: 0.16))
                        .frame(width: phase == .ready ? 128 : 30, height: 30)
                        .offset(x: phase == .ready ? 8 : -40)
                        .animation(.easeOut(duration: 0.4), value: phase)
                }
            }
            .frame(height: 220)

            Text(caption)
                .font(Theme.edge(13))
                .foregroundStyle(Theme.silver)
                .contentTransition(.opacity)

            Spacer()
        }
        .frame(maxWidth: .infinity)
        .background(Theme.darkroom)
        .onAppear { run() }
    }

    private var caption: String {
        switch phase {
        case .foil: return "Tearing the foil…"
        case .drop: return "Dropping the canister in…"
        case .thread: return "Threading the leader…"
        case .ready: return "Wound to frame one. Go."
        }
    }

    private func foilHalf(leading: Bool) -> some View {
        UnevenRoundedRectangle(
            topLeadingRadius: leading ? 8 : 1, bottomLeadingRadius: leading ? 8 : 3,
            bottomTrailingRadius: leading ? 3 : 8, topTrailingRadius: leading ? 1 : 8)
            .fill(LinearGradient(colors: [Color(white: 0.72), Color(white: 0.5), Color(white: 0.68)],
                                 startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: 52, height: 104)
    }

    private func run() {
        SoundEngine.shared.play(.filmLoad)
        withAnimation(.easeIn(duration: 0.3)) { foilSplit = 60 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) {
            withAnimation { phase = .drop }
            Haptics.advance()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.62) {
            withAnimation { phase = .thread }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.15) {
            withAnimation { phase = .ready }
            Haptics.detent()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.9) {
            onLoaded()
        }
    }
}

// MARK: - The shelf floor

private struct ShelfFloor: View {
    @EnvironmentObject private var store: RollStore
    let onNavigateDown: () -> Void
    @State private var openRoll: Roll?
    @State private var zoomPhoto: MagnetSelection?
    @State private var slots: [ShelfSlot] = []
    @State private var floorIndex = 0
    @ObservedObject private var household = PetHousehold.shared

    private let slotsPerFloor = 9

    private var shelfRolls: [Roll] {
        store.rolls.filter { $0.status != .loaded }
    }

    private var developedRolls: Int {
        store.rolls.filter { $0.status == .developed }.count
    }

    private var growthStage: Int { min(4, developedRolls) }

    private var pages: [[ShelfSlot]] {
        stride(from: 0, to: max(slots.count, 1), by: slotsPerFloor).map {
            Array(slots[$0..<min($0 + slotsPerFloor, slots.count)])
        }
    }

    var body: some View {
        ZStack {
            RoomBackground(lampGlow: true)

            VStack(spacing: 0) {
                StringLights()
                    .padding(.top, 54)
                    .parallax(4)

                Text("THE SHELF")
                    .font(Theme.display(22))
                    .foregroundStyle(Theme.paper)
                    .padding(.top, 2)

                if pages.count > 1 {
                    Text("floor \(floorIndex + 1) of \(pages.count) · swipe sideways")
                        .font(Theme.edge(9))
                        .foregroundStyle(Theme.silver.opacity(0.6))
                        .padding(.top, 2)
                }

                // Floors rotate sideways like a carousel of rooms — the
                // shelf never spills into the floor below.
                TabView(selection: $floorIndex) {
                    ForEach(Array(pages.enumerated()), id: \.offset) { idx, page in
                        ShelfFloorPage(
                            index: idx,
                            page: page,
                            growth: min(10, developedRolls),
                            onOpenRoll: { open($0) },
                            onZoomPhoto: { zoomPhoto = $0 }
                        )
                        .tag(idx)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .frame(maxHeight: .infinity)

                if shelfRolls.isEmpty {
                    Text("Nothing of yours up here yet.\nFinish a roll and it lands on the shelf.")
                        .multilineTextAlignment(.center)
                        .font(Theme.edge(13))
                        .foregroundStyle(Theme.silver)
                        .padding(.bottom, 6)
                }

                FloorHint(label: "SWIPE DOWN · THE FRIDGE", up: false, action: onNavigateDown)
                    .padding(.bottom, 38)
            }
        }
        .onAppear { dealSlots() }
        .onChange(of: shelfRolls.count) { _, _ in dealSlots() }
        .fullScreenCover(item: $openRoll) { roll in
            PhotoStackView(roll: roll)
        }
        .fullScreenCover(item: $zoomPhoto) { selection in
            SinglePrintView(roll: selection.roll, frame: selection.frame)
        }
    }

    /// Sprinkle knick-knacks into the grid between rolls. The variety grows
    /// with use, dealt from a shuffled no-repeat deck — and the radio is
    /// ALWAYS on the first floor, its exact spot nudged along only as
    /// photos accumulate so it wanders without ever hiding.
    private func dealSlots() {
        var allowed: [DecorKind] = []
        if growthStage >= 1 { allowed.append(.mugBlue) }
        if growthStage >= 2 { allowed += [.books, .jar] }
        if growthStage >= 3 { allowed.append(.mugRust) }

        var deck = allowed.shuffled()
        var photoPool = growthStage >= 3 ? store.fridgeWorthyFrames.shuffled() : []
        var decorID = 0
        var result: [ShelfSlot] = []

        func nextDecor() -> ShelfSlot? {
            decorID += 1
            if !photoPool.isEmpty, Int.random(in: 0..<4) == 0 {
                let pick = photoPool.removeFirst()
                return .framed(pick.roll, pick.frame, decorID)
            }
            guard !allowed.isEmpty else { return nil }
            if deck.isEmpty { deck = allowed.shuffled() }
            return .decor(deck.removeFirst(), decorID)
        }

        for roll in shelfRolls {
            if Int.random(in: 0..<3) == 0, let decor = nextDecor() {
                result.append(decor)
            }
            result.append(.roll(roll))
        }
        if !shelfRolls.isEmpty, result.count == shelfRolls.count, let decor = nextDecor() {
            result.insert(decor, at: Int.random(in: 0...result.count))
        }

        let developedFrames = store.rolls.filter { $0.status == .developed }
            .reduce(0) { $0 + $1.frames.count }
        let radioSpot = [0, 2, 4][(developedFrames / 5) % 3]
        result.insert(.radio, at: min(radioSpot, result.count))

        slots = result
    }

    private func open(_ roll: Roll) {
        switch roll.status {
        case .developed:
            Haptics.detent()
            openRoll = roll
        case .atLab:
            Haptics.detent()
            store.developIfReady()
        case .loaded:
            break
        }
    }
}

/// One floor of the shelf carousel: three rows of shelving, its own plant
/// life, and its own resident — some floors are dog floors, some are cat
/// floors, some are lucky.
private struct ShelfFloorPage: View {
    @EnvironmentObject private var store: RollStore
    @ObservedObject private var household = PetHousehold.shared
    let index: Int
    let page: [ShelfSlot]
    let growth: Int
    let onOpenRoll: (Roll) -> Void
    let onZoomPhoto: (MagnetSelection) -> Void

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                ForEach(Array(stride(from: 0, to: page.count, by: 3)), id: \.self) { row in
                    HStack(alignment: .bottom, spacing: 18) {
                        ForEach(page[row..<min(row + 3, page.count)]) { slot in
                            slotView(slot)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 6)
                    WoodPlank()
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.top, 14)
            .parallax(8)

            // This floor's greenery
            if growth >= 2, index % 2 == 0 {
                GeometryReader { geo in
                    HangingPlant(stage: growth)
                        .position(x: geo.size.width * (index % 4 == 0 ? 0.88 : 0.12), y: 84)
                }
                .parallax(5)
                .allowsHitTesting(false)
            }

            // This floor's resident(s)
            floorPets
        }
    }

    @ViewBuilder
    private var floorPets: some View {
        let hasCat = household.catsEnabled && !household.ownedCats.isEmpty
        let hasDog = household.dogsEnabled && !household.ownedDogs.isEmpty
        switch index % 3 {
        case 0:
            if hasCat, let coat = stableCat {
                RoamingCat(coat: coat).parallax(15)
            }
        case 1:
            if hasDog, let breed = stableDog {
                RoamingDog(doorAngle: 0, breed: breed).parallax(15)
            }
        default:
            if hasCat, let coat = stableCat {
                RoamingCat(coat: coat).parallax(15)
            }
            if hasDog, let breed = stableDog {
                RoamingDog(doorAngle: 0, breed: breed).parallax(15)
            }
        }
    }

    // Stable per-floor picks so residents don't shapeshift mid-visit.
    private var stableCat: CatCoat? {
        let owned = household.ownedCats
        guard !owned.isEmpty else { return nil }
        return owned[index % owned.count]
    }

    private var stableDog: DogBreed? {
        let owned = household.ownedDogs
        guard !owned.isEmpty else { return nil }
        return owned[(index / 3 + index) % owned.count]
    }

    @ViewBuilder
    private func slotView(_ slot: ShelfSlot) -> some View {
        switch slot {
        case .roll(let roll):
            ShelfItemView(roll: roll)
                .onTapGesture { onOpenRoll(roll) }
        case .radio:
            RadioKnickknack()
        case .decor(let kind, _):
            switch kind {
            case .mugBlue: MugKnickknack()
            case .mugRust: MugKnickknack(tint: Color(red: 0.62, green: 0.42, blue: 0.34))
            case .jar: CookieJarKnickknack()
            case .books: BookStackKnickknack()
            }
        case .framed(let roll, let frame, _):
            FramedUserPhoto(roll: roll, frame: frame, maxSide: 68) {
                onZoomPhoto(MagnetSelection(roll: roll, frame: frame))
            }
        }
    }
}

/// Trailing vines from a hanging pot — appears as the studio matures.
private struct HangingPlant: View {
    let stage: Int

    var body: some View {
        VStack(spacing: -2) {
            Rectangle().fill(Color(white: 0.35)).frame(width: 1.2, height: 26)
            UnevenRoundedRectangle(topLeadingRadius: 3, bottomLeadingRadius: 9,
                                   bottomTrailingRadius: 9, topTrailingRadius: 3)
                .fill(LinearGradient(colors: [Color(red: 0.63, green: 0.36, blue: 0.24),
                                              Color(red: 0.48, green: 0.26, blue: 0.17)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: 36, height: 22)
            ZStack {
                vine(x: -12, length: 30 + CGFloat(stage) * 9, sway: -10)
                vine(x: 0, length: 44 + CGFloat(stage) * 11, sway: 4)
                vine(x: 12, length: 34 + CGFloat(stage) * 8, sway: 12)
            }
            .frame(height: 40 + CGFloat(stage) * 11, alignment: .top)
        }
        .shadow(color: .black.opacity(0.4), radius: 3, y: 2)
    }

    private func vine(x: CGFloat, length: CGFloat, sway: Double) -> some View {
        VStack(spacing: -3) {
            ForEach(0..<Int(length / 9), id: \.self) { i in
                Ellipse()
                    .fill(Color(red: 0.22, green: 0.36 - Double(i) * 0.01, blue: 0.20))
                    .frame(width: 8, height: 11)
                    .rotationEffect(.degrees(Double(i % 2 == 0 ? 16 : -16)))
            }
        }
        .rotationEffect(.degrees(sway), anchor: .top)
        .offset(x: x)
    }
}

private enum DecorKind: CaseIterable {
    case mugBlue, mugRust, jar, books
}

private enum ShelfSlot: Identifiable {
    case roll(Roll)
    case decor(DecorKind, Int)
    case framed(Roll, Frame, Int)
    case radio

    var id: String {
        switch self {
        case .roll(let roll): return "roll-\(roll.id)"
        case .decor(let kind, let n): return "decor-\(kind)-\(n)"
        case .framed(_, let frame, let n): return "framed-\(frame.id)-\(n)"
        case .radio: return "radio"
        }
    }
}

private struct WoodPlank: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 3)
            .fill(LinearGradient(colors: [Color(red: 0.42, green: 0.29, blue: 0.16),
                                          Color(red: 0.30, green: 0.20, blue: 0.11)],
                                 startPoint: .top, endPoint: .bottom))
            .frame(height: 12)
            .overlay(alignment: .top) {
                Rectangle().fill(.white.opacity(0.15)).frame(height: 1.5)
            }
            .padding(.bottom, 26)
    }
}

/// One roll sitting on the shelf: a photo box, an envelope, or a bath tray.
private struct ShelfItemView: View {
    @EnvironmentObject private var store: RollStore
    let roll: Roll

    var body: some View {
        switch roll.status {
        case .developed: photoBox
        case .atLab(let ready): envelope(ready: ready)
        case .loaded: EmptyView()
        }
    }

    private var photoBox: some View {
        ZStack(alignment: .topLeading) {
            // Lit lid top and shaded right side make it a box on a shelf
            BoxTopFace(w: 96, h: 70, d: 7)
                .fill(LinearGradient(colors: [Color(red: 0.93, green: 0.89, blue: 0.78),
                                              Color(red: 0.80, green: 0.75, blue: 0.62)],
                                     startPoint: .top, endPoint: .bottom))
            BoxSideFace(w: 96, h: 63, d: 7)
                .fill(Color(red: 0.58, green: 0.52, blue: 0.41))

            VStack(spacing: 0) {
                RoundedRectangle(cornerRadius: 3)
                    .fill(LinearGradient(colors: [Color(red: 0.85, green: 0.79, blue: 0.66),
                                                  Color(red: 0.72, green: 0.66, blue: 0.53)],
                                         startPoint: .top, endPoint: .bottom))
                    .frame(width: 96, height: 18)
                    .shadow(color: .black.opacity(0.3), radius: 1, y: 1)
                RoundedRectangle(cornerRadius: 3)
                    .fill(Color(red: 0.78, green: 0.72, blue: 0.59))
                    .frame(width: 90, height: 52)
                    .overlay {
                        Text("\(roll.stock.name)\n\(roll.loadedAt.formatted(.dateTime.month(.abbreviated).day())) · \(roll.shotsUsed)")
                            .font(.custom("Noteworthy-Bold", size: 11))
                            .multilineTextAlignment(.center)
                            .foregroundStyle(Color(red: 0.25, green: 0.18, blue: 0.12))
                            .rotationEffect(.degrees(-2))
                    }
            }
            .offset(y: 7)
        }
        .frame(width: 103, height: 77)
        .shadow(color: .black.opacity(0.45), radius: 4, y: 3)
    }

    private func envelope(ready: Date) -> some View {
        VStack(spacing: 5) {
            ZStack {
                RoundedRectangle(cornerRadius: 3)
                    .fill(Color(red: 0.87, green: 0.82, blue: 0.72))
                    .frame(width: 96, height: 62)
                Path { p in
                    p.move(to: .init(x: 0, y: 0))
                    p.addLine(to: .init(x: 48, y: 26))
                    p.addLine(to: .init(x: 96, y: 0))
                }
                .stroke(Color.black.opacity(0.2), lineWidth: 1)
                .frame(width: 96, height: 62)

                if store.developingRollIDs.contains(roll.id) {
                    Text("IN THE BATH…")
                        .font(Theme.edge(9))
                        .foregroundStyle(Theme.stopBath)
                        .offset(y: 14)
                } else if Date() >= ready {
                    Text("READY!")
                        .font(Theme.edge(10))
                        .foregroundStyle(Theme.stopBath)
                        .rotationEffect(.degrees(-8))
                        .offset(y: 12)
                } else {
                    Text(ready.formatted(.dateTime.weekday(.abbreviated).hour().minute()))
                        .font(Theme.edge(9))
                        .foregroundStyle(Color(red: 0.4, green: 0.33, blue: 0.24))
                        .offset(y: 14)
                }
            }
            Text(roll.stock.name)
                .font(.custom("Noteworthy-Bold", size: 11))
                .foregroundStyle(Theme.silver)
        }
        .shadow(color: .black.opacity(0.45), radius: 4, y: 3)
    }
}
