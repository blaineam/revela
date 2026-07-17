import SwiftUI

/// The kitchen: the fridge holds fresh film, and the shelf above it holds
/// everything you've shot. Swipe up to reach the shelf, down for the fridge.
struct KitchenView: View {
    @EnvironmentObject private var store: RollStore

    enum Floor { case fridge, shelf }
    @State private var floor: Floor = .fridge
    @State private var dragOffset: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            let h = geo.size.height
            VStack(spacing: 0) {
                ShelfFloor()
                    .frame(width: geo.size.width, height: h)
                FridgeFloor()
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
    }
}

// MARK: - The fridge floor

private struct FridgeFloor: View {
    @EnvironmentObject private var store: RollStore
    @State private var doorOpen = false
    @State private var selected: FilmStock?

    var body: some View {
        VStack(spacing: 12) {
            // Hint up to the shelf
            VStack(spacing: 2) {
                Image(systemName: "chevron.compact.up")
                    .font(.system(size: 28))
                    .foregroundStyle(Theme.silver.opacity(0.6))
                Text("THE SHELF")
                    .font(Theme.edge(10))
                    .foregroundStyle(Theme.silver.opacity(0.5))
            }
            .padding(.top, 66)

            Spacer(minLength: 8)

            FridgeBody(doorOpen: $doorOpen, selected: $selected)
                .padding(.horizontal, 34)

            Text(doorOpen ? "Pick a box." : "Film keeps best in the fridge.")
                .font(Theme.edge(12))
                .foregroundStyle(Theme.silver.opacity(0.7))
                .padding(.bottom, 46)
        }
        .sheet(item: $selected) { stock in
            StockDetailView(stock: stock)
                .presentationDetents([.large])
        }
    }
}

private struct FridgeBody: View {
    @EnvironmentObject private var store: RollStore
    @Binding var doorOpen: Bool
    @Binding var selected: FilmStock?

    private let mint = Color(red: 0.72, green: 0.82, blue: 0.76)
    private let mintDark = Color(red: 0.55, green: 0.67, blue: 0.60)

    var body: some View {
        GeometryReader { geo in
            ZStack {
                interior(size: geo.size)
                door(size: geo.size)
            }
        }
        .aspectRatio(0.62, contentMode: .fit)
        .frame(maxWidth: .infinity)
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
                    .animation(.easeOut(duration: 0.4).delay(0.15), value: doorOpen)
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
            .opacity(doorOpen ? 1 : 0.999)  // keep in the render tree
    }

    private func door(size: CGSize) -> some View {
        DoorFlip(
            angle: doorOpen ? -104 : 0,
            front: ZStack { doorShell(size: size); doorFront(size: size) },
            back: doorBack(size: size),
            onTap: {
                doorOpen.toggle()
                SoundEngine.shared.play(doorOpen ? .fridgeOpen : .fridgeClose)
                Haptics.advance()
            }
        )
        .animation(.spring(duration: 0.7, bounce: 0.24), value: doorOpen)
        .compositingGroup()
        .shadow(color: .black.opacity(doorOpen ? 0.55 : 0.3),
                radius: doorOpen ? 18 : 6, x: doorOpen ? 26 : 3, y: 6)
    }

    private func doorShell(size: CGSize) -> some View {
        RoundedRectangle(cornerRadius: 22)
            .fill(
                LinearGradient(colors: [mint, mintDark],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            )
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

            // Stamped enamel badge: dark lettering, light catching the lower edge
            Text("REVELA")
                .font(Theme.display(size.width * 0.085))
                .foregroundStyle(
                    LinearGradient(colors: [Color(white: 0.30), Color(white: 0.10)],
                                   startPoint: .top, endPoint: .bottom)
                )
                .shadow(color: .white.opacity(0.5), radius: 0.5, y: 1)
                .offset(y: -size.height * 0.37)

            // A little instant-photo magnet
            PolaroidMagnet()
                .rotationEffect(.degrees(-7))
                .offset(x: -size.width * 0.24, y: -size.height * 0.12)

            // Chrome handle, hinge side opposite
            Capsule()
                .fill(LinearGradient(colors: [Color(white: 0.95), Color(white: 0.55)],
                                     startPoint: .leading, endPoint: .trailing))
                .frame(width: 12, height: size.height * 0.34)
                .shadow(color: .black.opacity(0.4), radius: 3, x: 2, y: 3)
                .offset(x: size.width / 2 - 20)
        }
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
/// `Animatable` conformance means `angle` is interpolated per frame.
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

/// A box of film on the fridge shelf.
struct FilmBoxView: View {
    let stock: FilmStock

    var body: some View {
        VStack(spacing: 0) {
            // Top flap
            Rectangle()
                .fill(Color.black.opacity(0.32))
                .frame(height: 8)
            LinearGradient(colors: stock.swatch,
                           startPoint: .topLeading, endPoint: .bottomTrailing)
                .frame(height: 30)
            VStack(spacing: 1) {
                Text(stock.name)
                    .font(Theme.display(10))
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Text("ISO \(stock.iso)")
                    .font(Theme.edge(8))
                    .foregroundStyle(Theme.amber)
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 3)
            .frame(maxWidth: .infinity)
            .background(Color(red: 0.93, green: 0.89, blue: 0.8))
            .foregroundStyle(Theme.ink)
        }
        .frame(width: 74)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .shadow(color: .black.opacity(0.5), radius: 3, x: 1, y: 2)
    }
}

// MARK: - Stock detail ("the back of the box")

struct StockDetailView: View {
    @EnvironmentObject private var store: RollStore
    @Environment(\.dismiss) private var dismiss
    let stock: FilmStock

    @State private var capacity = 24
    @State private var honest = true
    @State private var service: LabService = .rush

    private var cameraOccupied: Bool { store.currentRoll != nil }

    var body: some View {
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

                    Button {
                        SoundEngine.shared.play(.filmLoad)
                        Haptics.advance()
                        store.loadRoll(stock: stock, capacity: capacity,
                                       honest: honest, service: service)
                        dismiss()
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
        .background(Theme.darkroom)
        .preferredColorScheme(.dark)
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

// MARK: - The shelf floor

private struct ShelfFloor: View {
    @EnvironmentObject private var store: RollStore
    @State private var openRoll: Roll?

    private var shelfRolls: [Roll] {
        store.rolls.filter { $0.status != .loaded }
    }

    var body: some View {
        VStack(spacing: 0) {
            Text("THE SHELF")
                .font(Theme.display(22))
                .foregroundStyle(Theme.paper)
                .padding(.top, 70)
                .padding(.bottom, 8)

            if shelfRolls.isEmpty {
                Spacer()
                Text("Nothing up here yet.\nFinish a roll and it lands on the shelf.")
                    .multilineTextAlignment(.center)
                    .font(Theme.edge(13))
                    .foregroundStyle(Theme.silver)
                Spacer()
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(Array(stride(from: 0, to: shelfRolls.count, by: 3)), id: \.self) { row in
                            HStack(alignment: .bottom, spacing: 18) {
                                ForEach(shelfRolls[row..<min(row + 3, shelfRolls.count)]) { roll in
                                    ShelfItemView(roll: roll)
                                        .onTapGesture { open(roll) }
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.bottom, 6)
                            WoodPlank()
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 16)
                }
            }

            VStack(spacing: 2) {
                Text("THE FRIDGE")
                    .font(Theme.edge(10))
                    .foregroundStyle(Theme.silver.opacity(0.5))
                Image(systemName: "chevron.compact.down")
                    .font(.system(size: 28))
                    .foregroundStyle(Theme.silver.opacity(0.6))
            }
            .padding(.bottom, 40)
        }
        .fullScreenCover(item: $openRoll) { roll in
            PhotoStackView(roll: roll)
        }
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
        VStack(spacing: 0) {
            // Lid
            RoundedRectangle(cornerRadius: 3)
                .fill(LinearGradient(colors: [Color(red: 0.85, green: 0.79, blue: 0.66),
                                              Color(red: 0.72, green: 0.66, blue: 0.53)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: 96, height: 18)
                .shadow(color: .black.opacity(0.3), radius: 1, y: 1)
            // Box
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
