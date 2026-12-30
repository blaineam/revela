import SwiftUI
import PhotosUI

/// Opens the darkroom, and receives photos handed in from other apps.
@MainActor
final class LabRouter: ObservableObject {
    static let shared: LabRouter = {
        #if DEBUG
        // The UI tests' night slot lives in their throwaway sandbox.
        if UITestMode.isOn { return LabRouter(inboxURL: UITestMode.inbox) }
        #endif
        return LabRouter()
    }()
    @Published var isOpen = false
    @Published var handedIn: [Data] = []

    /// The studio sheet lives HERE rather than in CameraView's private state.
    /// Both the studio and the lab are root-level modals, and only one thing
    /// can own "what is presented" if the handoff between them is to be
    /// sequenced correctly — see `open()`.
    @Published var studioOpen = false

    /// A lab entry that arrived while the studio sheet was still on screen,
    /// waiting for that sheet to finish going away.
    private var labWaitsForStudio = false

    /// You walked into the darkroom FROM the studio, so "back to the studio"
    /// has to mean the studio — not the camera you happened to be holding
    /// before that. Set when the studio steps aside, honoured on the way out.
    private var studioWaitsForLab = false

    /// Someone knocked and the darkroom isn't open to them yet: the plans
    /// screen says how it opens. Shared photos wait in the slot; a file opened
    /// from another app is kept only while that screen is up (see `lockedOfferDidDismiss`).
    @Published var knockedWhileLocked = false
    /// A knock that arrived while the studio sheet was still on screen.
    private var knockWaitsForStudio = false

    /// Whether the darkroom is open to this person (tests decide for themselves).
    private let isUnlocked: @MainActor () -> Bool

    /// Nil = the App Group's DarkroomInbox (always, in the app); tests hand
    /// in a temp directory standing in for the share extension's drop slot.
    private let inboxURL: URL?
    /// Per-item and per-batch memory caps (tests shrink them).
    private let maxHandOverBytes: Int
    private let maxBatchBytes: Int

    init(inboxURL: URL? = nil,
         maxHandOverBytes: Int = DarkroomSlot.maxHandOverBytes,
         maxBatchBytes: Int = DarkroomSlot.maxBatchBytes,
         isUnlocked: @escaping @MainActor () -> Bool = {
             RevelaGate.shared.darkroomOpen
         }) {
        self.inboxURL = inboxURL
        self.maxHandOverBytes = maxHandOverBytes
        self.maxBatchBytes = maxBatchBytes
        self.isUnlocked = isUnlocked
    }

    /// You stepped through a DOOR — the room fades up from darkness like
    /// eyes adjusting, it doesn't slide in like a sheet of paper. The
    /// system modal animation is suppressed; LabView fades itself in.
    ///
    /// The lab's cover hangs off the ROOT view, but the darkroom door that
    /// opens it is inside the studio, which is itself a sheet the root is
    /// already presenting. Asking the root for a second modal while the
    /// first is still up (or still dismissing) gets the request silently
    /// dropped — the symptom being a lab that never appears until some
    /// later state change happens to flush it. So: dismiss the studio, and
    /// present the lab only once the sheet has actually gone.
    func open() {
        guard !studioOpen else {
            labWaitsForStudio = true
            studioWaitsForLab = true
            studioOpen = false          // `studioDidDismiss()` takes it from here
            return
        }
        present()
    }

    /// In through the darkroom's own door, picking up on the way whatever was
    /// left in the slot while it was still locked.
    func walkIn() {
        drainSharedInbox()      // opens by itself if it found something
        if !isOpen, !labWaitsForStudio { open() }
    }

    /// The studio sheet finished dismissing — the only safe moment to raise
    /// whatever was queued behind it.
    func studioDidDismiss() {
        if knockWaitsForStudio {
            knockWaitsForStudio = false
            knockedWhileLocked = true
            return
        }
        guard labWaitsForStudio else { return }
        labWaitsForStudio = false
        present()
    }

    /// The lab's cover finished dismissing — same rule in the other
    /// direction: put the studio back only now that the screen is free.
    func labDidDismiss() {
        guard studioWaitsForLab else { return }
        studioWaitsForLab = false
        studioOpen = true
    }

    private func present() {
        var t = Transaction()
        t.disablesAnimations = true
        withTransaction(t) { isOpen = true }
    }

    func close() {
        labWaitsForStudio = false
        // `close()` is the deliberate exit, so the studio does come back if
        // that's where you came in from — `labDidDismiss()` handles it.
        var t = Transaction()
        t.disablesAnimations = true
        withTransaction(t) { isOpen = false }
    }

    /// Every URL Revela is opened with comes through here: the share
    /// extension's knock (revela://lab) collects the night slot and opens
    /// the darkroom; a file handed over from another app ("Open in Revela")
    /// goes straight onto the bench.
    func handle(url: URL) {
        if url.scheme?.lowercased() == DarkroomSlot.urlScheme {
            drainSharedInbox()
            if url.host?.lowercased() == "lab", !isOpen { openOrExplain() }
        } else if url.isFileURL {
            receive(url: url)
        }
    }

    func receive(url: URL) {
        let needsAccess = url.startAccessingSecurityScopedResource()
        defer { if needsAccess { url.stopAccessingSecurityScopedResource() } }
        guard DarkroomSlot.isAcceptable(url, limit: maxHandOverBytes),
              let data = try? Data(contentsOf: url) else { return }
        handedIn.append(data)
        openOrExplain()
    }

    private func openOrExplain() {
        guard !isUnlocked() else { return open() }
        // Same rule as `open()`: one modal at a time at the root.
        if studioOpen {
            knockWaitsForStudio = true
            studioOpen = false
        } else {
            knockedWhileLocked = true
        }
    }

    /// The screen that explained the lock is gone. If the darkroom was bought
    /// there, whatever was handed in goes onto the bench now.
    func lockedOfferDidDismiss() {
        if knockedWhileLocked { knockedWhileLocked = false }
        guard isUnlocked() else {
            handedIn = []
            return
        }
        drainSharedInbox()
        if !handedIn.isEmpty, !isOpen { open() }
    }

    /// Collect anything the share extension left in the App Group inbox —
    /// negatives dropped at the darkroom's night slot. While the darkroom is
    /// locked, or the screen about that is still up, they stay in the slot.
    func drainSharedInbox() {
        guard isUnlocked(), !knockedWhileLocked else { return }
        guard let inbox = inboxURL ?? DarkroomSlot.sharedInbox() else { return }
        // Ensure the slot exists — this also materializes the group
        // container the very first time, so the extension always has a home.
        try? FileManager.default.createDirectory(at: inbox, withIntermediateDirectories: true)
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: inbox, includingPropertiesForKeys: nil), !files.isEmpty else { return }
        var found = false
        var held = handedIn.reduce(0) { $0 + $1.count }
        for file in files.sorted(by: { $0.lastPathComponent < $1.lastPathComponent }) {
            if DarkroomSlot.isAcceptable(file, limit: maxHandOverBytes) {
                // Over the batch budget: leave it in the slot for a later drain.
                if held + (DarkroomSlot.fileSize(file) ?? 0) > maxBatchBytes { break }
                if let data = try? Data(contentsOf: file) {
                    handedIn.append(data)
                    held += data.count
                    found = true
                }
            }
            // Refused entries (oversize, symlinks, directories) are discarded.
            try? FileManager.default.removeItem(at: file)
        }
        if found { open() }
    }
}

/// The Lab: a real darkroom with a real bench. Safelight overhead, chemistry
/// on the shelf, prints on the line, three trays on the counter. Bring
/// photos in, pick your stock, and do the agitation yourself.
struct LabView: View {
    @EnvironmentObject private var store: RollStore
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var router = LabRouter.shared

    private enum Stage { case gather, developing, scanning, delivered }
    @State private var stage: Stage = .gather

    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var negatives: [Data] = []
    @State private var chosenStock: FilmStock = LabView.firstStock
    @State private var offer: RevelaOffer?
    /// The film they reached for and didn't have.
    @State private var wantedStock: FilmStock?
    private let gate = RevelaGate.shared

    /// Sungold 200 if it's theirs, or else a film that is.
    private static var firstStock: FilmStock {
        let access = RevelaGate.shared.access
        let usual = FilmStock.catalog[4]
        return access.ownsFilm(usual.id) ? usual
            : FilmStock.catalog.first { access.ownsFilm($0.id) } ?? usual
    }

    private func reach(for stock: FilmStock) {
        wantedStock = stock
        offer = gate.offer(for: stock)
    }

    /// Back from the film counter: load what they went for, or else a film
    /// that's theirs.
    private func pickUpFilm() {
        if let wantedStock, gate.access.ownsFilm(wantedStock.id) {
            chosenStock = wantedStock
        } else if !gate.access.ownsFilm(chosenStock.id) {
            chosenStock = Self.firstStock
        }
        wantedStock = nil
    }

    /// The roll these prints become, fixed before the first one develops so
    /// each print carries its identity from its own encode.
    @State private var plan: Roll?
    /// Developed prints by frame index.
    @State private var developed: [Int: Data] = [:]
    @State private var thumbs: [UIImage?] = []
    @State private var processedCount = 0

    @State private var agitation: Double = 0
    @State private var lastAngle: Double?
    @State private var scanIndex = 0
    @State private var eyesAdjusted = false
    @State private var scanSweep = false

    private var stageName: String {
        switch stage {
        case .gather: return "gather"
        case .developing: return "developing"
        case .scanning: return "scanning"
        case .delivered: return "delivered"
        }
    }

    /// Radians of circling in the DEV tray to develop fully.
    private var agitationRadians: Double {
        #if DEBUG
        return UITestMode.agitationRadians
        #else
        return 46
        #endif
    }

    private var revealProgress: Double {
        min(agitation, negatives.isEmpty ? 0 : Double(processedCount) / Double(negatives.count))
    }

    var body: some View {
        GeometryReader { geo in
            let h = geo.size.height
            let w = geo.size.width

            ZStack {
                // ---- The room ----
                Color(red: 0.07, green: 0.03, blue: 0.03).ignoresSafeArea()
                RadialGradient(colors: [Color(red: 0.85, green: 0.15, blue: 0.10).opacity(0.36), .clear],
                               center: .init(x: 0.5, y: 0.10),
                               startRadius: 16, endRadius: h * 0.8)
                    .ignoresSafeArea()
                Speckle(density: 700, lightAlpha: 0.02, darkAlpha: 0.06, seed: 0x1AB)
                    .ignoresSafeArea()

                // The safelight itself, hanging from the ceiling
                SafelightLamp()
                    .position(x: w / 2, y: h * 0.075)

                // Chemistry shelf on the wall
                VStack(spacing: 0) {
                    HStack(alignment: .bottom, spacing: 22) {
                        ChemBottleJug().rattlesWhenTapped()
                        ChemBottleTall(label: "DEVELOPER").rattlesWhenTapped()
                        ChemBottleTall(label: "FIXER").rattlesWhenTapped()
                        ChemBottleJar().rattlesWhenTapped()
                    }
                    Rectangle()
                        .fill(LinearGradient(colors: [Color(red: 0.34, green: 0.16, blue: 0.13),
                                                      Color(red: 0.22, green: 0.10, blue: 0.08)],
                                             startPoint: .top, endPoint: .bottom))
                        .frame(width: w * 0.78, height: 9)
                }
                .position(x: w / 2, y: h * 0.185)

                // The print line
                printLine(size: geo.size)

                // The bench with everything on it
                VStack(spacing: 0) {
                    Spacer()
                    bench(size: geo.size)
                }
                .ignoresSafeArea(edges: .bottom)
                .bleedSideInsets()

                // ---- Stage content, in its own band above the bench ----
                VStack {
                    header
                    Spacer()
                    stageBand(size: geo.size)
                        .frame(height: h * 0.24)
                        .padding(.bottom, h * 0.315)
                }
            }
        }
        .opacity(eyesAdjusted ? 1 : 0)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("lab.root")
        .background(Color.black.ignoresSafeArea())
        .statusBarHidden()
        .preferredColorScheme(.dark)
        .sheet(item: $offer, onDismiss: { pickUpFilm() }) { RevelaOfferSheet(offer: $0) }
        .onAppear {
            // Through the door, into darkness — then eyes adjust.
            withAnimation(.easeInOut(duration: 0.5)) { eyesAdjusted = true }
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

    // MARK: Bands

    /// Fade to black, THEN slip out — the door never slides.
    private func leaveLab() {
        withAnimation(.easeOut(duration: 0.28)) { eyesAdjusted = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + Choreo.t(0.3)) {
            LabRouter.shared.close()
        }
    }

    private var header: some View {
        HStack {
            Button {
                leaveLab()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color(red: 0.9, green: 0.5, blue: 0.42))
                    .padding(10)
                    .background(.white.opacity(0.06), in: Circle())
            }
            .accessibilityLabel("Leave the lab")
            .accessibilityIdentifier("lab.leave")
            Spacer()
            Text("T H E   L A B")
                .font(Theme.display(17))
                .foregroundStyle(Color(red: 0.92, green: 0.42, blue: 0.34))
                .accessibilityIdentifier("lab.title")
                .accessibilityValue(stageName)
            Spacer()
            Color.clear.frame(width: 40, height: 40)
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
    }

    @ViewBuilder
    private func stageBand(size: CGSize) -> some View {
        switch stage {
        case .gather: gatherControls
        case .developing:
            VStack(spacing: 8) {
                Text("Agitate the developer — small circles, steady hand.")
                    .font(Theme.edge(12))
                    .foregroundStyle(Color(red: 0.92, green: 0.62, blue: 0.5))
                Text("\(Int(revealProgress * 100))%")
                    .font(Theme.display(30))
                    .foregroundStyle(Color(red: 0.95, green: 0.5, blue: 0.4))
                    .contentTransition(.numericText())
                    .accessibilityIdentifier("lab.progress")
                // A hint hand circling over the DEV tray
                Image(systemName: "hand.draw")
                    .font(.system(size: 20))
                    .foregroundStyle(Color(red: 0.92, green: 0.5, blue: 0.4).opacity(0.7))
            }
        case .scanning:
            VStack(spacing: 8) {
                Text("Scanning at full resolution…")
                    .font(Theme.edge(12))
                    .foregroundStyle(Color(red: 0.92, green: 0.62, blue: 0.5))
                Text("\(min(scanIndex + 1, max(1, thumbs.count))) / \(thumbs.count)")
                    .font(Theme.edge(12))
                    .foregroundStyle(Color(red: 0.85, green: 0.6, blue: 0.52))
                    .contentTransition(.numericText())
                    .accessibilityIdentifier("lab.scanCounter")
            }
        case .delivered:
            VStack(spacing: 12) {
                Image(systemName: "envelope.fill")
                    .font(.system(size: 40))
                    .foregroundStyle(Color(red: 0.92, green: 0.62, blue: 0.5))
                Text("Sealed and on the shelf. Go tear it open.")
                    .font(Theme.edge(13))
                    .foregroundStyle(Color(red: 0.85, green: 0.6, blue: 0.52))
                Button {
                    leaveLab()
                } label: {
                    Text("Back to the studio")
                        .font(Theme.display(15))
                        .foregroundStyle(Color(red: 0.12, green: 0.04, blue: 0.03))
                        .padding(.horizontal, 22)
                        .padding(.vertical, 11)
                        .background(Color(red: 0.92, green: 0.45, blue: 0.35), in: Capsule())
                }
                .accessibilityIdentifier("lab.backToStudio")
            }
        }
    }

    private var gatherControls: some View {
        VStack(spacing: 12) {
            if negatives.isEmpty {
                Text("Bring in any photos — from your library, or shared\nfrom another app — and develop them your way.")
                    .multilineTextAlignment(.center)
                    .font(Theme.edge(12))
                    .foregroundStyle(Color(red: 0.85, green: 0.6, blue: 0.52))
            } else {
                Text("\(negatives.count) negative\(negatives.count == 1 ? "" : "s") on the bench")
                    .font(Theme.edge(13))
                    .foregroundStyle(Color(red: 0.92, green: 0.62, blue: 0.5))
                    .accessibilityIdentifier("lab.benchCount")

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(FilmStock.catalog) { stock in
                            Button {
                                Haptics.detent()
                                if gate.access.ownsFilm(stock.id) { chosenStock = stock }
                                else { reach(for: stock) }
                            } label: {
                                VStack(spacing: 3) {
                                    LinearGradient(colors: stock.swatch,
                                                   startPoint: .topLeading,
                                                   endPoint: .bottomTrailing)
                                        .frame(width: 48, height: 30)
                                        .clipShape(RoundedRectangle(cornerRadius: 5))
                                        .overlay {
                                            RoundedRectangle(cornerRadius: 5)
                                                .strokeBorder(chosenStock.id == stock.id
                                                              ? Color(red: 0.95, green: 0.5, blue: 0.4)
                                                              : .clear,
                                                              lineWidth: 2.5)
                                        }
                                        .overlay {
                                            if !gate.access.ownsFilm(stock.id) {
                                                Image(systemName: "lock.fill")
                                                    .font(.system(size: 11, weight: .bold))
                                                    .foregroundStyle(.white)
                                                    .shadow(color: .black.opacity(0.8), radius: 2)
                                            }
                                        }
                                    Text(stock.name)
                                        .font(Theme.edge(7.5))
                                        .foregroundStyle(Color(red: 0.85, green: 0.6, blue: 0.52))
                                }
                            }
                            .accessibilityValue(gate.access.ownsFilm(stock.id)
                                                ? (chosenStock.id == stock.id ? "chosen" : "")
                                                : String(localized: "Locked"))
                            .accessibilityIdentifier("lab.stock.\(stock.id)")
                        }
                    }
                    .padding(.horizontal, 24)
                }
                .frame(height: 52)
            }

            HStack(spacing: 12) {
                PhotosPicker(selection: $pickerItems, maxSelectionCount: 12, matching: .images) {
                    Label(negatives.isEmpty ? "Bring photos in" : "Add more",
                          systemImage: "photo.on.rectangle.angled")
                        .font(Theme.display(14))
                        .foregroundStyle(Color(red: 0.12, green: 0.04, blue: 0.03))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(Color(red: 0.92, green: 0.45, blue: 0.35), in: Capsule())
                }
                .accessibilityIdentifier("lab.bringIn")
                if !negatives.isEmpty {
                    Button {
                        if gate.access.ownsFilm(chosenStock.id) { startDeveloping() }
                        else { reach(for: chosenStock) }
                    } label: {
                        Text("Into the developer")
                            .font(Theme.display(14))
                            .foregroundStyle(Color(red: 0.92, green: 0.55, blue: 0.45))
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .overlay(Capsule().strokeBorder(Color(red: 0.85, green: 0.4, blue: 0.3), lineWidth: 1.5))
                    }
                    .accessibilityIdentifier("lab.develop")
                }
            }
        }
        .padding(.horizontal, 20)
    }

    // MARK: The bench

    private func bench(size: CGSize) -> some View {
        ZStack(alignment: .top) {
            // Counter: a top surface and a front, like the shelves
            VStack(spacing: 0) {
                ShelfPlane()
                    .fill(LinearGradient(colors: [Color(red: 0.36, green: 0.22, blue: 0.16),
                                                  Color(red: 0.28, green: 0.16, blue: 0.12)],
                                         startPoint: .top, endPoint: .bottom))
                    .frame(height: 20)
                Rectangle()
                    .fill(LinearGradient(colors: [Color(red: 0.24, green: 0.13, blue: 0.10),
                                                  Color(red: 0.16, green: 0.08, blue: 0.06)],
                                         startPoint: .top, endPoint: .bottom))
                    .frame(height: size.height * 0.20)
            }

            // What's on the bench right now
            Group {
                if stage == .scanning {
                    ScannerBed(thumb: scanIndex < thumbs.count ? thumbs[scanIndex] : nil,
                               sweep: scanSweep)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                } else if stage == .delivered {
                    LabEnvelope()
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                } else {
                    trays(size: size)
                        .transition(.opacity)
                }
            }
            .offset(y: -46)
            .animation(.spring(duration: 0.5), value: stage)
        }
    }

    private func trays(size: CGSize) -> some View {
        HStack(alignment: .bottom, spacing: 14) {
            DipTray(label: "DEV",
                    liquid: Color(red: 0.48, green: 0.21, blue: 0.15),
                    active: stage == .developing)
                .frame(width: size.width * 0.36, height: 84)
                .gesture(agitateGesture(traySize: CGSize(width: size.width * 0.36, height: 84)))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Developer tray")
                .accessibilityIdentifier("lab.devTray")
            DipTray(label: "STOP", liquid: Color(red: 0.36, green: 0.18, blue: 0.14), active: false)
                .frame(width: size.width * 0.24, height: 76)
            DipTray(label: "FIX", liquid: Color(red: 0.31, green: 0.15, blue: 0.13), active: false)
                .frame(width: size.width * 0.24, height: 76)
        }
        .padding(.horizontal, 16)
    }

    private func printLine(size: CGSize) -> some View {
        let count = max(1, min(negatives.count, 6))
        // Each print's peg hangs from an anchor on the wire; the wire is
        // then threaded THROUGH those very anchors, so prints actually
        // connect to it instead of floating below.
        let anchors: [CGPoint] = (0..<count).map { i in
            let t = CGFloat(i + 1) / CGFloat(count + 1)
            return CGPoint(x: t * size.width,
                           y: size.height * 0.24 + sin(t * .pi) * size.height * 0.03)
        }
        // The HangingPrint frame is 86 tall and pivots from its top peg.
        let pegToCenter: CGFloat = 43

        return ZStack {
            Path { p in
                p.move(to: CGPoint(x: -WindowInsets.leading, y: size.height * 0.235))
                for a in anchors { p.addLine(to: a) }
                p.addLine(to: CGPoint(x: size.width + WindowInsets.trailing, y: size.height * 0.235))
            }
            .stroke(Color(white: 0.32), lineWidth: 1.6)
            .allowsHitTesting(false)   // the wire itself is scenery…

            ForEach(0..<count, id: \.self) { i in
                let revealed = revealProgress * Double(count) > Double(i)
                HangingPrint(image: i < thumbs.count ? thumbs[i] : nil,
                             revealed: revealed)
                    // Peg tip overlaps the wire by 2pt so it reads as clipped on.
                    .position(x: anchors[i].x, y: anchors[i].y + pegToCenter - 2)
            }
        }
        // …but the prints answer to a nudge.
    }

    // MARK: Flow

    private func startDeveloping() {
        SoundEngine.shared.play(.boxOpen, volume: 0.6)
        Haptics.advance()
        withAnimation(.spring(duration: 0.4)) { stage = .developing }
        thumbs = Array(repeating: nil, count: negatives.count)
        developed = [:]
        processedCount = 0

        let stock = chosenStock
        let inputs = negatives
        let roll = Roll.labRoll(stock: stock, prints: inputs.count)
        plan = roll
        Task {
            for (i, data) in inputs.enumerated() {
                let frame = roll.frames[i]
                let json = PhotoArchive.identityJSON(roll: roll, frame: frame)
                let result = await Task.detached(priority: .userInitiated) {
                    FilmRenderer.shared.develop(latent: data, isRaw: false, stock: stock,
                                                identityJSON: json)
                }.value
                if let result {
                    developed[frame.index] = result
                    thumbs[i] = await Task.detached {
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
                checkDone()
            }
        }
    }

    private func agitateGesture(traySize: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { value in
                guard stage == .developing else { return }
                if lastAngle == nil { Haptics.beginSlide() }
                Haptics.updateSlide(intensity: 0.22, sharpness: 0.12)
                let center = CGPoint(x: traySize.width / 2, y: traySize.height / 2)
                let angle = atan2(value.location.y - center.y, value.location.x - center.x)
                if let last = lastAngle {
                    var delta = abs(angle - last)
                    if delta > .pi { delta = 2 * .pi - delta }
                    let before = revealProgress
                    agitation = min(1.0, agitation + delta / agitationRadians)
                    if Int(before * 20) != Int(revealProgress * 20) {
                        // Liquid, not paper: the tray answers with a slosh.
                        SoundEngine.shared.play(.slosh, volume: 0.6)
                        Haptics.detent()
                    }
                }
                lastAngle = angle
            }
            .onEnded { _ in
                Haptics.endSlide()
                lastAngle = nil
                checkDone()
            }
    }

    private func checkDone() {
        guard stage == .developing, revealProgress >= 0.999,
              processedCount == negatives.count else { return }
        // `agitation` climbs by finger and nothing else, so reaching 1.0 here
        // is by definition a tray worked all the way round by hand.
        Ledger.shared.record(.trayAgitatedInFull)
        SoundEngine.shared.play(.windThrow, volume: 0.6)
        withAnimation(.spring(duration: 0.5)) { stage = .scanning }
        runScanner()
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
        DispatchQueue.main.asyncAfter(deadline: .now() + Choreo.t(0.15)) {
            scanSweep = true
            SoundEngine.shared.play(.kachunk, volume: 0.4)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + Choreo.t(1.0)) {
            scanIndex += 1
            scanNext()
        }
    }

    private func deliver() {
        if let plan { store.addLabRoll(plan, prints: developed) }
        SoundEngine.shared.play(.stamp)
        Haptics.shutter()
        withAnimation(.spring(duration: 0.5)) { stage = .delivered }
    }
}

// MARK: - Darkroom furniture

/// The safelight fixture: a cone shade with the red bulb under it.
/// Glass on a shelf answers when you knock: a rattle-in-place wobble.
private struct RattleOnTap: ViewModifier {
    @State private var rattling = false

    func body(content: Content) -> some View {
        content
            .rotationEffect(.degrees(rattling ? 3 : 0), anchor: .bottom)
            .contentShape(Rectangle())
            .onTapGesture {
                SoundEngine.shared.play(.jarRattle, volume: 0.7)
                Haptics.soft()
                withAnimation(.spring(duration: 0.5, bounce: 0.7)) { rattling = true }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                    withAnimation(.spring(duration: 0.6, bounce: 0.65)) { rattling = false }
                }
            }
    }
}

private extension View {
    func rattlesWhenTapped() -> some View { modifier(RattleOnTap()) }
}

private struct SafelightLamp: View {
    @State private var flickering = false

    var body: some View {
        VStack(spacing: -2) {
            Rectangle().fill(Color(white: 0.2)).frame(width: 2, height: 22)
            UnevenRoundedRectangle(topLeadingRadius: 3, bottomLeadingRadius: 12,
                                   bottomTrailingRadius: 12, topTrailingRadius: 3)
                .fill(LinearGradient(colors: [Color(red: 0.26, green: 0.12, blue: 0.10),
                                              Color(red: 0.16, green: 0.07, blue: 0.06)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: 58, height: 26)
            Ellipse()
                .fill(Color(red: 1.0, green: 0.28, blue: 0.18))
                .frame(width: 26, height: 12)
                .blur(radius: 3)
                .shadow(color: Color(red: 1, green: 0.2, blue: 0.1), radius: 12)
                .opacity(flickering ? 0.35 : 1)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            // Tapping a glass bulb clinks it, and old filaments complain.
            SoundEngine.shared.play(.clink, volume: 0.55)
            Haptics.soft()
            withAnimation(.easeOut(duration: 0.08)) { flickering = true }
            for (delay, on) in [(0.09, false), (0.16, true), (0.24, false)] {
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                    withAnimation(.easeOut(duration: 0.07)) { flickering = on }
                }
            }
        }
    }
}

private struct ChemBottleTall: View {
    let label: String

    var body: some View {
        VStack(spacing: -1) {
            Capsule().fill(Color(white: 0.16)).frame(width: 12, height: 9)   // cap
            Rectangle().fill(bottleGlass).frame(width: 12, height: 10)       // neck
            UnevenRoundedRectangle(topLeadingRadius: 9, bottomLeadingRadius: 4,
                                   bottomTrailingRadius: 4, topTrailingRadius: 9)
                .fill(bottleGlass)
                .frame(width: 34, height: 46)
                .overlay {
                    // Liquid line
                    VStack {
                        Spacer()
                        Rectangle()
                            .fill(Color(red: 0.55, green: 0.22, blue: 0.15).opacity(0.85))
                            .frame(height: 30)
                    }
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: 9, bottomLeadingRadius: 4,
                                                      bottomTrailingRadius: 4, topTrailingRadius: 9))
                }
                .overlay {
                    Text(label)
                        .font(.system(size: 5.5, weight: .bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .foregroundStyle(Color(red: 0.35, green: 0.2, blue: 0.15))
                        .padding(.horizontal, 3)
                        .padding(.vertical, 2)
                        .background(Color(red: 0.88, green: 0.80, blue: 0.68))
                        .rotationEffect(.degrees(-1.5))
                }
                .overlay(alignment: .leading) {
                    // Glass highlight
                    Capsule().fill(.white.opacity(0.16))
                        .frame(width: 3, height: 32)
                        .padding(.leading, 5)
                }
        }
        .shadow(color: .black.opacity(0.5), radius: 3, y: 2)
    }

    private var bottleGlass: LinearGradient {
        LinearGradient(colors: [Color(red: 0.45, green: 0.26, blue: 0.16),
                                Color(red: 0.30, green: 0.16, blue: 0.10)],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

private struct ChemBottleJug: View {
    var body: some View {
        ZStack(alignment: .topTrailing) {
            UnevenRoundedRectangle(topLeadingRadius: 12, bottomLeadingRadius: 5,
                                   bottomTrailingRadius: 5, topTrailingRadius: 12)
                .fill(LinearGradient(colors: [Color(white: 0.72), Color(white: 0.5)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 38, height: 42)
                .overlay(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.3)).frame(width: 3, height: 28)
                        .padding(.leading, 5)
                }
            Circle()
                .strokeBorder(Color(white: 0.55), lineWidth: 4)
                .frame(width: 14, height: 14)
                .offset(x: -4, y: 6)
        }
        .shadow(color: .black.opacity(0.5), radius: 3, y: 2)
    }
}

private struct ChemBottleJar: View {
    var body: some View {
        VStack(spacing: -1) {
            Capsule().fill(Color(red: 0.6, green: 0.5, blue: 0.35)).frame(width: 24, height: 8)
            RoundedRectangle(cornerRadius: 5)
                .fill(LinearGradient(colors: [Color(red: 0.55, green: 0.38, blue: 0.2).opacity(0.9),
                                              Color(red: 0.38, green: 0.25, blue: 0.12)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: 30, height: 30)
                .overlay(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.2)).frame(width: 2.5, height: 20)
                        .padding(.leading, 4)
                }
        }
        .shadow(color: .black.opacity(0.5), radius: 3, y: 2)
    }
}

/// A developing tray seen from a working angle: shallow basin, rolled rim,
/// chemistry inside with a moving meniscus.
private struct DipTray: View {
    let label: String
    let liquid: Color
    let active: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: !active)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            VStack(spacing: 3) {
                ZStack {
                    // Rolled rim
                    RoundedRectangle(cornerRadius: 9)
                        .fill(LinearGradient(colors: [Color(white: 0.30), Color(white: 0.16)],
                                             startPoint: .top, endPoint: .bottom))
                    // Basin inset
                    RoundedRectangle(cornerRadius: 7)
                        .fill(Color(white: 0.08))
                        .padding(5)
                    // The chemistry, slightly alive
                    RoundedRectangle(cornerRadius: 6)
                        .fill(liquid)
                        .padding(.horizontal, 8)
                        .padding(.top, 10 + (active ? sin(t * 2.4) * 1.5 : 0))
                        .padding(.bottom, 9)
                        .overlay {
                            if active {
                                Ellipse()
                                    .stroke(Color(red: 0.95, green: 0.55, blue: 0.45).opacity(0.3),
                                            lineWidth: 1.3)
                                    .padding(.horizontal, 18 + sin(t * 3) * 6)
                                    .padding(.vertical, 22 + cos(t * 2.6) * 4)
                            }
                            // Meniscus highlight
                            Capsule()
                                .fill(.white.opacity(0.08))
                                .frame(height: 3)
                                .padding(.horizontal, 12)
                                .offset(y: -14)
                        }
                }
                Text(label)
                    .font(.system(size: 8, weight: .bold))
                    .kerning(1.2)
                    .foregroundStyle(Color(red: 0.85, green: 0.62, blue: 0.55))
            }
        }
        .shadow(color: .black.opacity(0.5), radius: 4, y: 3)
    }
}

/// The flatbed scanner, living on the bench.
private struct ScannerBed: View {
    let thumb: UIImage?
    let sweep: Bool

    var body: some View {
        VStack(spacing: 3) {
            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(LinearGradient(colors: [Color(white: 0.20), Color(white: 0.10)],
                                         startPoint: .top, endPoint: .bottom))
                    .frame(width: 260, height: 150)
                RoundedRectangle(cornerRadius: 5)
                    .fill(Color(white: 0.04))
                    .frame(width: 232, height: 122)
                if let thumb {
                    Image(uiImage: thumb)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 224, height: 114)
                }
                // Scan head sweeping
                LinearGradient(colors: [.clear,
                                        Color(red: 0.6, green: 0.9, blue: 1.0).opacity(0.8),
                                        .clear],
                               startPoint: .leading, endPoint: .trailing)
                    .frame(width: 40, height: 126)
                    .offset(x: sweep ? 98 : -98)
                    .animation(.easeInOut(duration: 0.7), value: sweep)
            }
            Text("S C A N")
                .font(.system(size: 8, weight: .bold))
                .kerning(2)
                .foregroundStyle(Color(red: 0.85, green: 0.62, blue: 0.55))
        }
        .shadow(color: .black.opacity(0.5), radius: 5, y: 3)
    }
}

/// The finished envelope, waiting on the bench.
private struct LabEnvelope: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 5)
                .fill(Color(red: 0.87, green: 0.82, blue: 0.72))
                .frame(width: 170, height: 110)
            Path { p in
                p.move(to: .init(x: 0, y: 0))
                p.addLine(to: .init(x: 85, y: 46))
                p.addLine(to: .init(x: 170, y: 0))
            }
            .stroke(Color.black.opacity(0.2), lineWidth: 1)
            .frame(width: 170, height: 110)
            Text("REVELA LAB")
                .font(Theme.edge(10))
                .foregroundStyle(Color(red: 0.45, green: 0.32, blue: 0.22))
                .offset(y: 22)
        }
        .rotationEffect(.degrees(-2))
        .shadow(color: .black.opacity(0.5), radius: 6, y: 4)
    }
}

/// A print pinned to the line with a clip, developing before your eyes.
private struct HangingPrint: View {
    let image: UIImage?
    let revealed: Bool
    @State private var swayAngle: Double = 0

    var body: some View {
        VStack(spacing: -2) {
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
                Color(red: 0.6, green: 0.12, blue: 0.08)
                    .blendMode(.multiply)
                    .opacity(0.35)
            }
            .frame(width: 54, height: 66)
            .clipped()
            .padding(3)
            .background(Color(red: 0.85, green: 0.83, blue: 0.79))
        }
        .rotationEffect(.degrees(1.5 + swayAngle), anchor: .top)
        .shadow(color: .black.opacity(0.5), radius: 3, y: 2)
        .contentShape(Rectangle())
        .onTapGesture {
            // A nudged print pendulums from its clothespin, and the air
            // barely stirs.
            SoundEngine.shared.play(.windSoft, volume: 0.8)
            Haptics.soft()
            withAnimation(.spring(duration: 1.5, bounce: 0.72)) { swayAngle = 9 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                withAnimation(.spring(duration: 1.8, bounce: 0.68)) { swayAngle = 0 }
            }
        }
    }
}
