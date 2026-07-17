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
            camera.start()
            SoundEngine.shared.prepare()
        }
    }
}
