import SwiftUI

/// Root: film in the camera puts you behind the finder; otherwise you're in
/// the kitchen, where the fridge and the shelf live.
struct ContentView: View {
    @EnvironmentObject private var store: RollStore
    @StateObject private var camera = CameraController()
    @ObservedObject private var lab = LabRouter.shared
    @State private var showPetShowcase = false
    @State private var showPropShowcase = false
    @State private var showProjectionDemo = false
    @State private var theaterRoll: Roll?
    @State private var envelopeDemo: Roll?
    @State private var showLedger = false

    var body: some View {
        Group {
            if let roll = store.currentRoll {
                CameraView(camera: camera, roll: roll)
                    .transition(.opacity)
            } else {
                KitchenView()
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.35), value: store.currentRoll?.id)
        .onChange(of: store.currentRoll?.id) { _, rollID in
            // Behind the finder the room is gone — stop paying for its motion.
            if rollID == nil { ParallaxMotion.shared.resume() }
            else { ParallaxMotion.shared.pause() }
        }
        .fullScreenCover(item: $store.mailOffRoll) { roll in
            DropOffView(roll: roll)
        }
        .fullScreenCover(isPresented: $lab.isOpen,
                         onDismiss: { LabRouter.shared.labDidDismiss() }) {
            LabView()
                .environmentObject(store)
        }
        #if DEBUG
        .fullScreenCover(isPresented: $showPetShowcase) {
            PetShowcaseView()
        }
        .fullScreenCover(isPresented: $showPropShowcase) {
            PropShowcaseView()
        }
        .fullScreenCover(isPresented: $showProjectionDemo) {
            ProjectorScreenView()
        }
        .fullScreenCover(item: $theaterRoll) { roll in
            ProjectorView(roll: roll)
                .environmentObject(store)
        }
        .fullScreenCover(item: $envelopeDemo) { roll in
            EnvelopeRevealView(roll: roll, onOpened: {})
                .environmentObject(store)
        }
        .fullScreenCover(isPresented: $showLedger) { LedgerView() }
        #endif
        // Something newly filed says so in Revela's own hand — a card on
        // stationery, not a system banner. Never over the finder: a stamp
        // must not interrupt a shot.
        .overlay(alignment: .top) {
            if store.currentRoll == nil { LedgerStampCard() }
        }
        .overlay(alignment: .top) {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-probeGroup") {
                Text(FileManager.default.containerURL(
                    forSecurityApplicationGroupIdentifier: "group.com.blaineam.revela")?.path ?? "GROUP NIL")
                    .font(.system(size: 10)).foregroundStyle(.red)
                    .background(.white).padding(.top, 60)
            }
            #endif
        }
        .onAppear {
            // The camera session waits for the camera screen — no early
            // permission prompt, no hot sensor in the kitchen.
            SoundEngine.shared.prepare()
            // Anyone who was here before the ledger existed gets it opened
            // from what is still genuinely on the shelf — once, quietly.
            Ledger.shared.seedFromExistingShelf(
                store.rolls,
                labUnlocked: UserDefaults.standard.bool(forKey: "labUnlockedOnce"),
                pets: PetHousehold.shared.ownedDogs.count + PetHousehold.shared.ownedCats.count)
            // Anything the share extension dropped off overnight comes in
            // with us (scenePhase onChange misses the LAUNCH transition).
            LabRouter.shared.drainSharedInbox()
            // The express lane: yesterday's stock, loaded before you sit
            // down — for the mornings nostalgia can wait.
            store.autoReloadIfWanted()
            // Resize freely on iPad — any aspect ratio above a sane floor.
            for scene in UIApplication.shared.connectedScenes {
                (scene as? UIWindowScene)?.sizeRestrictions?.minimumSize =
                    CGSize(width: 400, height: 560)
            }
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-showPets") {
                showPetShowcase = true
            }
            if ProcessInfo.processInfo.arguments.contains("-showProps") {
                showPropShowcase = true
            }
            if ProcessInfo.processInfo.arguments.contains("-showProjection") {
                ProjectionState.shared.show(image: UIImage(named: "FinderDemo"),
                                            player: nil, caption: "")
                showProjectionDemo = true
            }
            // The screenshot pipeline's scenes
            ScreenshotStage.seed(into: store)
            switch ScreenshotStage.route {
            case "lab":
                let prints = ScreenshotStage.demoPrints
                if !prints.isEmpty {
                    LabRouter.shared.handedIn = Array(prints.prefix(3))
                    LabRouter.shared.open()
                }
            case "envelope":
                envelopeDemo = ScreenshotStage.demoEnvelope(in: store)
            case "ledger":
                showLedger = true
            case "theater":
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    theaterRoll = ScreenshotStage.demoBox(in: store)
                }
            default:
                break
            }
            if ProcessInfo.processInfo.arguments.contains("-showLedger") {
                showLedger = true
            }
            if ProcessInfo.processInfo.arguments.contains("-showDropOff") {
                var demo = Roll.new(stock: FilmStock.catalog[4], capacity: 24,
                                    honest: true, audioMode: .silent, service: .rush)
                demo.status = .atLab(ready: Date().addingTimeInterval(3600))
                demo.frames = (1...12).map {
                    Frame(id: UUID(), index: $0, capturedAt: Date(), isRaw: false)
                }
                store.mailOffRoll = demo
            }
            if ProcessInfo.processInfo.arguments.contains("-showEnvelope") {
                var demo = Roll.new(stock: FilmStock.catalog[4], capacity: 24,
                                    honest: true, audioMode: .silent, service: .rush)
                demo.status = .developed
                demo.frames = (1...3).map {
                    Frame(id: UUID(), index: $0, capturedAt: Date(), isRaw: false)
                }
                envelopeDemo = demo
            }
            #endif
        }
        .onOpenURL { url in
            // The share extension knocks (revela://lab): straight to the
            // darkroom with whatever it just dropped in the night slot.
            if url.scheme == "revela" {
                LabRouter.shared.drainSharedInbox()
            }
        }
    }
}
