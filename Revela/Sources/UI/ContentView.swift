import SwiftUI

/// Root: film in the camera puts you behind the finder; otherwise you're in
/// the kitchen, where the fridge and the shelf live.
struct ContentView: View {
    @EnvironmentObject private var store: RollStore
    @StateObject private var camera = CameraController()
    @ObservedObject private var lab = LabRouter.shared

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
        .fullScreenCover(item: $store.mailOffRoll) { roll in
            DropOffView(roll: roll)
        }
        .fullScreenCover(isPresented: $lab.isOpen) {
            LabView()
        }
        .onAppear {
            // The camera session waits for the camera screen — no early
            // permission prompt, no hot sensor in the kitchen.
            SoundEngine.shared.prepare()
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-showDropOff") {
                var demo = Roll.new(stock: FilmStock.catalog[4], capacity: 24,
                                    honest: true, audioMode: .silent, service: .rush)
                demo.status = .atLab(ready: Date().addingTimeInterval(3600))
                demo.frames = (1...12).map {
                    Frame(id: UUID(), index: $0, capturedAt: Date(), isRaw: false)
                }
                store.mailOffRoll = demo
            }
            #endif
        }
    }
}
