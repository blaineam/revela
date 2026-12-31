import MillerSuite
import SwiftUI

/// The kitchen: the fridge holds fresh film, and the shelf above it holds
/// everything you've shot. Swipe (or tap the hints) to move between them.
struct KitchenView: View {
    @EnvironmentObject private var store: RollStore
    @ObservedObject private var pickup = PickupRouter.shared
    @Environment(\.dismiss) private var dismissSelf

    enum Floor { case fridge, shelf }
    @State private var floor: Floor = .fridge

    private var initialFloor: Floor {
        #if DEBUG
        if let route = ScreenshotStage.route, route == "shelf" || route == "stack" {
            return .shelf
        }
        #endif
        return .fridge
    }
    @State private var dragOffset: CGFloat = 0
    @State private var showPlans = false

    /// A film, a tool, a plan, or the camera itself from when it cost money.
    /// Until the App Store has answered this counts as yes, like the gate does.
    private var hasBoughtSomething: Bool {
        let access = RevelaGate.shared.access
        return access.coversEverything || !access.purchases.isEmpty || SuiteMembership.shared.owned
    }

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
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("studio.root")
        .accessibilityValue(floor == .fridge ? "fridge" : "shelf")
        .onAppear { floor = initialFloor }
        .overlay(alignment: .topTrailing) {
            // Film's loaded — the camera is one tap away. It hangs on the
            // RIGHT: the top-left corner is spoken for by the lab's neon
            // ("The Lab" script + arrow), and a capsule sitting on top of
            // the signage was covering all but its first letter.
            VStack(alignment: .trailing, spacing: 10) {
                if store.currentRoll != nil {
                    Button {
                        Haptics.detent()
                        dismissSelf()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "camera.fill")
                            Text("CAMERA")
                                .font(Theme.edge(10))
                        }
                        .foregroundStyle(Theme.darkroom)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Theme.amber, in: Capsule())
                        .shadow(color: .black.opacity(0.4), radius: 4, y: 2)
                    }
                    .accessibilityIdentifier("studio.cameraButton")
                }
                // Films, the darkroom and plans: bright until something is owned, then a quiet icon.
                SuitePlansButton(owned: hasBoughtSomething, colors: [Theme.stopBath, Color(red: 0.83, green: 0.12, blue: 0.24)]) {
                    showPlans = true
                }
            }
            .padding(.trailing, 16)
            .clearOfStatusColumn()
            .padding(.top, 54)
        }
        .sheet(isPresented: $showPlans) { RevelaPlansView() }
        .overlay {
            if let selection = PickupRouter.shared.selection {
                PrintPickupOverlay(selection: selection)
            }
        }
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

/// The one source of truth for where the floor line is. Everything that
/// stands in the room (fridge, plants) rests at `standingBottom`, derived
/// from the same fraction RoomBackground paints the floor with, so objects
/// sit on the floor at any canvas size or aspect.
enum RoomFloor {
    /// Floor line as a fraction of the (full-height) canvas.
    static let fraction: CGFloat = 0.78
    /// Furniture feet sink a touch past the line (it stands on boards, not the seam).
    static let footSink: CGFloat = 6
    /// Space reserved at the top for the SWIPE UP hint.
    static let hintClearance: CGFloat = 150

    static func floorTop(canvasHeight: CGFloat) -> CGFloat { canvasHeight * fraction }
    static func standingBottom(canvasHeight: CGFloat) -> CGFloat {
        floorTop(canvasHeight: canvasHeight) + footSink
    }
}

/// Warm plaster wall, baseboard, and worn wood floor — somebody lives here.
private struct RoomBackground: View {
    var lampGlow: Bool = true
    var corridor: Bool = false

    var body: some View {
        GeometryReader { geo in
            let floorTop = RoomFloor.floorTop(canvasHeight: geo.size.height)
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

                if corridor {
                    // A hallway, not a wall: side walls turn toward you and
                    // a ceiling band closes the top.
                    HStack {
                        LinearGradient(colors: [.black.opacity(0.5), .clear],
                                       startPoint: .leading, endPoint: .trailing)
                            .frame(width: geo.size.width * 0.09)
                        Spacer()
                        LinearGradient(colors: [.clear, .black.opacity(0.5)],
                                       startPoint: .leading, endPoint: .trailing)
                            .frame(width: geo.size.width * 0.09)
                    }
                    .frame(height: floorTop)
                    LinearGradient(colors: [Color(red: 0.10, green: 0.08, blue: 0.06),
                                            .clear],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(height: geo.size.height * 0.07)
                }

                // Room vignette: corners fall away
                RadialGradient(colors: [.clear, .black.opacity(0.42)],
                               center: .init(x: 0.5, y: 0.45),
                               startRadius: geo.size.width * 0.42,
                               endRadius: geo.size.width * 1.05)
            }
        }
        .ignoresSafeArea()
        // Paged TabViews hand pages a safe-area-wide frame; overscan so the
        // wall/floor reach the glass past the Duo's status column.
        .bleedSideInsets()
    }
}

/// A bobbing, tappable hint between floors.
private struct FloorHint: View {
    let label: String
    let up: Bool
    var identifier = ""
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
        .accessibilityIdentifier(identifier)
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
    @State private var wallPhoto2: (roll: Roll, frame: Frame)?
    @State private var showCalendar = false
    @State private var magnetSpots: [CGSize] = []
    @State private var magnetAngles: [Double] = []
    @State private var magnetsFallen = false   // spilled on the floor?
    @State private var flyingBack = false

    @ObservedObject private var household = PetHousehold.shared
    @State private var activeDog: DogBreed?
    @State private var showManual = false
    @State private var offer: RevelaOffer?
    @ObservedObject private var ledger = Ledger.shared
    private let gate = RevelaGate.shared

    private var developedRolls: Int {
        store.rolls.filter { $0.status == .developed }.count
    }

    /// Anything waiting or collected upstairs?
    private var hasShelfItems: Bool {
        store.rolls.contains { $0.status != .loaded }
    }

    /// The studio grows with every roll you develop, up to a point.
    private var growthStage: Int {
        min(4, developedRolls)
    }

    private var doorOpen: Bool { doorAngle < -90 }

    /// The darkroom is EARNED: its door opens once enough rolls have come
    /// home. Someone in a hurry can open it from the film counter.
    private var labUnlocked: Bool {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-showLabHall")
            || ProcessInfo.processInfo.arguments.contains("-labUnlocked") { return true }
        #endif
        return gate.darkroomOpen
    }

    @State private var hallIndex = 1   // 0 = the lab end, 1 = the fridge

    /// The ledger never forgets, so it only hears about an open darkroom
    /// once the App Store has said it really is.
    private func noteDarkroom() {
        if labUnlocked, gate.hasAnswer { Ledger.shared.record(.darkroomFound) }
    }

    var body: some View {
        TabView(selection: $hallIndex) {
            Group {
                if labUnlocked { labEnd } else { lockedLabEnd }
            }
            .tag(0)
            fridgeEnd.tag(1)
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .ignoresSafeArea()
        .onChange(of: labUnlocked) { _, _ in noteDarkroom() }
        .onChange(of: gate.hasAnswer) { _, _ in noteDarkroom() }
        .onChange(of: max(developedRolls, ledger.stats[.rollsDeveloped])) { _, _ in
            gate.countRolls(onShelf: developedRolls)
        }
        .onAppear {
            gate.countRolls(onShelf: developedRolls)
            noteDarkroom()
        }
        // Buying the darkroom here also hands over what was waiting outside it.
        .sheet(item: $offer, onDismiss: { LabRouter.shared.drainSharedInbox() }) {
            RevelaOfferSheet(offer: $0)
        }
        .onChange(of: store.rolls.reduce(0) { $0 + $1.frames.count }) { _, _ in
            // A deleted photo must not leave an empty frame or magnet —
            // re-deal just the stale slots with surviving photos.
            refreshFridgeIfStale()
        }
        .onChange(of: doorAngle) { _, angle in
            // Photos climbing home abort if the door starts moving — back
            // to the floor, and they'll try again once it's shut.
            if angle < -8, flyingBack {
                flyingBack = false
                // Caught mid-climb — drop back to the floor and retry later.
                magnetsFallen = true
                scheduleMagnetRecovery(after: 4)
            }
        }
        #if DEBUG
        .onAppear {
            if ProcessInfo.processInfo.arguments.contains("-showLabHall") {
                hallIndex = 0
            }
        }
        #endif
    }

    /// The end of the hall with the darkroom door — nothing else near it.
    private var labEnd: some View {
        GeometryReader { geo in
            let floorTop = RoomFloor.floorTop(canvasHeight: geo.size.height)
            let doorScale = min(1.9, geo.size.height / 480)
            let doorHeight = 300.0 * doorScale
            ZStack {
                RoomBackground(lampGlow: false)
                RadialGradient(colors: [Color(red: 0.8, green: 0.12, blue: 0.08).opacity(0.22), .clear],
                               center: .init(x: 0.58, y: 0.45), startRadius: 30, endRadius: 460)
                    .ignoresSafeArea()
                // The door stands ON the floor line, like a door does.
                LabDoor()
                    .scaleEffect(doorScale)
                    .position(x: geo.size.width / 2,
                              y: floorTop - doorHeight / 2 + 4)
                // The neon script belongs over the doorway itself
                NeonLabSign(pointsLeft: false) {}
                    .allowsHitTesting(false)
                    .position(x: geo.size.width / 2,
                              y: floorTop - doorHeight - 34)
                Text("swipe back for the fridge  ▸")
                    .font(Theme.edge(10))
                    .foregroundStyle(Theme.silver.opacity(0.6))
                    .position(x: geo.size.width / 2, y: floorTop + (geo.size.height - floorTop) * 0.55)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("studio.labEnd")
    }

    /// The same end of the hall before the darkroom opens: the door shut, the
    /// sign dark, and how many rolls are still to come.
    private var lockedLabEnd: some View {
        GeometryReader { geo in
            let floorTop = RoomFloor.floorTop(canvasHeight: geo.size.height)
            let doorScale = min(1.6, geo.size.height / 560)
            let doorHeight = 300.0 * doorScale
            ZStack {
                RoomBackground(lampGlow: false)
                LockedLabDoor()
                    .scaleEffect(doorScale)
                    .position(x: geo.size.width / 2, y: floorTop - doorHeight / 2 + 4)
                NeonLabSign(pointsLeft: false, lit: false) {}
                    .allowsHitTesting(false)
                    .position(x: geo.size.width / 2, y: floorTop - doorHeight - 34)
                VStack(spacing: 12) {
                    DarkroomProgress(rollsHome: gate.rollsHome)
                        .frame(maxWidth: 230)
                    Text("Rolls to go: \(RevelaAccess.rollsLeft(rollsHome: gate.rollsHome)). Then this door opens by itself.")
                        .font(Theme.edge(12))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(Theme.silver)
                        .accessibilityIdentifier("lab.locked.left")
                    Button {
                        Haptics.detent()
                        offer = .darkroom
                    } label: {
                        Text("Open it now")
                            .font(Theme.display(15))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 24)
                            .padding(.vertical, 12)
                            .background(Color(red: 0.76, green: 0.17, blue: 0.13), in: Capsule())
                    }
                    .accessibilityIdentifier("lab.locked.open")
                }
                .padding(.horizontal, 28)
                .position(x: geo.size.width / 2, y: floorTop + (geo.size.height - floorTop) * 0.5)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("studio.labEnd.locked")
    }

    private var fridgeEnd: some View {
        ZStack {
            RoomBackground()

            // The red glow bleeding in from the lab end of the hall — on the
            // wall, BEHIND the fridge, so the open door swings over it.
            if labUnlocked {
                HStack {
                    LinearGradient(colors: [Color(red: 0.85, green: 0.15, blue: 0.10).opacity(0.5), .clear],
                                   startPoint: .leading, endPoint: .trailing)
                        .frame(width: 26)
                        .ignoresSafeArea()
                    Spacer()
                }
                .allowsHitTesting(false)
            }

            // Wall furniture, drifting a touch slower than the fridge.
            // The top-left corner is RESERVED for the lab's neon — no
            // knick-knack ever hangs there. On tall screens (iPad) the
            // whole band hangs relative to the FRIDGE, not the ceiling,
            // so the wall never reads as an empty void.
            GeometryReader { geo in
                let plan = WallDecorLayout(canvas: CGSize(
                    width: geo.size.width,
                    height: geo.size.height + geo.safeAreaInsets.top + geo.safeAreaInsets.bottom))
                let dy = -geo.safeAreaInsets.top   // full-canvas Y to wall-frame Y
                let clockPt = plan.wallPoint(.clock, dy: dy)
                let calendarPt = plan.wallPoint(.calendar, dy: dy)
                let photoAPt = plan.wallPoint(.photoA, dy: dy)
                let photoBPt = plan.wallPoint(.photoB, dy: dy)
                // The neon rides the same line as the SWIPE UP hint —
                // both are wayfinding, and up there no knick-knack
                // (floored at 164) can ever cover it. Dark until the
                // darkroom opens.
                NeonLabSign(pointsLeft: true, lit: labUnlocked) {
                    withAnimation(.spring(duration: 0.6)) { hallIndex = 0 }
                }
                .accessibilityIdentifier("studio.labSign")
                .accessibilityValue(labUnlocked ? "open" : "locked")
                .scaleEffect(0.82)
                .position(x: geo.size.width * 0.13, y: 80)
                WallClock()
                    .scaleEffect(plan.scale)
                    .position(clockPt)
                CalendarPad()
                    .onTapGesture {
                        Haptics.detent()
                        SoundEngine.shared.play(.photoFlip, volume: 0.4)
                        showCalendar = true
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Calendar")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityIdentifier("fridge.calendarPad")
                    .scaleEffect(plan.scale)
                    .position(calendarPt)
                Group {
                    if let wallShot = wallPhoto {
                        FramedUserPhoto(roll: wallShot.roll, frame: wallShot.frame, maxSide: 66) {
                            PickupRouter.shared.selection = MagnetSelection(
                                roll: wallShot.roll, frame: wallShot.frame, framed: true)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Framed photo")
                        .accessibilityAddTraits(.isButton)
                        .accessibilityIdentifier("fridge.wallPhoto.0")
                    } else {
                        FramedMiniPrint()
                    }
                }
                .scaleEffect(plan.scale)
                .position(photoAPt)
                if let second = wallPhoto2 {
                    FramedUserPhoto(roll: second.roll, frame: second.frame, maxSide: 52) {
                        PickupRouter.shared.selection = MagnetSelection(
                            roll: second.roll, frame: second.frame, framed: true)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Framed photo")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityIdentifier("fridge.wallPhoto.1")
                    .rotationEffect(.degrees(-2))
                    .scaleEffect(plan.scale)
                    .position(photoBPt)
                }
            }
            .parallax(4)

            // The floor layer for spilled photos — only present once fallen,
            // beneath the dog who steps over the mess.
            magnetLayer

            VStack(spacing: 12) {
                if hasShelfItems {
                    FloorHint(label: "SWIPE UP · THE SHELF", up: true, identifier: "studio.hint.shelf",
                              action: onNavigateUp)
                        .padding(.top, 62)
                } else {
                    Color.clear.frame(height: 30).padding(.top, 62)
                }

                Spacer(minLength: 8)
            }

            // Standing furniture: the fridge and both plants rest ON the
            // floor line, whatever the canvas. This layer shares the room's
            // full-height frame (vertical safe area ignored, exactly like
            // RoomBackground), so floorTop is the same Y the floor is drawn at.
            GeometryReader { geo in
                let plan = WallDecorLayout(canvas: geo.size)
                let bottomY = plan.fridgeBottom
                HStack(alignment: .bottom, spacing: 12) {
                    FloraColumn(stage: growthStage, leading: true)
                        .parallax(13)
                    FridgeBody(doorAngle: $doorAngle, selected: $selected,
                               magnets: magnets, magnetSpots: magnetSpots,
                               magnetAngles: magnetAngles,
                               magnetsFallen: magnetsFallen,
                               onManual: { showManual = true },
                               onMagnetsFall: { fallMagnets() })
                        .zIndex(2)   // the door always swings over the LEFT flora
                    .parallax(9)
                    FloraColumn(stage: growthStage, leading: false)
                        // Nudged toward the viewer's right so it never hides
                        // under the fridge; clipping at the screen edge is
                        // fine — plants live at the edges of rooms.
                        .offset(x: 18)
                        .parallax(13)
                }
                .padding(.horizontal, 12)
                // The fridge stands back at the wall line; the dog's lane is
                // the foreground strip below, clear of the door's swing.
                .frame(width: geo.size.width, alignment: .center)
                .frame(height: max(0, bottomY - plan.topClearance), alignment: .bottom)
                .padding(.top, plan.topClearance)
            }
            .ignoresSafeArea(edges: .vertical)

            // Whoever's turn it is to be underfoot today: on the floor IN
            // FRONT of the fridge, its door and the plants (drawn after
            // them), feet below the fridge's floor-contact line. He waits
            // out an open door's swing instead of walking through it.
            if let activeDog {
                GeometryReader { geo in
                    let plan = WallDecorLayout(canvas: geo.size)
                    let base = plan.fridgeBottom
                    let feetY = base + max(30, (geo.size.height - base) * 0.4)
                    RoamingDog(doorAngle: doorAngle, breed: activeDog,
                               anchorY: feetY - 28,
                               avoidZone: DogLane.blockedZone(fridgeMinX: plan.fridgeMinX,
                                                              fridgeMaxX: plan.fridgeMaxX))
                        .frame(width: geo.size.width, height: geo.size.height)
                }
                .ignoresSafeArea(edges: .vertical)
                .parallax(15)
            }

        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("studio.fridgeEnd")
        .sheet(isPresented: $showCalendar) { MonthCalendarView().environmentObject(store) }
        .onAppear {
            household.syncWithProgress(developedRolls: developedRolls)
            activeDog = household.pickDog()
            dealMagnets()
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-showCalendar") {
                showCalendar = true
            }
            if ProcessInfo.processInfo.arguments.contains("-openFridge")
                || ScreenshotStage.route == "fridge" {
                doorAngle = -104
            }
            #endif
        }
        .onChange(of: household.dogsEnabled) { _, _ in
            activeDog = household.pickDog()
        }
        .sheet(isPresented: $showManual) { ManualView().environmentObject(store) }
        .sheet(item: $selected) { stock in
            FridgeBoxSheet(stock: stock)
                .environmentObject(store)
                .presentationDetents([.large])
        }
    }

    /// The spilled photos, note, and polaroid on the FLOOR — this layer only
    /// exists once they've fallen. While pinned, they live on the door face
    /// (FridgeBody) so they ride the swing with no handoff jump. The drop and
    /// the fly-back are a transition, so nothing ever teleports.
    private var magnetLayer: some View {
        GeometryReader { geo in
            // ALWAYS mounted (when there are photos) so offset + opacity can
            // tween. Parked invisibly up at the door until they spill; the
            // `.animation(value:)` guarantees the move animates instead of
            // snapping — a mount-then-set gets batched and teleports.
            Group {
                if magnets.isEmpty {
                    PolaroidMagnet()
                        .rotationEffect(.degrees(28))
                        .rotation3DEffect(.degrees(62), axis: (x: 1, y: 0, z: 0),
                                          perspective: 0.55)
                        .position(x: geo.size.width * 0.36, y: geo.size.height * 0.85)
                }
                ForEach(Array(magnets.enumerated()), id: \.element.frame.id) { i, item in
                    MagnetPhoto(roll: item.roll, frame: item.frame)
                        .rotationEffect(.degrees([24.0, -38, 51, -19][i % 4]))
                        .rotation3DEffect(.degrees(62), axis: (x: 1, y: 0, z: 0),
                                          perspective: 0.55)
                        .position(x: geo.size.width * (0.30 + 0.14 * CGFloat(i)),
                                  y: geo.size.height * 0.845 + CGFloat(i % 3) * 8)
                        .onTapGesture {
                            SoundEngine.shared.play(.photoFlip, volume: 0.6)
                            Haptics.detent()
                            PickupRouter.shared.selection = MagnetSelection(roll: item.roll, frame: item.frame)
                        }
                }
                FridgeNote()
                    .rotationEffect(.degrees(-31))
                    .rotation3DEffect(.degrees(62), axis: (x: 1, y: 0, z: 0),
                                      perspective: 0.55)
                    .position(x: geo.size.width * 0.62, y: geo.size.height * 0.875)
            }
            .offset(y: magnetsFallen ? 0 : -geo.size.height * 0.42)
            .opacity(magnetsFallen ? 1 : 0)
            .allowsHitTesting(magnetsFallen)
            .animation(.spring(duration: 0.6, bounce: 0.24), value: magnetsFallen)
        }
    }

    /// Everything drops; recovery keeps RETRYING until the photos actually
    /// make it home to a closed door. The layer's own `.animation(value:)`
    /// tweens the offset/opacity — no juggling here.
    private func fallMagnets() {
        magnetsFallen = true
        scheduleMagnetRecovery(after: 6)
    }

    private func scheduleMagnetRecovery(after delay: TimeInterval) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            guard magnetsFallen else { return }
            if doorOpen {
                scheduleMagnetRecovery(after: 2.5)
                return
            }
            flyingBack = true
            magnetsFallen = false      // flies back up to the door
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) {
                flyingBack = false
            }
        }
    }

    /// Replace only the fridge/wall slots whose photo was just deleted, so a
    /// removed print immediately makes way for a surviving one instead of
    /// leaving a blank frame.
    private func refreshFridgeIfStale() {
        let existing = Set(store.rolls.flatMap { $0.frames.map { $0.id } })
        func isAlive(_ sel: (roll: Roll, frame: Frame)?) -> Bool {
            guard let sel else { return true }
            return existing.contains(sel.frame.id)
        }
        let staleMagnet = magnets.contains { !existing.contains($0.frame.id) }
        guard staleMagnet || !isAlive(wallPhoto) || !isAlive(wallPhoto2) else { return }

        var shown = Set(magnets.map { $0.frame.id })
        if let w = wallPhoto { shown.insert(w.frame.id) }
        if let w2 = wallPhoto2 { shown.insert(w2.frame.id) }
        var pool = store.fridgeWorthyFrames.filter { !shown.contains($0.frame.id) }.shuffled()
        func next() -> (roll: Roll, frame: Frame)? { pool.isEmpty ? nil : pool.removeFirst() }

        withAnimation(.easeInOut(duration: 0.3)) {
            magnets = magnets.compactMap { existing.contains($0.frame.id) ? $0 : next() }
            if !isAlive(wallPhoto) { wallPhoto = next() }
            if !isAlive(wallPhoto2) { wallPhoto2 = next() }
        }
    }

    /// 1–3 of the user's own developed frames, re-dealt every visit — plus
    /// one for the frame on the wall.
    private func dealMagnets() {
        let pool = store.fridgeWorthyFrames.shuffled()
        magnets = Array(pool.prefix(min(pool.count, 4)))
        wallPhoto = pool.dropFirst(4).first ?? pool.last
        wallPhoto2 = pool.dropFirst(5).first
        // Fresh pinning every visit: pick distinct zones, then wobble them
        // All in the door's lower two-thirds — the chrome trim sits at
        // -0.285h and the REVELA badge above it, so nothing pins higher
        // than -0.04h or it would cover the nameplate.
        magnetSpots = [
            CGSize(width: -0.22, height: 0.02), CGSize(width: 0.16, height: -0.03),
            CGSize(width: -0.12, height: 0.22), CGSize(width: 0.13, height: 0.12),
            CGSize(width: -0.04, height: 0.06), CGSize(width: 0.03, height: 0.28),
        ].shuffled().prefix(4).map {
            CGSize(width: $0.width + CGFloat.random(in: -0.03...0.03),
                   height: max(-0.04, $0.height + CGFloat.random(in: -0.03...0.03)))
        }
        magnetAngles = (0..<4).map { _ in Double.random(in: -8...8) }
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

/// The neon script on the wall: tap it and the hall carries you to the lab.
private struct NeonLabSign: View {
    var pointsLeft = true
    var lit = true
    let action: () -> Void
    @State private var flicker = false
    private let red = Color(red: 1.0, green: 0.36, blue: 0.28)
    private let dark = Color(red: 0.50, green: 0.36, blue: 0.33)

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if pointsLeft {
                    Image(systemName: "arrow.left")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle((lit ? red : dark).opacity(0.8))
                }
                Text("The Lab")
                    .font(.custom("SnellRoundhand-Bold", size: 24))
                    .foregroundStyle(lit ? red : dark)
            }
            .shadow(color: Color(red: 1, green: 0.2, blue: 0.1).opacity(lit ? (flicker ? 0.95 : 0.5) : 0), radius: 8)
            .shadow(color: Color(red: 1, green: 0.2, blue: 0.1).opacity(lit ? 0.4 : 0), radius: 16)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 1.7).repeatForever(autoreverses: true)) {
                flicker = true
            }
        }
        .accessibilityLabel("The Lab — this way")
    }
}

/// The darkroom door itself: tap it and you walk through — the doorway
/// swells, the light dies, and the lab receives you.
struct LabDoor: View {
    @State private var flicker = false
    @State private var entering = false
    /// The door's swing: ajar at rest, thrown wide as you walk in.
    @State private var swing: Double = -26
    @State private var zoomed = false

    var body: some View {
        ZStack {
            ZStack(alignment: .leading) {
                // Door frame around a dark doorway
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color(red: 0.30, green: 0.20, blue: 0.13))
                    .frame(width: 128, height: 300)
                // The room behind the door is BATHED in safelight — an ajar
                // darkroom shows red, not blackness.
                RoundedRectangle(cornerRadius: 3)
                    .fill(LinearGradient(colors: [Color(red: 0.42, green: 0.08, blue: 0.05),
                                                  Color(red: 0.72, green: 0.14, blue: 0.08)],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: 116, height: 288)
                    .offset(x: 6)
                // The brightest spill hugs the opening itself
                LinearGradient(colors: [.clear,
                                        Color(red: 1.0, green: 0.30, blue: 0.16).opacity(0.95)],
                               startPoint: .leading, endPoint: .trailing)
                    .frame(width: 52, height: 280)
                    .offset(x: 68)
                    .blur(radius: 6)
                // The door itself, hinged on the LEFT, swung inward a crack —
                // so the gap (and the light) live on the right.
                RoundedRectangle(cornerRadius: 3)
                    .fill(LinearGradient(colors: [Color(red: 0.32, green: 0.19, blue: 0.13),
                                                  Color(red: 0.22, green: 0.12, blue: 0.09)],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: 104, height: 284)
                    .overlay(alignment: .trailing) {
                        Circle().fill(Color(red: 0.75, green: 0.63, blue: 0.42))
                            .frame(width: 9, height: 9)
                            .padding(.trailing, 9)
                    }
                    .overlay {
                        // Two recessed panels, like a real interior door
                        VStack(spacing: 12) {
                            RoundedRectangle(cornerRadius: 2)
                                .strokeBorder(.black.opacity(0.25), lineWidth: 1.5)
                                .frame(height: 108)
                            RoundedRectangle(cornerRadius: 2)
                                .strokeBorder(.black.opacity(0.25), lineWidth: 1.5)
                                .frame(height: 108)
                        }
                        .padding(.horizontal, 14)
                    }
                    .rotation3DEffect(.degrees(swing), axis: (x: 0, y: 1, z: 0),
                                      anchor: .leading, perspective: 0.35)
                    .offset(x: 7)
            }
            .shadow(color: .black.opacity(0.5), radius: 7, x: -3, y: 5)

            // Walking through: black swallows the room
            Color.black
                .ignoresSafeArea()
                .opacity(zoomed ? 1 : 0)
                .allowsHitTesting(false)
        }
        .scaleEffect(zoomed ? 3.6 : 1)
        .onTapGesture {
            guard !entering else { return }
            entering = true
            Haptics.advance()
            // First the door swings wide…
            SoundEngine.shared.play(.fridgeOpen, volume: 0.5)
            withAnimation(.easeOut(duration: 0.5)) { swing = -88 }
            // …then you step through the doorway into the red.
            DispatchQueue.main.asyncAfter(deadline: .now() + Choreo.t(0.45)) {
                withAnimation(.easeIn(duration: 0.55)) { zoomed = true }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + Choreo.t(1.0)) {
                LabRouter.shared.walkIn()
                DispatchQueue.main.asyncAfter(deadline: .now() + Choreo.t(0.6)) {
                    entering = false
                    zoomed = false
                    swing = -26
                }
            }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 1.7).repeatForever(autoreverses: true)) {
                flicker = true
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("The Lab — enter the darkroom")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("lab.door")
    }
}

/// The same door, shut: no light under it, and a lock on the handle.
private struct LockedLabDoor: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 4)
                .fill(Color(red: 0.30, green: 0.20, blue: 0.13))
                .frame(width: 128, height: 300)
            RoundedRectangle(cornerRadius: 3)
                .fill(LinearGradient(colors: [Color(red: 0.30, green: 0.18, blue: 0.13),
                                              Color(red: 0.21, green: 0.12, blue: 0.09)],
                                     startPoint: .leading, endPoint: .trailing))
                .frame(width: 114, height: 288)
                .overlay {
                    VStack(spacing: 12) {
                        ForEach(0..<2, id: \.self) { _ in
                            RoundedRectangle(cornerRadius: 2)
                                .strokeBorder(.black.opacity(0.28), lineWidth: 1.5)
                                .frame(height: 112)
                        }
                    }
                    .padding(.horizontal, 15)
                }
                .overlay(alignment: .trailing) {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Color(red: 0.75, green: 0.63, blue: 0.42))
                        .padding(.trailing, 9)
                }
        }
        .shadow(color: .black.opacity(0.5), radius: 7, x: -3, y: 5)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("The darkroom, locked"))
        .accessibilityIdentifier("lab.door.locked")
    }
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

/// The greenery flanking the fridge: a pot at the base with a vine that
/// climbs the fridge's side, higher with every developed roll.
private struct FloraColumn: View {
    let stage: Int
    let leading: Bool

    var body: some View {
        if leading || stage >= 2 {
            ZStack(alignment: .bottom) {
                if stage >= 1 {
                    // The vine grows out of the pot: it starts at the rim
                    // and leans AWAY from the fridge so the door stays clear.
                    ClimbingVine(height: min(110 + CGFloat(stage) * 64, 350),
                                 leaning: leading ? -1 : 1)
                        .offset(x: leading ? -10 : 10, y: -30)
                }
                PottedPlant(stage: min(stage, 2))
            }
        } else {
            Color.clear.frame(width: 46, height: 10)
        }
    }
}

/// A vine climbing up alongside the fridge.
private struct ClimbingVine: View {
    let height: CGFloat
    let leaning: CGFloat   // 1 = climbs up the right side of its pot

    var body: some View {
        ZStack(alignment: .bottom) {
            // Stem
            Capsule()
                .fill(Color(red: 0.20, green: 0.32, blue: 0.17))
                .frame(width: 3, height: height)
            // Leaves alternating up the stem, finishing in a leaf tip
            ForEach(0..<Int(height / 26), id: \.self) { i in
                Ellipse()
                    .fill(LinearGradient(colors: [Color(red: 0.26, green: 0.42, blue: 0.22),
                                                  Color(red: 0.15, green: 0.27, blue: 0.13)],
                                         startPoint: .top, endPoint: .bottom))
                    .frame(width: 15, height: 21)
                    .rotationEffect(.degrees(Double(i % 2 == 0 ? 46 : -46) * leaning))
                    .offset(x: CGFloat(i % 2 == 0 ? 9 : -9) * leaning,
                            y: -CGFloat(i) * 24 - 12)
            }
            // Terminal leaf grows FROM the stem tip
            Ellipse()
                .fill(LinearGradient(colors: [Color(red: 0.30, green: 0.46, blue: 0.25),
                                              Color(red: 0.17, green: 0.30, blue: 0.15)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: 14, height: 19)
                .offset(y: -height + 6)
        }
        .ruffleable()
        .shadow(color: .black.opacity(0.35), radius: 3, y: 2)
    }
}

struct MagnetSelection: Identifiable {
    let roll: Roll
    let frame: Frame
    var framed: Bool = false
    var id: UUID { frame.id }
}

private struct FridgeBody: View {
    @EnvironmentObject private var store: RollStore
    @Binding var doorAngle: Double
    @Binding var selected: FilmStock?
    let magnets: [(roll: Roll, frame: Frame)]
    var magnetSpots: [CGSize] = []
    var magnetAngles: [Double] = []
    var magnetsFallen = false
    var onManual: () -> Void = {}
    var onMagnetsFall: () -> Void = {}
    @State private var toggleTimes: [Date] = []
    private let gate = RevelaGate.shared
    private let shop = RevelaShop.shared

    @State private var dragging = false
    @State private var sealPopped = false

    private let mint = Color(red: 0.72, green: 0.82, blue: 0.76)
    private let mintDark = Color(red: 0.55, green: 0.67, blue: 0.60)
    private var doorOpen: Bool { doorAngle < -90 }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                cabinetDepth(size: geo.size)
                interior(size: geo.size)
                // The owner's manual sits on the cabinet top, BEHIND the
                // door plane — the door can never collide with it.
                ManualBooklet {
                    Haptics.detent()
                    SoundEngine.shared.play(.bookOpen, volume: 0.8)
                    onManual()
                }
                .accessibilityIdentifier("fridge.manual")
                .position(x: geo.size.width * 0.62, y: -9)
                door(size: geo.size)
            }
        }
        .aspectRatio(0.62, contentMode: .fit)
        .frame(maxWidth: 292)
        .frame(maxHeight: .infinity, alignment: .bottom)
    }

    /// The cabinet is a box, not a poster: the depth is a stack of
    /// interpolated shells between front and back, so the extrusion hugs
    /// the rounded corners with no crevice gaps (the Tilebreak trick).
    private func cabinetDepth(size: CGSize) -> some View {
        // A real cabinet: a bright top plane, a darker right side plane,
        // and hard corner edges — not a smear of shells.
        let depth = CGSize(width: 13, height: -11)
        return ZStack(alignment: .bottomLeading) {
            ExtrusionBand(radius: 22, depth: depth, fromAngle: 184, toAngle: 322, inset: -1)
                .fill(LinearGradient(colors: [Color(red: 0.84, green: 0.92, blue: 0.87),
                                              Color(red: 0.74, green: 0.84, blue: 0.78)],
                                     startPoint: .top, endPoint: .bottom))
            ExtrusionBand(radius: 22, depth: depth, fromAngle: 322, toAngle: 415, inset: -1)
                .fill(LinearGradient(colors: [Color(red: 0.47, green: 0.58, blue: 0.51),
                                              Color(red: 0.38, green: 0.48, blue: 0.42)],
                                     startPoint: .top, endPoint: .bottom))
            ExtrusionEdges(radius: 22, depth: depth, angles: [230, 322, 410])
                .stroke(.black.opacity(0.16), lineWidth: 0.8)
        }
        .frame(width: size.width + depth.width,
               height: size.height + depth.height.magnitude)
        .offset(x: depth.width / 2, y: depth.height / 2)
    }

    /// What VoiceOver says after a box's name.
    private func priceValue(_ stock: FilmStock) -> String {
        guard gate.isForSale(stock) else { return "" }
        return shop.price(RevelaProducts.film(stock.id)) ?? String(localized: "Locked")
    }

    private func interior(size: CGSize) -> some View {
        let boxScale = FridgeShelfLayout.boxScale(
            interior: size, rows: (FilmStock.catalog.count + 2) / 3)
        return RoundedRectangle(cornerRadius: 22)
            .fill(
                // A fridge liner, not a void: warm cream, shaded at the walls
                LinearGradient(colors: [Color(red: 0.82, green: 0.81, blue: 0.75),
                                        Color(red: 0.70, green: 0.69, blue: 0.63)],
                               startPoint: .top, endPoint: .bottom)
            )
            .overlay {
                // Side-wall shading boxes the space in
                HStack {
                    LinearGradient(colors: [.black.opacity(0.30), .clear],
                                   startPoint: .leading, endPoint: .trailing)
                        .frame(width: 26)
                    Spacer()
                    LinearGradient(colors: [.clear, .black.opacity(0.34)],
                                   startPoint: .leading, endPoint: .trailing)
                        .frame(width: 26)
                }
                LinearGradient(colors: [.black.opacity(0.3), .clear],
                               startPoint: .top, endPoint: .bottom)
                    .frame(height: 30)
                    .frame(maxHeight: .infinity, alignment: .top)
            }
            .overlay(alignment: .top) {
                // Interior lamp
                Ellipse()
                    .fill(Theme.amber.opacity(doorOpen ? 0.4 : 0))
                    .frame(width: size.width * 0.9, height: 90)
                    .blur(radius: 32)
                    .offset(y: -16)
                    .animation(.easeOut(duration: 0.4).delay(0.1), value: doorOpen)
            }
            .overlay {
                VStack(spacing: 0) {
                    ForEach(Array(stride(from: 0, to: FilmStock.catalog.count, by: 3)), id: \.self) { row in
                        ZStack(alignment: .bottom) {
                            // The shelf itself: a surface with depth
                            FridgeShelfSurface()
                                .padding(.horizontal, 7)
                            HStack(alignment: .bottom, spacing: FridgeShelfLayout.gap) {
                                ForEach(FilmStock.catalog[row..<min(row + 3, FilmStock.catalog.count)]) { stock in
                                    FilmBoxView(stock: stock, scale: boxScale)
                                        .overlay(alignment: .topTrailing) {
                                            if gate.isForSale(stock) {
                                                PriceSticker(price: shop.price(RevelaProducts.film(stock.id)),
                                                             size: 10 * max(0.8, boxScale))
                                                    .offset(x: 3, y: 9 * boxScale)
                                            }
                                        }
                                        .onTapGesture {
                                            guard doorOpen else { return }
                                            Haptics.detent()
                                            selected = stock
                                        }
                                        .accessibilityElement(children: .ignore)
                                        .accessibilityLabel(stock.name)
                                        .accessibilityValue(priceValue(stock))
                                        .accessibilityAddTraits(.isButton)
                                        .accessibilityIdentifier("fridge.stock.\(stock.id)")
                                }
                            }
                            .padding(.bottom, 15)
                        }
                        .frame(maxHeight: .infinity, alignment: .bottom)
                    }
                }
                .padding(.vertical, FridgeShelfLayout.verticalMargin)
                .padding(.horizontal, 10)
            }
            .overlay(alignment: .top) {
                // The house gives everyone one box: a note taped inside.
                if gate.access.needsFilmChoice, doorOpen {
                    Text("One is free. Take your pick!")
                        .font(.custom("Noteworthy-Bold", size: 14))
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(Theme.paper)
                        .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
                        .rotationEffect(.degrees(-2))
                        .padding(.top, 5)
                        .transition(.opacity)
                        .accessibilityIdentifier("fridge.freeNote")
                }
            }
            .task(id: doorOpen) {
                if doorOpen, !gate.access.hasEverything { await shop.load() }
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
        .shadow(color: .black.opacity(doorOpen ? 0.55 : 0.10),
                radius: doorOpen ? 18 : 2, x: doorOpen ? 26 : 1, y: doorOpen ? 6 : 2)
        .highPriorityGesture(doorDrag(size: size))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("fridge.door")
        .accessibilityValue(doorOpen ? "open" : "closed")
    }

    private func toggleDoor() {
        registerToggle()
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
                if !dragging { Haptics.beginSlide() }
                dragging = true
                Haptics.updateSlide(intensity: 0.12 + Float(abs(doorAngle) / 104) * 0.3,
                                    sharpness: 0.2)
                // Hinge is on the left: the handle edge sweeps LEFT across
                // the screen as the door opens, so leftward drags open it
                // and rightward drags close it. The full screen width maps
                // to a bit more than the full swing, so the door tracks the
                // finger across the whole display.
                let base: Double = doorOpen ? -104 : 0
                let screenWidth = size.width
                let proposed = base + Double(value.translation.width / screenWidth) * 120
                doorAngle = min(0, max(-112, proposed))
                if !sealPopped, doorAngle < -8, base == 0 {
                    sealPopped = true
                    SoundEngine.shared.play(.fridgeOpen)
                    Haptics.detent()
                }
            }
            .onEnded { _ in
                Haptics.endSlide()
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

            // A grocery-list note, because it's a real fridge. These copies
            // exist ONLY while the door is genuinely swinging open (they
            // must ride the door's 3D turn); the room's magnetLayer owns
            // them whenever the door is near-closed or they've spilled.
            // The door face owns the pinned magnets in EVERY state — closed
            // (flat) or swung open (riding the 3D turn). They only leave when
            // they've fallen, and the floor layer takes them from there.
            let doorOwns = !magnetsFallen
            if doorOwns {
                FridgeNote()
                    .rotationEffect(.degrees(4))
                    .offset(x: -size.width * 0.02, y: size.height * 0.36)
            }

            // The user's own prints, pinned with magnets
            if magnets.isEmpty {
                if doorOwns {
                    PolaroidMagnet()
                        .rotationEffect(.degrees(-7))
                        .offset(x: -size.width * 0.24, y: -size.height * 0.12)
                }
            } else {
                if doorOwns {
                    ForEach(Array(magnets.enumerated()), id: \.element.frame.id) { i, item in
                        MagnetPhoto(roll: item.roll, frame: item.frame)
                            .rotationEffect(.degrees(magnetAngles[safe: i] ?? -5))
                            .offset(magnetOffset(i, size: size))
                            .onTapGesture {
                                SoundEngine.shared.play(.photoFlip, volume: 0.6)
                                Haptics.detent()
                                PickupRouter.shared.selection = MagnetSelection(roll: item.roll, frame: item.frame)
                            }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("Photo on the fridge")
                            .accessibilityAddTraits(.isButton)
                            .accessibilityIdentifier("fridge.magnet.\(i)")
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
        guard let spot = magnetSpots[safe: i] else {
            return CGSize(width: -size.width * 0.2, height: -size.height * 0.1)
        }
        return CGSize(width: size.width * spot.width, height: size.height * spot.height)
    }

    /// Slam the door five times fast and the magnets lose their grip.
    private func registerToggle() {
        toggleTimes.append(Date())
        toggleTimes = toggleTimes.filter { $0 > Date().addingTimeInterval(-4) }
        if toggleTimes.count >= 5, !magnetsFallen {
            SoundEngine.shared.play(.bookThump, volume: 0.6, after: 0.25)
            SoundEngine.shared.play(.photoFlip, volume: 0.5, after: 0.4)
            Haptics.transient(intensity: 0.9, sharpness: 0.3)
            onMagnetsFall()
        }
    }

    /// The inside of the door: cream liner with racks of spare canisters.
    /// Mirrored so it reads correctly once the door has swung around.
    private func doorBack(size: CGSize) -> some View {
        RoundedRectangle(cornerRadius: 22)
            .fill(LinearGradient(colors: [Color(red: 0.93, green: 0.91, blue: 0.84),
                                          Color(red: 0.85, green: 0.83, blue: 0.75)],
                                 startPoint: .top, endPoint: .bottom))
            .overlay {
                // The liner is moulded, not flat: shaded walls box it in
                HStack {
                    LinearGradient(colors: [.black.opacity(0.16), .clear],
                                   startPoint: .leading, endPoint: .trailing)
                        .frame(width: 18)
                    Spacer()
                    LinearGradient(colors: [.clear, .black.opacity(0.18)],
                                   startPoint: .leading, endPoint: .trailing)
                        .frame(width: 18)
                }
            }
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
        ZStack(alignment: .bottom) {
            // The pocket's back shadow plants the rolls in the rack
            RoundedRectangle(cornerRadius: 4)
                .fill(.black.opacity(0.14))
                .frame(width: size.width * 0.58, height: 34)
                .blur(radius: 3)
                .offset(y: -8)
            HStack(spacing: 12) {
                ForEach(0..<3, id: \.self) { i in
                    // Spare 35mm canisters riding in the door
                    CanisterTopDown(stock: FilmStock.catalog[(i * 5) % FilmStock.catalog.count])
                        .scaleEffect(0.42)
                        .frame(width: 22, height: 36)
                        .shadow(color: .black.opacity(0.3), radius: 1.5, x: 1, y: 2)
                }
            }
            .padding(.bottom, 5)
            // The rack's front lip holds them in — drawn OVER their feet
            RoundedRectangle(cornerRadius: 3)
                .fill(LinearGradient(colors: [Color(white: 0.88), Color(white: 0.62)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: size.width * 0.62, height: 10)
                .shadow(color: .black.opacity(0.25), radius: 2, y: 2)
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

    /// How edge-on the door is (1 = exactly sideways).
    private var edgeness: Double {
        max(0, 1 - abs(abs(angle) - 90) / 9)
    }

    var body: some View {
        ZStack(alignment: .leading) {
            ZStack {
                front.opacity(angle > -90 ? 1 : 0)
                back.opacity(angle <= -90 ? 1 : 0)
            }
            // Hit area and tap live INSIDE the rotation, so when the door
            // swings open its tap target swings away too.
            .contentShape(RoundedRectangle(cornerRadius: 22))
            .onTapGesture(perform: onTap)
            .rotation3DEffect(
                .degrees(angle),
                axis: (x: 0, y: 1, z: 0),
                anchor: .leading,
                perspective: 0.32
            )

            // The door has thickness: edge-on you see its side, not nothing.
            RoundedRectangle(cornerRadius: 5)
                .fill(LinearGradient(colors: [Color(red: 0.62, green: 0.73, blue: 0.66),
                                              Color(red: 0.45, green: 0.56, blue: 0.50)],
                                     startPoint: .leading, endPoint: .trailing))
                .frame(width: 13)
                .overlay(alignment: .trailing) {
                    Rectangle().fill(Color(red: 0.85, green: 0.85, blue: 0.8))
                        .frame(width: 2.5)   // the door seal
                }
                .opacity(edgeness)
                .allowsHitTesting(false)
        }
    }
}

/// One of the user's developed frames, pinned under a magnet dot.
private struct MagnetPhoto: View {
    @Environment(\.displayScale) private var displayScale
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
                    // FILL the paper — letterboxing reads as a fat crooked
                    // border, and prints don't do that.
                    Image(uiImage: image).resizable().scaledToFill()
                }
            }
            // The paper matches the shot: portrait prints hang tall.
            .frame(width: isPortrait ? 48 : 66, height: isPortrait ? 62 : 50)
            .clipped()
        }
        .padding(3.5)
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
        .task(id: store.frameTick[frame.id] ?? 0) {
            // Serve from the cache first — a magnet that re-parents (door
            // layer ↔ floor layer) must never flash gray mid-flight.
            let key = "\(frame.id.uuidString)#\(store.frameTick[frame.id] ?? 0)" as NSString
            if let cached = MagnetPhotoCache.shared.object(forKey: key) {
                image = cached
                isPortrait = cached.size.height > cached.size.width
                return
            }
            let url = store.frameURL(roll, index: frame.index)
            let scale = displayScale
            let loaded = await Task.detached {
                ImageLoading.downsampled(url: url, maxDimension: 140, displayScale: scale)
            }.value
            if let loaded {
                MagnetPhotoCache.shared.setObject(loaded, forKey: key)
                image = loaded
                isPortrait = loaded.size.height > loaded.size.width
            }
        }
    }
}

/// Tiny in-memory cache for fridge-magnet thumbnails; keyed by frame id +
/// rotation tick so a spin still refreshes.
private final class MagnetPhotoCache {
    static let shared = NSCache<NSString, UIImage>()
    private init() {}
}

/// A little wall calendar, always on this month.
private struct CalendarPad: View {
    var body: some View {
        VStack(spacing: 0) {
            Text(Date().formatted(.dateTime.month(.abbreviated)).uppercased())
                .font(Theme.edge(8))
                .foregroundStyle(.white)
                .frame(width: 44, height: 13)
                .background(Theme.stopBath)
            VStack(spacing: 3.5) {
                ForEach(0..<4, id: \.self) { _ in
                    HStack(spacing: 4.5) {
                        ForEach(0..<5, id: \.self) { _ in
                            Circle().fill(Color(white: 0.55)).frame(width: 2.4, height: 2.4)
                        }
                    }
                }
            }
            .frame(width: 44, height: 40)
            .background(Color(red: 0.94, green: 0.92, blue: 0.86))
        }
        .clipShape(RoundedRectangle(cornerRadius: 3))
        .shadow(color: .black.opacity(0.45), radius: 3, y: 2)
    }
}

/// The eternal fridge note.
private struct FridgeNote: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("film keeps best")
                .font(.custom("Noteworthy-Bold", size: 8.5))
            Text("in the fridge!")
                .font(.custom("Noteworthy-Bold", size: 8.5))
            Capsule().fill(Color(white: 0.6)).frame(width: 26, height: 1.4)
        }
        .foregroundStyle(Color(red: 0.3, green: 0.28, blue: 0.26))
        .padding(7)
        .background(Color(red: 0.97, green: 0.95, blue: 0.85))
        .overlay(alignment: .top) {
            Circle().fill(Color(red: 0.35, green: 0.5, blue: 0.65))
                .frame(width: 9, height: 9)
                .shadow(color: .black.opacity(0.4), radius: 1, y: 1)
                .offset(y: -4)
        }
        .shadow(color: .black.opacity(0.3), radius: 2, x: 1, y: 2)
    }
}

/// A glass fridge shelf with an actual surface: top plane, front lip,
/// and the shadow the shelf casts into the box below.
private struct FridgeShelfSurface: View {
    var body: some View {
        VStack(spacing: 0) {
            // Top plane, receding
            ShelfPlane()
                .fill(LinearGradient(colors: [.white.opacity(0.42), .white.opacity(0.16)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(height: 9)
            // Front lip
            Rectangle()
                .fill(LinearGradient(colors: [.white.opacity(0.5), .white.opacity(0.2)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(height: 2.5)
            // Cast shadow under the shelf
            LinearGradient(colors: [.black.opacity(0.32), .clear],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: 10)
        }
        .allowsHitTesting(false)
    }
}

struct ShelfPlane: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + 9, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - 9, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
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

/// A box of film with honest depth: the back of the box is a rounded copy
/// offset up-right, so the extrusion follows the corners without gaps.
/// Sizing for the film boxes on the fridge shelves: scales the boxes so the
/// whole grid sits inside the fridge interior (hinge-side margin included)
/// at any fridge size. Pure so it can be tested.
enum FridgeShelfLayout {
    static let boxWidth: CGFloat = 54 + 7      // face + extrusion depth
    static let boxHeight: CGFloat = 84 + 6
    static let sideMargin: CGFloat = 24        // wall shading + door-hinge clearance
    static let gap: CGFloat = 8
    static let shelfLip: CGFloat = 19          // shelf surface under each row
    static let verticalMargin: CGFloat = 16

    static func boxScale(interior: CGSize, columns: Int = 3, rows: Int = 4) -> CGFloat {
        let cols = CGFloat(max(columns, 1)), rws = CGFloat(max(rows, 1))
        let byWidth = (interior.width - 2 * sideMargin - gap * (cols - 1)) / cols / boxWidth
        let byHeight = ((interior.height - 2 * verticalMargin) / rws - shelfLip) / boxHeight
        return max(0.2, min(1, byWidth, byHeight))
    }
}

struct FilmBoxView: View {
    let stock: FilmStock
    var scale: CGFloat = 1

    var body: some View {
        box
            .scaleEffect(scale)
            .frame(width: FridgeShelfLayout.boxWidth * scale,
                   height: FridgeShelfLayout.boxHeight * scale)
    }

    private var box: some View {
        // A 35mm box is PORTRAIT — a hair over half as wide as it is tall,
        // just big enough to swallow the canister.
        ExtrudedBox(size: CGSize(width: 54, height: 84), radius: 2.5,
                    depth: CGSize(width: 7, height: -6),
                    top: Color(red: 0.96, green: 0.93, blue: 0.85),
                    side: Color(red: 0.52, green: 0.47, blue: 0.38)) {
            frontFace
        }
        .shadow(color: .black.opacity(0.5), radius: 3, x: 2, y: 3)
    }

    private var frontFace: some View {
        VStack(spacing: 0) {
            // Brand band
            LinearGradient(colors: stock.swatch,
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .frame(height: 17)
                .overlay {
                    Text("REVELA")
                        .font(.system(size: 7, weight: .heavy))
                        .kerning(1.2)
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.5), radius: 0.5, y: 0.5)
                }
            // Paper face: name, the big ISO, the film type
            VStack(spacing: 1) {
                Text(stock.name)
                    .font(Theme.display(9))
                    .minimumScaleFactor(0.55)
                    .lineLimit(1)
                    .padding(.top, 4)
                Text(String(stock.iso))
                    .font(Theme.display(21))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundStyle(
                        LinearGradient(colors: stock.swatch,
                                       startPoint: .top, endPoint: .bottom))
                    .shadow(color: .black.opacity(0.15), radius: 0.5, y: 0.5)
                Text(kindLine)
                    .font(.system(size: 4.6, weight: .semibold))
                    .kerning(0.3)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Theme.ink.opacity(0.6))
                    .padding(.horizontal, 2)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(red: 0.93, green: 0.89, blue: 0.8))
            .foregroundStyle(Theme.ink)
            // Footer strip
            LinearGradient(colors: stock.swatch,
                           startPoint: .leading, endPoint: .trailing)
                .frame(height: 11)
                .overlay {
                    Text(stock.kind == .cine ? "MOVIE REEL" : "135 · 36 EXP")
                        .font(.system(size: 5.5, weight: .bold))
                        .kerning(0.5)
                        .foregroundStyle(.white.opacity(0.92))
                }
        }
        .frame(width: 54, height: 84)
        .clipShape(RoundedRectangle(cornerRadius: 2.5))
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

// MARK: - Stock detail ("the back of the box") + the load ritual

struct StockDetailView: View {
    @EnvironmentObject private var store: RollStore
    @Environment(\.dismiss) private var dismiss
    let stock: FilmStock

    @State private var capacity = 24
    @State private var honest = true
    @State private var audioMode: AudioMode = .silent
    @State private var service: LabService = RevelaGate.shared.access.defaultService
    @State private var offer: RevelaOffer?
    private let gate = RevelaGate.shared
    @State private var reelChoice: Double = 60
    @State private var loading = false

    @State private var loadMode: LoadMode = .photos
    enum LoadMode { case photos, reel }

    // A roll with exposures on it is sacred; an UNSHOT roll swaps freely —
    // that's what makes the auto-reload express lane livable.
    private var cameraOccupied: Bool {
        guard let roll = store.currentRoll else { return false }
        return !roll.frames.isEmpty
    }
    private var swappingUnshot: Bool {
        store.currentRoll?.frames.isEmpty == true
    }
    private var isReelStock: Bool { loadMode == .reel }

    var body: some View {
        ZStack {
            if loading {
                LoadRitualView(stock: stock) {
                    store.loadRoll(stock: stock,
                                   capacity: isReelStock ? 999 : capacity,
                                   honest: honest,
                                   audioMode: audioMode, service: service,
                                   reelSeconds: isReelStock ? reelChoice : nil)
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
        .onAppear {
            if stock.kind == .cine { loadMode = .reel }
        }
        // A lab that isn't theirs yet: say what it is, then keep the choice if
        // they bought it and put the switch back if they didn't.
        .onChange(of: honest) { _, on in
            if !on, !gate.access.developsInstantly { offer = .instant }
        }
        .onChange(of: service) { _, speed in
            if !gate.access.allows(speed) { offer = .oneHour }
        }
        .sheet(item: $offer, onDismiss: {
            let lab = gate.access.settle(honest: honest, service: service)
            honest = lab.honest
            service = lab.service
        }, content: { RevelaOfferSheet(offer: $0) })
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
                            .accessibilityIdentifier("stock.name")
                    }

                HStack(spacing: 10) {
                    tag(stock.year).accessibilityIdentifier("stock.tag.year")
                    tag("ISO \(stock.iso)").accessibilityIdentifier("stock.tag.iso")
                    tag(kindLabel).accessibilityIdentifier("stock.tag.kind")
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
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("stock.occupied")
                } else {
                    Picker("Mode", selection: $loadMode) {
                        Text("Photos").tag(LoadMode.photos)
                        Text("Motion reel").tag(LoadMode.reel)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("stock.mode")
                    if isReelStock {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Reel length — hold the shutter to film until it runs out")
                                .font(Theme.edge(11))
                                .foregroundStyle(Theme.silver)
                            Picker("Reel", selection: $reelChoice) {
                                Text("30 sec").tag(30.0)
                                Text("1 min").tag(60.0)
                                Text("3 min").tag(180.0)
                            }
                            .pickerStyle(.segmented)
                            .accessibilityIdentifier("stock.reelLength")
                        }
                    } else {
                        Picker("Exposures", selection: $capacity) {
                            Text("12").tag(12)
                            Text("24").tag(24)
                            Text("36").tag(36)
                        }
                        .pickerStyle(.segmented)
                        .accessibilityIdentifier("stock.exposures")
                    }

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
                    .accessibilityIdentifier("stock.honest")

                    if honest {
                        Picker("Service", selection: $service) {
                            ForEach(LabService.allCases) { tier in
                                Text(tier.label).tag(tier)
                            }
                        }
                        .pickerStyle(.segmented)
                        .accessibilityIdentifier("stock.service")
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
                        .accessibilityIdentifier("stock.sound")
                    }

                    if swappingUnshot {
                        Text("The roll in the camera hasn't seen light — it goes back in the fridge, unbothered.")
                            .font(Theme.edge(11))
                            .foregroundStyle(Theme.silver)
                            .multilineTextAlignment(.center)
                            .accessibilityIdentifier("stock.swapNote")
                    }
                    Button {
                        loading = true
                    } label: {
                        Text(swappingUnshot
                             ? "Swap it in · load the camera"
                             : "Tear the foil · load the camera")
                            .font(Theme.display(16))
                            .foregroundStyle(Theme.darkroom)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Theme.amber, in: Capsule())
                    }
                    .accessibilityIdentifier("stock.load")
                    .padding(.top, 4)
                }
            }
            .padding(22)
        }
        .accessibilityIdentifier("stock.detail")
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

/// The load ritual, seen from above your own desk: the box opens, the foil
/// tears, the canister drops into the camera back, the leader threads, and
/// the door clicks shut. Slow enough to savor.
private struct LoadRitualView: View {
    let stock: FilmStock
    let onLoaded: () -> Void

    private enum Phase: Int, Comparable {
        case boxIn, foil, canister, doorOpen, dropIn, thread, doorShut, ready
        static func < (a: Phase, b: Phase) -> Bool { a.rawValue < b.rawValue }
    }
    @State private var phase: Phase = .boxIn
    @State private var isTea = Bool.random()

    var body: some View {
        GeometryReader { geo in
            let landscape = geo.size.width > geo.size.height
            let stageScale = min(geo.size.width / 380, geo.size.height / 640, 1.5)

            ZStack {
                DeskSurface()

                deskClutter(size: geo.size, landscape: landscape)

                stage
                    .scaleEffect(stageScale)
                    .position(x: geo.size.width / 2, y: geo.size.height * 0.46)

                VStack {
                    Spacer()
                    Text(caption)
                        .font(Theme.edge(13))
                        .foregroundStyle(Color(red: 0.92, green: 0.88, blue: 0.78))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(.black.opacity(0.35), in: Capsule())
                        .contentTransition(.opacity)
                        .accessibilityIdentifier("ritual.load.caption")
                        .padding(.bottom, 30)
                }
            }
        }
        .ignoresSafeArea()
        .onAppear { run() }
    }

    private var caption: String {
        switch phase {
        case .boxIn: return "A fresh box of \(stock.name)…"
        case .foil: return "Tear the foil."
        case .canister: return "There she is."
        case .doorOpen: return "Open the back."
        case .dropIn: return "Drop the canister in."
        case .thread: return "Thread the leader across."
        case .doorShut: return "Close it up. No peeking now."
        case .ready: return "Wound to frame one. Go shoot."
        }
    }

    // MARK: The desk around you

    @ViewBuilder
    private func deskClutter(size: CGSize, landscape: Bool) -> some View {
        let w = size.width, h = size.height
        if landscape {
            LaptopTopDown().rotationEffect(.degrees(9))
                .position(x: w * 0.11, y: h * 0.32)
            CupTopDown(isTea: isTea).position(x: w * 0.88, y: h * 0.18)
            NotebookTopDown().rotationEffect(.degrees(-7))
                .position(x: w * 0.87, y: h * 0.70)
            PlantTopDown().position(x: w * 0.09, y: h * 0.82)
            LensTopDown(diameter: 56).position(x: w * 0.70, y: h * 0.88)
            LensTopDown(diameter: 42).position(x: w * 0.78, y: h * 0.80)
        } else {
            LaptopTopDown().rotationEffect(.degrees(-11))
                .position(x: w * 0.22, y: h * 0.09)
            CupTopDown(isTea: isTea).position(x: w * 0.84, y: h * 0.16)
            NotebookTopDown().rotationEffect(.degrees(7))
                .position(x: w * 0.20, y: h * 0.88)
            PlantTopDown().position(x: w * 0.86, y: h * 0.90)
            LensTopDown(diameter: 54).position(x: w * 0.12, y: h * 0.52)
            LensTopDown(diameter: 40).position(x: w * 0.90, y: h * 0.55)
        }
    }

    // MARK: Center stage

    private var stage: some View {
        VStack(spacing: 26) {
            // The box and its foil
            ZStack {
                // The box itself — the same box that lives in the fridge,
                // at desk scale next to the camera.
                FilmBoxView(stock: stock)
                    .scaleEffect(1.35)
                    .rotationEffect(.degrees(-4))
                    .offset(x: phase == .boxIn ? 0 : -118,
                            y: phase == .boxIn ? 0 : -10)
                    .opacity(phase <= .canister ? 1 : 0.35)

                // Foil packet, tearing in two
                if phase >= .foil, phase <= .canister {
                    HStack(spacing: phase >= .canister ? 44 : 2) {
                        foilHalf(leading: true)
                        foilHalf(leading: false)
                    }
                    .transition(.opacity)
                    .offset(y: 8)
                }

                // The canister emerges…
                if phase >= .canister, phase < .dropIn {
                    CanisterTopDown(stock: stock)
                        .offset(y: phase == .canister ? 30 : 118)
                        .transition(.opacity)
                }
            }
            .frame(height: 158)

            // The camera, back open
            CameraBackTopDown(stock: stock,
                              doorOpen: phase >= .doorOpen && phase < .doorShut,
                              canisterIn: phase >= .dropIn,
                              threaded: phase >= .thread)
        }
        .animation(.spring(duration: 0.6, bounce: 0.18), value: phase)
    }

    private func foilHalf(leading: Bool) -> some View {
        UnevenRoundedRectangle(
            topLeadingRadius: leading ? 8 : 1, bottomLeadingRadius: leading ? 8 : 3,
            bottomTrailingRadius: leading ? 3 : 8, topTrailingRadius: leading ? 1 : 8)
            .fill(LinearGradient(colors: [Color(white: 0.72), Color(white: 0.5), Color(white: 0.68)],
                                 startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: 40, height: 104)
    }

    // MARK: Direction — unhurried, legible

    private func run() {
        SoundEngine.shared.play(.boxOpen)
        // The rip belongs to the moment the halves actually part (.canister),
        // not to the packet sliding out — where it drowned in the box sound.
        after(1.1) { phase = .foil; SoundEngine.shared.play(.rustle, volume: 0.6) }
        after(2.4) { phase = .canister; SoundEngine.shared.play(.foilTear) }
        after(3.4) { phase = .doorOpen; SoundEngine.shared.play(.windTick, volume: 0.8) }
        after(4.1) { phase = .dropIn; Haptics.advance() }
        after(4.8) { phase = .thread; SoundEngine.shared.play(.windThrow, volume: 0.7) }
        after(5.7) { phase = .doorShut; SoundEngine.shared.play(.windTick) }
        after(6.3) { phase = .ready; Haptics.detent() }
        after(7.2) { onLoaded() }
    }

    private func after(_ delay: TimeInterval, _ work: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + Choreo.t(delay)) {
            withAnimation { work() }
        }
    }
}

/// Warm wood, seen from directly above.
struct DeskSurface: View {
    var body: some View {
        GeometryReader { geo in
            ZStack {
                VStack(spacing: 2) {
                    ForEach(0..<10, id: \.self) { i in
                        Rectangle()
                            .fill(LinearGradient(
                                colors: [Color(red: 0.38 - Double(i % 3) * 0.02,
                                               green: 0.26 - Double(i % 3) * 0.015,
                                               blue: 0.16 - Double(i % 3) * 0.01),
                                         Color(red: 0.33, green: 0.22, blue: 0.13)],
                                startPoint: .leading, endPoint: .trailing))
                            .frame(maxHeight: .infinity)
                    }
                }
                Speckle(density: 800, lightAlpha: 0.03, darkAlpha: 0.06, seed: 0xDE5C)
                RadialGradient(colors: [.clear, .black.opacity(0.4)],
                               center: .center,
                               startRadius: geo.size.width * 0.35,
                               endRadius: geo.size.width * 1.0)
            }
        }
        .ignoresSafeArea()
    }
}

private struct LaptopTopDown: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 12)
            .fill(LinearGradient(colors: [Color(white: 0.72), Color(white: 0.55)],
                                 startPoint: .topLeading, endPoint: .bottomTrailing))
            .frame(width: 150, height: 104)
            .overlay(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color(white: 0.4))
                    .frame(width: 130, height: 5)
                    .offset(y: -4)
            }
            .shadow(color: .black.opacity(0.35), radius: 6, y: 4)
    }
}

struct CupTopDown: View {
    let isTea: Bool
    var body: some View {
        ZStack {
            Circle()
                .fill(Color(red: 0.9, green: 0.88, blue: 0.84))
                .frame(width: 52, height: 52)
            Circle()
                .fill(isTea
                      ? Color(red: 0.72, green: 0.46, blue: 0.18)
                      : Color(red: 0.28, green: 0.17, blue: 0.10))
                .frame(width: 42, height: 42)
            Circle()
                .fill(.white.opacity(0.12))
                .frame(width: 20, height: 12)
                .offset(x: -6, y: -8)
            // Handle: from directly above, a handle is just a bar
            Capsule()
                .fill(Color(red: 0.85, green: 0.83, blue: 0.79))
                .frame(width: 16, height: 6)
                .offset(x: 32)
        }
        .shadow(color: .black.opacity(0.35), radius: 4, y: 3)
    }
}

struct NotebookTopDown: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 5)
                .fill(Color(red: 0.88, green: 0.84, blue: 0.74))
                .frame(width: 88, height: 116)
                .overlay(alignment: .leading) {
                    VStack(spacing: 7) {
                        ForEach(0..<8, id: \.self) { _ in
                            Circle().fill(Color(white: 0.45)).frame(width: 3.4, height: 3.4)
                        }
                    }
                    .padding(.leading, 5)
                }
                .overlay {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(0..<5, id: \.self) { i in
                            Capsule().fill(Color(red: 0.5, green: 0.44, blue: 0.36).opacity(0.5))
                                .frame(width: [52.0, 44, 56, 38, 48][i], height: 2)
                        }
                    }
                    .offset(x: 6)
                }
            // Pencil alongside
            Capsule()
                .fill(LinearGradient(colors: [Color(red: 0.9, green: 0.65, blue: 0.2),
                                              Color(red: 0.8, green: 0.55, blue: 0.15)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: 7, height: 84)
                .overlay(alignment: .top) {
                    DogEarTriangleDesk().fill(Color(red: 0.85, green: 0.75, blue: 0.6))
                        .frame(width: 7, height: 10).offset(y: -9)
                }
                .offset(x: 56, y: 6)
                .rotationEffect(.degrees(4))
        }
        .shadow(color: .black.opacity(0.3), radius: 4, y: 3)
    }
}

private struct DogEarTriangleDesk: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

private struct PlantTopDown: View {
    var body: some View {
        ZStack {
            ForEach(0..<7, id: \.self) { i in
                Ellipse()
                    .fill(Color(red: 0.22 + Double(i % 2) * 0.05, green: 0.36, blue: 0.20))
                    .frame(width: 16, height: 38)
                    .rotationEffect(.degrees(Double(i) * 51))
            }
            Circle()
                .fill(Color(red: 0.55, green: 0.32, blue: 0.20))
                .frame(width: 22, height: 22)
        }
        .shadow(color: .black.opacity(0.3), radius: 4, y: 3)
    }
}

struct LensTopDown: View {
    let diameter: CGFloat
    var body: some View {
        ZStack {
            Circle().fill(Color(white: 0.12)).frame(width: diameter, height: diameter)
            Circle().strokeBorder(Color(white: 0.35), lineWidth: 3)
                .frame(width: diameter * 0.82, height: diameter * 0.82)
            Circle()
                .fill(LinearGradient(colors: [Color(red: 0.25, green: 0.32, blue: 0.5),
                                              Color(red: 0.1, green: 0.12, blue: 0.2)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: diameter * 0.5, height: diameter * 0.5)
            Circle().fill(.white.opacity(0.35))
                .frame(width: diameter * 0.12, height: diameter * 0.12)
                .offset(x: -diameter * 0.08, y: -diameter * 0.1)
        }
        .shadow(color: .black.opacity(0.4), radius: 4, y: 3)
    }
}

struct CanisterTopDown: View {
    let stock: FilmStock

    private var metal: LinearGradient {
        LinearGradient(colors: [Color(white: 0.30), Color(white: 0.82),
                                Color(white: 0.55), Color(white: 0.26)],
                       startPoint: .leading, endPoint: .trailing)
    }

    var body: some View {
        VStack(spacing: -1) {
            // Spool stem poking out the top
            RoundedRectangle(cornerRadius: 1.5)
                .fill(metal)
                .frame(width: 13, height: 8)
            // Crimped top lip, a touch wider than the body
            Capsule().fill(metal)
                .frame(width: 46, height: 6)
                .zIndex(1)
            // The cylinder body, wrapped in its label
            ZStack {
                Rectangle().fill(metal)
                VStack(spacing: 0) {
                    LinearGradient(colors: stock.swatch,
                                   startPoint: .top, endPoint: .bottom)
                        .frame(height: 15)
                        .overlay {
                            Text("REVELA")
                                .font(.system(size: 5.5, weight: .heavy))
                                .kerning(0.8)
                                .foregroundStyle(.white)
                        }
                    VStack(spacing: 0) {
                        Text(stock.name)
                            .font(Theme.display(7))
                            .minimumScaleFactor(0.5)
                            .lineLimit(1)
                        Text(String(stock.iso))
                            .font(Theme.display(15))
                        Text("135-36")
                            .font(.system(size: 5, weight: .bold))
                            .foregroundStyle(Theme.ink.opacity(0.6))
                    }
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(red: 0.93, green: 0.90, blue: 0.82))
                }
                .padding(.vertical, 5)
                // Cylinder shading rolls across label and metal alike
                LinearGradient(stops: [
                    .init(color: .black.opacity(0.35), location: 0),
                    .init(color: .clear, location: 0.22),
                    .init(color: .white.opacity(0.18), location: 0.38),
                    .init(color: .clear, location: 0.62),
                    .init(color: .black.opacity(0.40), location: 1),
                ], startPoint: .leading, endPoint: .trailing)
                    .allowsHitTesting(false)
            }
            .frame(width: 42, height: 62)
            .clipShape(RoundedRectangle(cornerRadius: 2))
            // Crimped bottom lip
            Capsule().fill(metal)
                .frame(width: 46, height: 6)
                .zIndex(1)
        }
        .shadow(color: .black.opacity(0.4), radius: 3, y: 2)
    }
}

/// The camera from above, back door swinging open on a bottom hinge.
struct CameraBackTopDown: View {
    let stock: FilmStock
    let doorOpen: Bool
    let canisterIn: Bool
    let threaded: Bool

    var body: some View {
        ZStack {
            // Body shell
            RoundedRectangle(cornerRadius: 14)
                .fill(LinearGradient(colors: [Color(red: 0.16, green: 0.15, blue: 0.14),
                                              Color(red: 0.10, green: 0.095, blue: 0.09)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: 216, height: 128)
            // Interior: chambers and gate
            HStack(spacing: 14) {
                ZStack {
                    Circle().fill(Color(white: 0.06)).frame(width: 56, height: 56)
                    if canisterIn {
                        CanisterTopDown(stock: stock)
                            .scaleEffect(0.66)
                            .transition(.scale(scale: 1.3).combined(with: .opacity))
                    }
                }
                RoundedRectangle(cornerRadius: 3)
                    .fill(Color(white: 0.03))
                    .frame(width: 58, height: 44)
                    .overlay {
                        if threaded {
                            Rectangle()
                                .fill(Color(red: 0.75, green: 0.42, blue: 0.16))
                                .frame(height: 34)
                                .transition(.move(edge: .leading))
                        }
                    }
                    .clipped()
                ZStack {
                    Circle().fill(Color(white: 0.06)).frame(width: 50, height: 50)
                    Circle().strokeBorder(Color(white: 0.3), lineWidth: 3)
                        .frame(width: 26, height: 26)
                    if threaded {
                        Rectangle()
                            .fill(Color(red: 0.75, green: 0.42, blue: 0.16))
                            .frame(width: 10, height: 40)
                            .transition(.opacity)
                    }
                }
            }
            .frame(width: 216, height: 128)

            // The back door
            RoundedRectangle(cornerRadius: 14)
                .fill(LinearGradient(colors: [Color(red: 0.14, green: 0.13, blue: 0.12),
                                              Color(red: 0.09, green: 0.085, blue: 0.08)],
                                     startPoint: .top, endPoint: .bottom))
                .overlay {
                    Text("R E V E L A")
                        .font(Theme.edge(10))
                        .foregroundStyle(Color(white: 0.4))
                }
                .frame(width: 216, height: 128)
                .rotation3DEffect(.degrees(doorOpen ? 130 : 0),
                                  axis: (x: 1, y: 0, z: 0),
                                  anchor: .bottom, perspective: 0.4)
        }
        .shadow(color: .black.opacity(0.45), radius: 8, y: 5)
    }
}

// MARK: - The shelf floor
// MARK: - The shelf floor

private struct ShelfFloor: View {
    @EnvironmentObject private var store: RollStore
    let onNavigateDown: () -> Void
    @State private var openRoll: Roll?
    @State private var revealRoll: Roll?
    @State private var tossCandidate: Roll?
    @State private var slots: [ShelfSlot] = []
    @State private var floorIndex = 0
    @ObservedObject private var household = PetHousehold.shared

    @State private var slotsPerFloor = 9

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
            Theme.darkroom.ignoresSafeArea()
                .onAppear {
                    #if DEBUG
                    if ScreenshotStage.route == "stack", openRoll == nil {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                            openRoll = ScreenshotStage.demoBox(in: store)
                        }
                    }
                    #endif
                }

            // Paging slides the WHOLE corridor bay — wall, floor, lights,
            // title and all — so each swipe walks you down the hall.
            GeometryReader { geo in
                let rows = max(3, min(5, Int((geo.size.height - 320) / 128)))
                Color.clear
                    .onAppear { slotsPerFloor = rows * 3 }
                    .onChange(of: geo.size.height) { _, h in
                        slotsPerFloor = max(3, min(5, Int((h - 320) / 128))) * 3
                    }
            }
            .frame(height: 0)

            TabView(selection: $floorIndex) {
                ForEach(Array(pages.enumerated()), id: \.offset) { idx, page in
                    ShelfFloorPage(
                        index: idx,
                        count: pages.count,
                        page: page,
                        growth: min(10, developedRolls),
                        onOpenRoll: { open($0) },
                        onZoomPhoto: { PickupRouter.shared.selection = $0 },
                        onTossRoll: { tossCandidate = $0 }
                    )
                    .tag(idx)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .ignoresSafeArea()
            .overlay {
                if shelfRolls.isEmpty {
                    Text("Nothing of yours up here yet.\nFinish a roll and it lands on the shelf.")
                        .multilineTextAlignment(.center)
                        .font(Theme.edge(13))
                        .foregroundStyle(Theme.silver)
                        .offset(y: -30)
                        .allowsHitTesting(false)
                        .accessibilityIdentifier("shelf.empty")
                }
            }

            VStack {
                Spacer()
                FloorHint(label: "SWIPE DOWN · THE FRIDGE", up: false, identifier: "studio.hint.fridge",
                          action: onNavigateDown)
                    .padding(.bottom, 38)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("shelf.root")
        .onAppear { dealSlots() }
        .onChange(of: shelfRolls.count) { _, _ in dealSlots() }
        .overlay {
            if let roll = openRoll {
                PhotoStackView(roll: roll, onDone: { openRoll = nil })
                    .transition(.opacity.combined(with: .scale(scale: 1.04)))
                    .zIndex(30)
            }
        }
        .animation(.easeInOut(duration: 0.28), value: openRoll?.id)
        .confirmationDialog("Toss the whole box?",
                            isPresented: Binding(get: { tossCandidate != nil },
                                                 set: { if !$0 { tossCandidate = nil } }),
                            titleVisibility: .visible) {
            Button("Delete here and from Photos", role: .destructive) {
                if let roll = tossCandidate {
                    store.deleteRoll(rollID: roll.id, alsoLibrary: true)
                    SoundEngine.shared.play(.bookThump, volume: 0.7)
                }
                tossCandidate = nil
            }
            Button("Delete from Revela only", role: .destructive) {
                if let roll = tossCandidate {
                    store.deleteRoll(rollID: roll.id, alsoLibrary: false)
                    SoundEngine.shared.play(.bookThump, volume: 0.7)
                }
                tossCandidate = nil
            }
            Button("Keep it", role: .cancel) { tossCandidate = nil }
        } message: {
            Text("Every print in the box. Photos deletion asks the system for one more confirmation.")
        }
        .fullScreenCover(item: $revealRoll) { roll in
            EnvelopeRevealView(roll: roll) {
                store.markOpened(roll)
                DispatchQueue.main.asyncAfter(deadline: .now() + Choreo.t(0.3)) {
                    openRoll = roll
                }
            }
            .environmentObject(store)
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

    private func open(_ staleRoll: Roll) {
        let roll = store.rolls.first { $0.id == staleRoll.id } ?? staleRoll
        switch roll.status {
        case .developed where roll.opened:
            Haptics.detent()
            openRoll = roll
        case .developed:
            Haptics.detent()
            revealRoll = roll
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
    let count: Int
    let page: [ShelfSlot]
    let growth: Int
    let onOpenRoll: (Roll) -> Void
    let onZoomPhoto: (MagnetSelection) -> Void
    let onTossRoll: (Roll) -> Void

    var body: some View {
        ZStack {
            RoomBackground(lampGlow: true, corridor: true)

            VStack(spacing: 0) {
                StringLights()
                    .bleedSideInsets()
                    .padding(.top, 54)
                    .parallax(4)

                Text("THE SHELF")
                    .font(Theme.display(22))
                    .foregroundStyle(Theme.paper)
                    .padding(.top, 2)
                    .accessibilityIdentifier("shelf.title")

                if count > 1 {
                    Text("corridor \(index + 1) of \(count) · swipe sideways")
                        .font(Theme.edge(9))
                        .foregroundStyle(Theme.silver.opacity(0.6))
                        .padding(.top, 2)
                        .accessibilityIdentifier("shelf.corridor")
                }

                VStack(spacing: 0) {
                    ForEach(Array(stride(from: 0, to: page.count, by: 3)), id: \.self) { row in
                        HStack(alignment: .bottom, spacing: 8) {
                            ForEach(page[row..<min(row + 3, page.count)]) { slot in
                                slotView(slot)
                                    .frame(maxWidth: .infinity)
                            }
                            ForEach(0..<(3 - min(3, page.count - row)), id: \.self) { _ in
                                Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, -14)
                        .zIndex(1)
                        WoodPlank()
                            .bleedTrailingPastPadding(14)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 14)
                .padding(.top, 14)
                .parallax(8)
            }

            // This bay's greenery — short trailers up by the lights, never
            // over the boxes. It keeps to the LEFT of the bay: the top-right
            // is where the CAMERA button hangs whenever film is loaded, and
            // vines through a control read as a rendering bug.
            if growth >= 2, index % 2 == 0 {
                GeometryReader { geo in
                    SwayingHangingPlant(stage: min(growth, 6))
                        .position(x: geo.size.width * (index % 4 == 0 ? 0.08 : 0.20), y: 96)
                }
                .parallax(5)
            }

            // This bay's resident(s), kept clear of the captions below
            floorPets
                .padding(.bottom, 64)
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
                .contextMenu {
                    Button(role: .destructive) {
                        onTossRoll(roll)
                    } label: {
                        Label("Toss this box", systemImage: "trash")
                    }
                }
        case .radio:
            RadioKnickknack()
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Radio")
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("shelf.radio")
        case .decor(let kind, _):
            switch kind {
            case .mugBlue: MugKnickknack()
            case .mugRust: MugKnickknack(tint: Color(red: 0.62, green: 0.42, blue: 0.34))
            case .jar: CookieJarKnickknack()
            case .books: BookStackKnickknack()
            }
        case .framed(let roll, let frame, _):
            FramedUserPhoto(roll: roll, frame: frame, maxSide: 68) {
                onZoomPhoto(MagnetSelection(roll: roll, frame: frame, framed: true))
            }
        }
    }
}

/// A hanging plant that answers a tap with a sway and a breath of wind.
struct SwayingHangingPlant: View {
    let stage: Int
    @State private var sway = false

    var body: some View {
        HangingPlant(stage: stage)
            .rotationEffect(.degrees(sway ? 5 : 0), anchor: .top)
            .animation(sway
                       ? .interpolatingSpring(stiffness: 120, damping: 3.5)
                       : .spring(duration: 0.8, bounce: 0.35), value: sway)
            .onTapGesture {
                SoundEngine.shared.play(.rustle, volume: 0.4)
                Haptics.soft()
                sway = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) { sway = false }
            }
    }
}

/// Trailing vines from a hanging pot — appears as the studio matures.
private struct HangingPlant: View {
    let stage: Int

    var body: some View {
        VStack(spacing: -2) {
            Rectangle().fill(Color(white: 0.35)).frame(width: 1.2, height: 26)
            ZStack(alignment: .top) {
                UnevenRoundedRectangle(topLeadingRadius: 3, bottomLeadingRadius: 9,
                                       bottomTrailingRadius: 9, topTrailingRadius: 3)
                    .fill(LinearGradient(colors: [Color(red: 0.63, green: 0.36, blue: 0.24),
                                                  Color(red: 0.48, green: 0.26, blue: 0.17)],
                                         startPoint: .top, endPoint: .bottom))
                    .frame(width: 36, height: 22)
                // The foliage crowns the rim, and every strand hangs FROM it
                HStack(spacing: 2) {
                    ForEach(0..<5, id: \.self) { i in
                        Ellipse()
                            .fill(Color(red: 0.24, green: 0.38, blue: 0.21))
                            .frame(width: 10, height: 8)
                            .rotationEffect(.degrees(Double(i) * 14 - 28))
                    }
                }
                .offset(y: -4)
                vine(x: -13, length: 30 + CGFloat(stage) * 9, sway: -8)
                    .offset(y: 2)
                vine(x: 0, length: 44 + CGFloat(stage) * 11, sway: 3)
                    .offset(y: 4)
                vine(x: 13, length: 34 + CGFloat(stage) * 8, sway: 8)
                    .offset(y: 2)
            }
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
            // …and each strand ends in a leaf
            Ellipse()
                .fill(Color(red: 0.28, green: 0.42, blue: 0.24))
                .frame(width: 9, height: 12)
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

/// The lab at work: an hourglass whose sand level IS the develop progress.
struct HourglassTimer: View {
    let progress: Double
    /// When the roll comes home. nil while actively developing (any moment now).
    var ready: Date? = nil
    /// Keeps the callout up permanently — prop-showcase screenshots only.
    var pinCallout = false
    @State private var wobble = false
    @State private var showCallout = false

    /// "<1m" · "6m" · "3h" · "2d" — how long the wait still is.
    private var remainingLabel: String {
        guard let ready else { return "soon" }
        let s = max(0, ready.timeIntervalSinceNow)
        if s < 60 { return "<1m" }
        if s < 3600 { return "\(Int(s / 60))m" }
        if s < 86_400 { return "\(Int(s / 3600))h" }
        return "\(Int(s / 86_400))d"
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                HourglassShape()
                    .stroke(Color(red: 0.72, green: 0.60, blue: 0.38), lineWidth: 3)
                    .frame(width: 44, height: 58)
                // Top sand POOLS above the waist (gravity!) and drains from
                // its surface; full-width so the glass clip gives it the
                // bulb's own flare — a floating column breaks the illusion.
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    Rectangle()
                        .fill(Theme.amber.opacity(0.85))
                        .frame(height: 24 * (1 - progress))
                    Color.clear.frame(height: 29)      // the bottom bulb
                }
                .frame(width: 44, height: 58)
                .clipShape(HourglassShape())
                // …into a pile in the bottom bulb, same trick.
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    Rectangle()
                        .fill(Theme.amber.opacity(0.85))
                        .frame(height: 22 * progress)
                }
                .frame(width: 44, height: 58)
                .clipShape(HourglassShape())
                // The falling stream
                Rectangle()
                    .fill(Theme.amber.opacity(0.7))
                    .frame(width: 1.6, height: 18)
            }
            .rotationEffect(.degrees(wobble ? 2 : -2), anchor: .bottom)
            .animation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true), value: wobble)
            .contactShadow(width: 40)
            .overlay(alignment: .top) {
                if showCallout {
                    ComicCallout(text: remainingLabel)
                        .offset(y: -34)
                        .transition(.scale(scale: 0.5, anchor: .bottom)
                            .combined(with: .opacity))
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            SoundEngine.shared.play(.clink, volume: 0.4)
            Haptics.soft()
            withAnimation(.spring(duration: 0.35, bounce: 0.55)) { showCallout = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
                withAnimation(.easeOut(duration: 0.25)) { showCallout = false }
            }
        }
        .onAppear {
            wobble = true
            if pinCallout { showCallout = true }
        }
    }
}

/// A comic-book speech burst: bold time inside a jagged starburst with a
/// little tail pointing down at whatever you tapped.
private struct ComicCallout: View {
    let text: String

    var body: some View {
        Text(text)
            .font(Theme.display(17))
            .foregroundStyle(Theme.darkroom)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 15)
            .padding(.vertical, 7)
            .background {
                Burst()
                    .fill(Theme.amber)
                    .overlay { Burst().stroke(Theme.darkroom, lineWidth: 1.6) }
            }
            .overlay(alignment: .bottom) {
                Triangle()
                    .fill(Theme.amber)
                    .frame(width: 12, height: 8)
                    .overlay { Triangle().stroke(Theme.darkroom, lineWidth: 1.4) }
                    .offset(y: 6)
            }
            .shadow(color: .black.opacity(0.3), radius: 3, y: 2)
    }

    /// A spiky starburst outline.
    private struct Burst: Shape {
        func path(in rect: CGRect) -> Path {
            var p = Path()
            let c = CGPoint(x: rect.midX, y: rect.midY)
            let spikes = 14
            let rOut = min(rect.width, rect.height * 1.7) / 2 * 1.08
            let rIn = rOut * 0.82
            for i in 0..<(spikes * 2) {
                let angle = Double(i) / Double(spikes * 2) * 2 * .pi - .pi / 2
                let r = i % 2 == 0 ? rOut : rIn
                let pt = CGPoint(x: c.x + CGFloat(cos(angle)) * r * (rect.width / rect.height) * 0.62,
                                 y: c.y + CGFloat(sin(angle)) * r)
                if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
            p.closeSubpath()
            return p
        }
    }

    private struct Triangle: Shape {
        func path(in rect: CGRect) -> Path {
            var p = Path()
            p.move(to: CGPoint(x: rect.midX, y: rect.maxY))
            p.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            p.closeSubpath()
            return p
        }
    }
}

private struct HourglassShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let w = rect.width, h = rect.height
        let waist = w * 0.14
        p.move(to: CGPoint(x: 2, y: 2))
        p.addLine(to: CGPoint(x: w - 2, y: 2))
        p.addQuadCurve(to: CGPoint(x: w / 2 + waist, y: h / 2),
                       control: CGPoint(x: w - 4, y: h * 0.32))
        p.addQuadCurve(to: CGPoint(x: w - 2, y: h - 2),
                       control: CGPoint(x: w - 4, y: h * 0.68))
        p.addLine(to: CGPoint(x: 2, y: h - 2))
        p.addQuadCurve(to: CGPoint(x: w / 2 - waist, y: h / 2),
                       control: CGPoint(x: 4, y: h * 0.68))
        p.addQuadCurve(to: CGPoint(x: 2, y: 2),
                       control: CGPoint(x: 4, y: h * 0.32))
        p.closeSubpath()
        return p
    }
}

struct WoodPlank: View {
    var body: some View {
        VStack(spacing: 0) {
            // Top surface, catching the light — the plane things stand on
            ShelfPlane()
                .fill(LinearGradient(colors: [Color(red: 0.58, green: 0.43, blue: 0.27),
                                              Color(red: 0.46, green: 0.32, blue: 0.18)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(height: 15)
            // Front edge board
            RoundedRectangle(cornerRadius: 2)
                .fill(LinearGradient(colors: [Color(red: 0.42, green: 0.29, blue: 0.16),
                                              Color(red: 0.30, green: 0.20, blue: 0.11)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(height: 11)
            // Shadow cast below
            LinearGradient(colors: [.black.opacity(0.3), .clear],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: 9)
        }
        .padding(.bottom, 18)
    }
}

/// One roll sitting on the shelf: a photo box, an envelope, or a bath tray.
struct ShelfItemView: View {
    @EnvironmentObject private var store: RollStore
    let roll: Roll

    /// Slots are dealt from a snapshot; always render the LIVE roll so an
    /// opened envelope becomes a box without re-dealing the shelf.
    private var live: Roll {
        store.rolls.first { $0.id == roll.id } ?? roll
    }

    var body: some View {
        let roll = live
        return Group {
            switch roll.status {
            case .developed where roll.opened:
                photoBox
            case .developed:
                // Delivered! It drops in from the top of the shelf.
                readyEnvelope
                    .transition(.asymmetric(
                        insertion: .move(edge: .top).combined(with: .opacity),
                        removal: .opacity))
                    .onAppear { SoundEngine.shared.play(.stamp, volume: 0.5) }
            case .atLab(let ready):
                if store.developingRollIDs.contains(roll.id) || Date() >= ready {
                    // The lab is at work — the sand IS the progress.
                    HourglassTimer(progress: store.developProgress[roll.id] ?? 0)
                        .onAppear { store.developIfReady() }
                } else {
                    envelope(ready: ready)
                }
            case .loaded:
                EmptyView()
            }
        }
        .animation(.spring(duration: 0.5, bounce: 0.3), value: roll.status)
        .animation(.spring(duration: 0.5, bounce: 0.3), value: roll.opened)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(roll.stock.name)
        .accessibilityValue(accessibilityState(roll))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("shelf.roll.\(roll.stockID)")
    }

    /// box · envelope · atLab · developing — what this shelf slot holds.
    private func accessibilityState(_ roll: Roll) -> String {
        switch roll.status {
        case .developed: return roll.opened ? "box" : "envelope"
        case .atLab(let ready):
            return store.developingRollIDs.contains(roll.id) || Date() >= ready
                ? "developing" : "atLab"
        case .loaded: return "loaded"
        }
    }

    private var readyEnvelope: some View {
        ShelfEnvelopeView(roll: live, isReady: true)
    }

    private var photoBox: some View { PhotoBoxView(roll: live) }

    private func envelope(ready: Date) -> some View {
        Group {
            if store.developingRollIDs.contains(roll.id) || Date() >= ready {
                ShelfEnvelopeView(roll: live, ready: ready,
                                  developing: store.developingRollIDs.contains(roll.id))
            } else if ready.timeIntervalSinceNow < 2.5 * 3600 {
                // A short wait is an hourglass — the sand IS the countdown.
                TimelineView(.periodic(from: .now, by: 30)) { _ in
                    HourglassTimer(progress: waitProgress(ready: ready), ready: ready)
                }
            } else {
                // A long wait is a date on the desk calendar.
                ShelfCalendarView(roll: live, ready: ready)
            }
        }
    }

    private func waitProgress(ready: Date) -> Double {
        let total = live.service.interval
        guard total > 0 else { return 0 }
        let remaining = max(0, ready.timeIntervalSinceNow)
        return min(1, max(0, 1 - remaining / total))
    }
}

/// A standing desk calendar showing the day the roll comes home.
struct ShelfCalendarView: View {
    let roll: Roll
    let ready: Date

    var body: some View {
        ExtrudedBox(size: CGSize(width: 58, height: 64), radius: 4,
                    depth: CGSize(width: 6, height: -5),
                    top: Color(red: 0.95, green: 0.93, blue: 0.88),
                    side: Color(red: 0.62, green: 0.58, blue: 0.52)) {
            VStack(spacing: 0) {
                Text(ready.formatted(.dateTime.month(.wide)).uppercased())
                    .font(.system(size: 7, weight: .heavy))
                    .kerning(0.5)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 14)
                    .background(Theme.stopBath)
                Text(ready.formatted(.dateTime.day()))
                    .font(Theme.display(24))
                    .foregroundStyle(Color(red: 0.22, green: 0.18, blue: 0.14))
                Text(ready.formatted(.dateTime.hour().minute()))
                    .font(.system(size: 7, weight: .semibold))
                    .foregroundStyle(Color(red: 0.4, green: 0.34, blue: 0.28))
                Text(roll.stock.name)
                    .font(.system(size: 5.6, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .foregroundStyle(Theme.stopBath.opacity(0.8))
                    .padding(.bottom, 3)
            }
            .background(Color(red: 0.96, green: 0.94, blue: 0.89))
            .clipShape(RoundedRectangle(cornerRadius: 4))
        }
        .contactShadow(width: 56, opacity: 0.42)
        .shadow(color: .black.opacity(0.3), radius: 3, y: 2)
    }
}

/// A brown-paper parcel tied with twine — the roll, off at the lab.
struct ShelfParcelView: View {
    let roll: Roll
    let ready: Date

    var body: some View {
        ZStack {
            ExtrudedBox(size: CGSize(width: 74, height: 50), radius: 3,
                        depth: CGSize(width: 6, height: -5),
                        top: Color(red: 0.72, green: 0.58, blue: 0.40),
                        side: Color(red: 0.45, green: 0.35, blue: 0.24)) {
                RoundedRectangle(cornerRadius: 3)
                    .fill(LinearGradient(colors: [Color(red: 0.66, green: 0.52, blue: 0.35),
                                                  Color(red: 0.56, green: 0.43, blue: 0.28)],
                                         startPoint: .top, endPoint: .bottom))
                    .overlay {
                        // Twine, both ways
                        Rectangle().fill(Color(red: 0.85, green: 0.78, blue: 0.62))
                            .frame(height: 2.4)
                        Rectangle().fill(Color(red: 0.85, green: 0.78, blue: 0.62))
                            .frame(width: 2.4)
                    }
                    .overlay(alignment: .bottomTrailing) {
                        // The pasted label carries everything worth knowing
                        VStack(spacing: 0) {
                            Text(roll.stock.name)
                                .font(.system(size: 5.5, weight: .bold))
                            Text("AT THE LAB")
                                .font(.system(size: 4.6, weight: .heavy))
                                .foregroundStyle(Theme.stopBath)
                            Text(ready.formatted(.dateTime.weekday(.abbreviated).hour().minute()))
                                .font(.system(size: 5))
                        }
                        .foregroundStyle(Color(red: 0.3, green: 0.24, blue: 0.16))
                        .padding(3)
                        .background(Color(red: 0.93, green: 0.89, blue: 0.80))
                        .rotationEffect(.degrees(-3))
                        .offset(x: -5, y: -5)
                    }
            }
        }
        .contactShadow(width: 70, opacity: 0.45)
        .shadow(color: .black.opacity(0.3), radius: 3, y: 2)
    }
}


/// A print shoebox: a lid slab overhanging the box, both truly extruded.
struct PhotoBoxView: View {
    let roll: Roll

    var body: some View {
        VStack(alignment: .leading, spacing: -6) {
            ExtrudedBox(size: CGSize(width: 98, height: 17), radius: 3,
                        depth: CGSize(width: 7, height: -6),
                        top: Color(red: 0.91, green: 0.86, blue: 0.73),
                        side: Color(red: 0.56, green: 0.50, blue: 0.40)) {
                RoundedRectangle(cornerRadius: 3)
                    .fill(LinearGradient(colors: [Color(red: 0.85, green: 0.79, blue: 0.66),
                                                  Color(red: 0.72, green: 0.66, blue: 0.53)],
                                         startPoint: .top, endPoint: .bottom))
            }
            .zIndex(1)
            ExtrudedBox(size: CGSize(width: 90, height: 50), radius: 3,
                        depth: CGSize(width: 7, height: -6),
                        top: Color(red: 0.55, green: 0.49, blue: 0.39),   // shadowed under the lid
                        side: Color(red: 0.58, green: 0.52, blue: 0.42)) {
                RoundedRectangle(cornerRadius: 3)
                    .fill(Color(red: 0.78, green: 0.72, blue: 0.59))
                    .overlay {
                        Text("\(roll.stock.name)\n\(roll.loadedAt.formatted(.dateTime.month(.abbreviated).day())) · \(roll.shotsUsed)")
                            .font(.custom("Noteworthy-Bold", size: 11))
                            .multilineTextAlignment(.center)
                            .foregroundStyle(Color(red: 0.25, green: 0.18, blue: 0.12))
                            .rotationEffect(.degrees(-2))
                    }
            }
            .padding(.leading, 4)
        }
        .contactShadow(width: 96, opacity: 0.5)
        .shadow(color: .black.opacity(0.35), radius: 3, y: 2)
    }
}

/// A shelf envelope (waiting or ready), caption painted onto the shelf edge
/// below it so the envelope itself sits ON the plank.
struct ShelfEnvelopeView: View {
    let roll: Roll
    var ready: Date? = nil
    var developing = false
    var isReady = false

    var body: some View {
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

            // The stock's name is written on the envelope, where writing goes
            Text(roll.stock.name)
                .font(.custom("SnellRoundhand", size: 11))
                .foregroundStyle(Color(red: 0.35, green: 0.28, blue: 0.20))
                .offset(y: -16)
            if isReady {
                Text("OPEN ME!")
                    .font(Theme.edge(10))
                    .foregroundStyle(Theme.stopBath)
                    .rotationEffect(.degrees(-8))
                    .offset(y: 12)
            } else if developing {
                Text("IN THE BATH…")
                    .font(Theme.edge(9))
                    .foregroundStyle(Theme.stopBath)
                    .offset(y: 14)
            } else if let ready, Date() >= ready {
                Text("READY!")
                    .font(Theme.edge(10))
                    .foregroundStyle(Theme.stopBath)
                    .rotationEffect(.degrees(-8))
                    .offset(y: 12)
            } else if let ready {
                Text(ready.formatted(.dateTime.weekday(.abbreviated).hour().minute()))
                    .font(Theme.edge(9))
                    .foregroundStyle(Color(red: 0.4, green: 0.33, blue: 0.24))
                    .offset(y: 14)
            }
        }
        .contactShadow(width: 90, opacity: 0.45)
        .shadow(color: .black.opacity(0.3), radius: 3, y: 2)
    }
}


/// A little stapled instruction booklet, kept on top of the fridge.
struct ManualBooklet: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                // Pages peeking under the cover
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(Color(red: 0.88, green: 0.85, blue: 0.76))
                    .frame(width: 46, height: 27)
                    .offset(x: 1.5, y: 1.5)
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(LinearGradient(colors: [Color(red: 0.79, green: 0.63, blue: 0.36),
                                                  Color(red: 0.65, green: 0.49, blue: 0.26)],
                                         startPoint: .top, endPoint: .bottom))
                    .frame(width: 46, height: 27)
                    .overlay {
                        VStack(spacing: 1) {
                            Text("REVELA")
                                .font(.system(size: 6.5, weight: .heavy))
                                .kerning(0.8)
                            Text("owner's manual")
                                .font(.system(size: 4.6, weight: .semibold))
                                .italic()
                        }
                        .foregroundStyle(Color(red: 0.28, green: 0.19, blue: 0.08))
                        .padding(.leading, 5)
                    }
                    .overlay(alignment: .leading) {
                        // Staples on the spine
                        VStack(spacing: 5) {
                            Rectangle().frame(width: 1, height: 4)
                            Rectangle().frame(width: 1, height: 4)
                        }
                        .foregroundStyle(.black.opacity(0.4))
                        .padding(.leading, 3)
                    }
            }
            .rotationEffect(.degrees(-3))
            .shadow(color: .black.opacity(0.35), radius: 2, y: 2)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Owner's manual")
    }
}


/// Where wall furniture hangs: phone-style fractions of the screen, but
/// never far above the fridge on tall (iPad) rooms — and tracking the
/// fridge's SHRUNK height when a window gets short.
/// Where the fridge stands and where the wall decor hangs, all derived from
/// the room's floor line. Pure geometry (full-height canvas coordinates) so it
/// can be unit-tested. Decor never sits behind the fridge or plants: on wide
/// canvases it hangs in the clear wall beside the plants; on narrow ones the
/// fridge is shortened to leave a band above it, and the decor hangs there.
struct WallDecorLayout {
    enum Mode { case sides, band }

    static let bandHeight: CGFloat = 84
    /// A plant column plus its gap from the fridge.
    static let plantAllowance: CGFloat = 70
    static let sideEdgeMargin: CGFloat = 12
    static let sideMinClear: CGFloat = 150
    /// Natural width of the banded decor row.
    static let bandRowWidth: CGFloat = 256

    let canvas: CGSize
    let mode: Mode
    let fridgeWidth: CGFloat
    let fridgeHeight: CGFloat
    let scale: CGFloat
    /// Vertical room reserved above the fridge row (hint, plus the band).
    let topClearance: CGFloat

    var fridgeBottom: CGFloat { RoomFloor.standingBottom(canvasHeight: canvas.height) }
    var fridgeTop: CGFloat { fridgeBottom - fridgeHeight }
    var fridgeMinX: CGFloat { canvas.width / 2 - fridgeWidth / 2 }
    var fridgeMaxX: CGFloat { canvas.width / 2 + fridgeWidth / 2 }

    init(canvas: CGSize) {
        self.canvas = canvas
        let bottom = RoomFloor.standingBottom(canvasHeight: canvas.height)
        func width(for h: CGFloat) -> CGFloat { min(min(292, canvas.width - 48), max(0, h) * 0.62) }
        let freeH = bottom - RoomFloor.hintClearance
        let sideW = width(for: freeH)
        let clear = (canvas.width - sideW) / 2 - Self.plantAllowance - Self.sideEdgeMargin
        if clear >= Self.sideMinClear {
            mode = .sides
            fridgeHeight = max(0, freeH)
            fridgeWidth = sideW
            scale = 1
            topClearance = RoomFloor.hintClearance
        } else {
            mode = .band
            let h = max(0, freeH - Self.bandHeight)
            fridgeHeight = h
            fridgeWidth = width(for: h)
            scale = min(1, max(0.7, (fridgeWidth + 40) / Self.bandRowWidth),
                        (canvas.width - 24) / Self.bandRowWidth)
            topClearance = RoomFloor.hintClearance + Self.bandHeight
        }
    }

    enum Piece: CaseIterable { case calendar, photoA, photoB, clock }

    /// A piece's centre shifted into a frame whose origin is `dy` from the canvas origin.
    func wallPoint(_ piece: Piece, dy: CGFloat) -> CGPoint {
        let c = center(of: piece)
        return CGPoint(x: c.x, y: c.y + dy)
    }

    /// Centre of each decor piece in the canvas's coordinates.
    func center(of piece: Piece) -> CGPoint {
        switch mode {
        case .band:
            let y = fridgeTop - Self.bandHeight / 2 - 2
            let dx: CGFloat
            switch piece {
            case .photoA: dx = -95
            case .calendar: dx = -35
            case .clock: dx = 25
            case .photoB: dx = 85
            }
            return CGPoint(x: canvas.width / 2 + dx * scale, y: y)
        case .sides:
            let leftMid = (Self.sideEdgeMargin + fridgeMinX - Self.plantAllowance) / 2
            let rightMid = canvas.width - leftMid
            let top = fridgeTop
            let calY = max(top + fridgeHeight * 0.22, 164), photoAY = top + fridgeHeight * 0.50
            let clockY = max(top + fridgeHeight * 0.20, 164), photoBY = top + fridgeHeight * 0.48
            // Short canvases (phone landscape): when a pair would stack too
            // close, fan it out sideways instead of vertically.
            let needA = halfSize(of: .calendar).height + halfSize(of: .photoA).height + 8
            let needB = halfSize(of: .clock).height + halfSize(of: .photoB).height + 8
            let spreadLeft = abs(photoAY - calY) < needA
            let spreadRight = abs(photoBY - clockY) < needB
            switch piece {
            case .calendar: return CGPoint(x: leftMid + (spreadLeft ? 44 : 18), y: calY)
            case .photoA: return CGPoint(x: leftMid - (spreadLeft ? 44 : 14), y: photoAY)
            case .clock: return CGPoint(x: rightMid - (spreadRight ? 44 : 12), y: clockY)
            case .photoB: return CGPoint(x: rightMid + (spreadRight ? 44 : 14), y: photoBY)
            }
        }
    }

    /// Approximate natural half-extents of each piece, for overlap checks.
    func halfSize(of piece: Piece) -> CGSize {
        switch piece {
        case .calendar: return CGSize(width: 22 * scale, height: 27 * scale)
        case .photoA: return CGSize(width: 34 * scale, height: 38 * scale)
        case .photoB: return CGSize(width: 28 * scale, height: 32 * scale)
        case .clock: return CGSize(width: 30 * scale, height: 30 * scale)
        }
    }
}
