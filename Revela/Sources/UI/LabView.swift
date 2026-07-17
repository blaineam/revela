import SwiftUI
import PhotosUI

/// Opens the darkroom, and receives photos handed in from other apps.
@MainActor
final class LabRouter: ObservableObject {
    static let shared = LabRouter()
    @Published var isOpen = false
    @Published var handedIn: [Data] = []
    private init() {}

    func receive(url: URL) {
        let needsAccess = url.startAccessingSecurityScopedResource()
        defer { if needsAccess { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { return }
        handedIn.append(data)
        isOpen = true
    }
}

/// The Lab: a proper darkroom. Red safelight, chemistry on the shelf, three
/// trays, prints on the line. Bring photos in from anywhere, pick a stock,
/// and DEVELOP them yourself — the agitation is yours to do.
struct LabView: View {
    @EnvironmentObject private var store: RollStore
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var router = LabRouter.shared

    private enum Stage { case gather, developing, scanning, delivered }
    @State private var stage: Stage = .gather

    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var negatives: [Data] = []          // what came in
    @State private var chosenStock: FilmStock = FilmStock.catalog[4]
    @State private var developed: [Data] = []          // what the pipeline made
    @State private var thumbs: [UIImage?] = []
    @State private var processedCount = 0

    @State private var agitation: Double = 0           // your work at the tray
    @State private var lastAngle: Double?
    @State private var scanIndex = 0
    @State private var scanSweep = false

    /// Prints only reveal as far as BOTH your agitation and the real
    /// processing have gotten.
    private var revealProgress: Double {
        min(agitation, negatives.isEmpty ? 0 : Double(processedCount) / Double(negatives.count))
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                darkroom(size: geo.size)

                VStack(spacing: 0) {
                    header
                    Spacer(minLength: 0)

                    switch stage {
                    case .gather: gatherControls
                    case .developing: developingControls(size: geo.size)
                    case .scanning: scannerView
                    case .delivered: deliveredView
                    }

                    Spacer(minLength: 0)

                    if stage == .developing || stage == .gather {
                        trays(size: geo.size)
                            .padding(.bottom, 26)
                    }
                }
            }
        }
        .statusBarHidden()
        .preferredColorScheme(.dark)
        .onAppear {
            if !router.handedIn.isEmpty {
                negatives = router.handedIn
                router.handedIn = []
            }
        }
        .onChange(of: pickerItems) { _, items in
            Task {
                var loaded: [Data] = []
                for item in items {
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        loaded.append(data)
                    }
                }
                negatives += loaded
                pickerItems = []
            }
        }
    }

    // MARK: The room

    private func darkroom(size: CGSize) -> some View {
        ZStack {
            Color(red: 0.07, green: 0.03, blue: 0.03).ignoresSafeArea()
            // The safelight
            RadialGradient(colors: [Color(red: 0.85, green: 0.15, blue: 0.10).opacity(0.34),
                                    .clear],
                           center: .init(x: 0.5, y: 0.12),
                           startRadius: 20, endRadius: size.height * 0.75)
                .ignoresSafeArea()
            Speckle(density: 700, lightAlpha: 0.02, darkAlpha: 0.06, seed: 0x1AB)
                .ignoresSafeArea()

            // Chemistry shelf
            VStack {
                HStack(spacing: 18) {
                    ChemBottle(label: "DEV", tall: true)
                    ChemBottle(label: "STOP", tall: false)
                    ChemBottle(label: "FIX", tall: true)
                    ChemBottle(label: "WET", tall: false)
                }
                .padding(.top, 96)
                Rectangle()
                    .fill(Color(red: 0.25, green: 0.12, blue: 0.10))
                    .frame(height: 8)
                    .padding(.horizontal, 40)
                    .offset(y: -6)
                Spacer()
            }

            // The print line, with whatever's developing on it
            printLine(size: size)
        }
    }

    private func printLine(size: CGSize) -> some View {
        ZStack {
            Path { p in
                p.move(to: CGPoint(x: 0, y: size.height * 0.30))
                p.addQuadCurve(to: CGPoint(x: size.width, y: size.height * 0.29),
                               control: CGPoint(x: size.width / 2, y: size.height * 0.335))
            }
            .stroke(Color(white: 0.32), lineWidth: 1.6)

            let count = max(1, min(negatives.count, 6))
            ForEach(0..<count, id: \.self) { i in
                let t = CGFloat(i + 1) / CGFloat(count + 1)
                let revealed = revealProgress * Double(count) > Double(i)
                HangingPrint(image: i < thumbs.count ? thumbs[i] : nil,
                             revealed: revealed)
                    .position(x: t * size.width,
                              y: size.height * 0.31 + sin(t * .pi) * size.height * 0.028 + 44)
            }
        }
        .allowsHitTesting(false)
    }

    private var header: some View {
        HStack {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color(red: 0.9, green: 0.5, blue: 0.42))
                    .padding(10)
                    .background(.white.opacity(0.06), in: Circle())
            }
            Spacer()
            Text("T H E   L A B")
                .font(Theme.display(17))
                .foregroundStyle(Color(red: 0.92, green: 0.42, blue: 0.34))
            Spacer()
            Color.clear.frame(width: 40, height: 40)
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
    }

    // MARK: Stage 1 — bring the work in

    private var gatherControls: some View {
        VStack(spacing: 16) {
            if negatives.isEmpty {
                Text("Bring in any photos — from your library or shared\nfrom another app — and develop them your way.")
                    .multilineTextAlignment(.center)
                    .font(Theme.edge(12))
                    .foregroundStyle(Color(red: 0.85, green: 0.6, blue: 0.52))
            } else {
                Text("\(negatives.count) negative\(negatives.count == 1 ? "" : "s") on the bench")
                    .font(Theme.edge(13))
                    .foregroundStyle(Color(red: 0.92, green: 0.62, blue: 0.5))
            }

            PhotosPicker(selection: $pickerItems, maxSelectionCount: 12, matching: .images) {
                Label(negatives.isEmpty ? "Bring photos in" : "Add more",
                      systemImage: "photo.on.rectangle.angled")
                    .font(Theme.display(15))
                    .foregroundStyle(Color(red: 0.12, green: 0.04, blue: 0.03))
                    .padding(.horizontal, 20)
                    .padding(.vertical, 11)
                    .background(Color(red: 0.92, green: 0.45, blue: 0.35), in: Capsule())
            }

            if !negatives.isEmpty {
                // Pick the chemistry (the stock)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(FilmStock.catalog) { stock in
                            Button {
                                Haptics.detent()
                                chosenStock = stock
                            } label: {
                                VStack(spacing: 4) {
                                    LinearGradient(colors: stock.swatch,
                                                   startPoint: .topLeading,
                                                   endPoint: .bottomTrailing)
                                        .frame(width: 52, height: 34)
                                        .clipShape(RoundedRectangle(cornerRadius: 5))
                                        .overlay {
                                            RoundedRectangle(cornerRadius: 5)
                                                .strokeBorder(chosenStock.id == stock.id
                                                              ? Color(red: 0.95, green: 0.5, blue: 0.4)
                                                              : .clear,
                                                              lineWidth: 2.5)
                                        }
                                    Text(stock.name)
                                        .font(Theme.edge(8))
                                        .foregroundStyle(Color(red: 0.85, green: 0.6, blue: 0.52))
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 24)
                }

                Button {
                    startDeveloping()
                } label: {
                    Text("Into the developer")
                        .font(Theme.display(16))
                        .foregroundStyle(Color(red: 0.12, green: 0.04, blue: 0.03))
                        .frame(maxWidth: 300)
                        .padding(.vertical, 13)
                        .background(Color(red: 0.92, green: 0.45, blue: 0.35), in: Capsule())
                }
            }
        }
        .padding(.horizontal, 24)
    }

    // MARK: Stage 2 — agitate

    private func developingControls(size: CGSize) -> some View {
        VStack(spacing: 10) {
            Text("Agitate the tray — small circles, steady hand.")
                .font(Theme.edge(12))
                .foregroundStyle(Color(red: 0.92, green: 0.62, blue: 0.5))
            Text("\(Int(revealProgress * 100))%")
                .font(Theme.display(30))
                .foregroundStyle(Color(red: 0.95, green: 0.5, blue: 0.4))
                .contentTransition(.numericText())
        }
    }

    private func startDeveloping() {
        SoundEngine.shared.play(.boxOpen, volume: 0.6)
        Haptics.advance()
        stage = .developing
        thumbs = Array(repeating: nil, count: negatives.count)
        developed = []
        processedCount = 0

        // The real chemistry runs in the background; your agitation reveals it.
        let stock = chosenStock
        let inputs = negatives
        Task {
            for (i, data) in inputs.enumerated() {
                let result = await Task.detached(priority: .userInitiated) {
                    FilmRenderer.shared.develop(latent: data, isRaw: false, stock: stock)
                }.value
                if let result {
                    developed.append(result)
                    thumbs[i] = await Task.detached {
                        // Small preview for the line
                        UIImage(data: result).flatMap { img in
                            let side: CGFloat = 220
                            let scale = side / max(img.size.width, img.size.height)
                            let size = CGSize(width: img.size.width * scale,
                                              height: img.size.height * scale)
                            let renderer = UIGraphicsImageRenderer(size: size)
                            return renderer.image { _ in
                                img.draw(in: CGRect(origin: .zero, size: size))
                            }
                        }
                    }.value
                }
                processedCount = i + 1
            }
        }
    }

    // MARK: The trays (the tactile part)

    private func trays(size: CGSize) -> some View {
        HStack(spacing: 12) {
            DipTray(label: "DEV", liquid: Color(red: 0.45, green: 0.20, blue: 0.14),
                    active: stage == .developing)
                .frame(height: 92)
                .gesture(agitateGesture(traySize: CGSize(width: size.width * 0.4, height: 92)))
            DipTray(label: "STOP", liquid: Color(red: 0.35, green: 0.18, blue: 0.14), active: false)
                .frame(height: 92)
            DipTray(label: "FIX", liquid: Color(red: 0.30, green: 0.15, blue: 0.13), active: false)
                .frame(height: 92)
        }
        .padding(.horizontal, 18)
    }

    /// Circular strokes over the developer tray push the work along.
    private func agitateGesture(traySize: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { value in
                guard stage == .developing else { return }
                let center = CGPoint(x: traySize.width / 2, y: traySize.height / 2)
                let angle = atan2(value.location.y - center.y, value.location.x - center.x)
                if let last = lastAngle {
                    var delta = abs(angle - last)
                    if delta > .pi { delta = 2 * .pi - delta }
                    let before = revealProgress
                    agitation = min(1.0, agitation + delta / 46)
                    if Int(before * 20) != Int(revealProgress * 20) {
                        SoundEngine.shared.play(.rustle, volume: 0.28)
                        Haptics.detent()
                    }
                }
                lastAngle = angle
            }
            .onEnded { _ in
                lastAngle = nil
                checkDone()
            }
    }

    private func checkDone() {
        guard stage == .developing, revealProgress >= 0.999,
              processedCount == negatives.count else { return }
        SoundEngine.shared.play(.windThrow, volume: 0.6)
        withAnimation(.spring(duration: 0.5)) { stage = .scanning }
        runScanner()
    }

    // MARK: Stage 3 — the scanner

    private var scannerView: some View {
        VStack(spacing: 18) {
            Text("Scanning at full resolution…")
                .font(Theme.edge(12))
                .foregroundStyle(Color(red: 0.92, green: 0.62, blue: 0.5))

            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color(white: 0.10))
                    .frame(width: 250, height: 170)
                    .overlay(RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(Color(white: 0.3), lineWidth: 2))
                if scanIndex < thumbs.count, let thumb = thumbs[scanIndex] {
                    Image(uiImage: thumb)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 218, height: 140)
                }
                // The scan light sweeping across
                LinearGradient(colors: [.clear,
                                        Color(red: 0.6, green: 0.9, blue: 1.0).opacity(0.75),
                                        .clear],
                               startPoint: .leading, endPoint: .trailing)
                    .frame(width: 46, height: 152)
                    .offset(x: scanSweep ? 105 : -105)
                    .animation(.easeInOut(duration: 0.7), value: scanSweep)
            }

            Text("\(min(scanIndex + 1, thumbs.count)) / \(thumbs.count)")
                .font(Theme.edge(11))
                .foregroundStyle(Color(red: 0.85, green: 0.6, blue: 0.52))
                .contentTransition(.numericText())
        }
    }

    private func runScanner() {
        SoundEngine.shared.startLoop(.fanHum, volume: 0.3)
        scanIndex = 0
        scanNext()
    }

    private func scanNext() {
        guard scanIndex < thumbs.count else {
            SoundEngine.shared.stopLoop(.fanHum)
            deliver()
            return
        }
        scanSweep = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            scanSweep = true
            SoundEngine.shared.play(.kachunk, volume: 0.4)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            scanIndex += 1
            scanNext()
        }
    }

    // MARK: Stage 4 — into the envelope, onto the shelf

    private var deliveredView: some View {
        VStack(spacing: 20) {
            Image(systemName: "envelope.fill")
                .font(.system(size: 52))
                .foregroundStyle(Color(red: 0.92, green: 0.62, blue: 0.5))
            Text("Sealed and on the shelf.\nGo tear it open.")
                .multilineTextAlignment(.center)
                .font(Theme.edge(13))
                .foregroundStyle(Color(red: 0.85, green: 0.6, blue: 0.52))
            Button {
                dismiss()
            } label: {
                Text("Back to the studio")
                    .font(Theme.display(16))
                    .foregroundStyle(Color(red: 0.12, green: 0.04, blue: 0.03))
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .background(Color(red: 0.92, green: 0.45, blue: 0.35), in: Capsule())
            }
        }
    }

    private func deliver() {
        store.addLabRoll(stock: chosenStock, developedFrames: developed)
        SoundEngine.shared.play(.stamp)
        Haptics.shutter()
        withAnimation(.spring(duration: 0.5)) { stage = .delivered }
    }
}

// MARK: - Darkroom furniture

private struct ChemBottle: View {
    let label: String
    let tall: Bool

    var body: some View {
        VStack(spacing: -3) {
            Capsule().fill(Color(red: 0.30, green: 0.16, blue: 0.13))
                .frame(width: 10, height: 12)
            UnevenRoundedRectangle(topLeadingRadius: 7, bottomLeadingRadius: 4,
                                   bottomTrailingRadius: 4, topTrailingRadius: 7)
                .fill(LinearGradient(colors: [Color(red: 0.42, green: 0.20, blue: 0.16),
                                              Color(red: 0.26, green: 0.11, blue: 0.09)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: 34, height: tall ? 52 : 40)
                .overlay {
                    Text(label)
                        .font(.system(size: 7, weight: .bold))
                        .foregroundStyle(Color(red: 0.9, green: 0.72, blue: 0.62))
                        .padding(2)
                        .background(Color(red: 0.16, green: 0.07, blue: 0.06))
                }
        }
        .shadow(color: .black.opacity(0.5), radius: 3, y: 2)
    }
}

/// A developing tray with liquid that never quite sits still.
private struct DipTray: View {
    let label: String
    let liquid: Color
    let active: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: !active)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            ZStack {
                UnevenRoundedRectangle(topLeadingRadius: 4, bottomLeadingRadius: 10,
                                       bottomTrailingRadius: 10, topTrailingRadius: 4)
                    .fill(LinearGradient(colors: [Color(white: 0.22), Color(white: 0.12)],
                                         startPoint: .top, endPoint: .bottom))
                // The chemistry
                Ellipse()
                    .fill(liquid)
                    .padding(.horizontal, 9)
                    .padding(.top, 12)
                    .padding(.bottom, 16)
                    .overlay {
                        if active {
                            // Ripples from your agitation
                            ForEach(0..<2, id: \.self) { i in
                                Ellipse()
                                    .stroke(Color(red: 0.9, green: 0.5, blue: 0.4)
                                        .opacity(0.25 - Double(i) * 0.1), lineWidth: 1.4)
                                    .padding(.horizontal, 16 + CGFloat(i) * 12
                                             + sin(t * 3 + Double(i)) * 5)
                                    .padding(.vertical, 20 + CGFloat(i) * 8
                                             + cos(t * 2.6 + Double(i)) * 4)
                            }
                        }
                    }
                VStack {
                    Spacer()
                    Text(label)
                        .font(.system(size: 8, weight: .bold))
                        .kerning(1)
                        .foregroundStyle(Color(red: 0.85, green: 0.62, blue: 0.55))
                        .padding(.bottom, 3)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .overlay {
            if active {
                UnevenRoundedRectangle(topLeadingRadius: 4, bottomLeadingRadius: 10,
                                       bottomTrailingRadius: 10, topTrailingRadius: 4)
                    .strokeBorder(Color(red: 0.92, green: 0.45, blue: 0.35).opacity(0.7),
                                  lineWidth: 2)
            }
        }
        .shadow(color: .black.opacity(0.5), radius: 4, y: 3)
    }
}

/// A print pinned to the line with a clip, developing before your eyes.
private struct HangingPrint: View {
    let image: UIImage?
    let revealed: Bool

    var body: some View {
        VStack(spacing: -2) {
            // The wooden clip
            RoundedRectangle(cornerRadius: 1.5)
                .fill(LinearGradient(colors: [Color(red: 0.55, green: 0.38, blue: 0.22),
                                              Color(red: 0.42, green: 0.28, blue: 0.16)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: 9, height: 16)
            ZStack {
                Color(red: 0.9, green: 0.88, blue: 0.84)
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .opacity(revealed ? 1 : 0.06)
                        .animation(.easeInOut(duration: 1.2), value: revealed)
                }
                // Red-lit paper in the dark
                Color(red: 0.6, green: 0.12, blue: 0.08)
                    .blendMode(.multiply)
                    .opacity(0.35)
            }
            .frame(width: 54, height: 66)
            .clipped()
            .padding(3)
            .background(Color(red: 0.85, green: 0.83, blue: 0.79))
        }
        .rotationEffect(.degrees(1.5))
        .shadow(color: .black.opacity(0.5), radius: 3, y: 2)
    }
}
