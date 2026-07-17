import SwiftUI

#if DEBUG
/// Debug-only: every pose at poster size, for screenshot review.
struct PetShowcaseView: View {
    var body: some View {
        ZStack {
            Color(red: 0.3, green: 0.3, blue: 0.32).ignoresSafeArea()
            VStack(spacing: 30) {
                HStack(spacing: 30) {
                    labeled("dog walk") {
                        RoamingPoser(kind: .dogWalking)
                    }
                    labeled("dog sit") {
                        RoamingPoser(kind: .dogSitting)
                    }
                }
                HStack(spacing: 30) {
                    labeled("cat walk") {
                        RoamingPoser(kind: .catWalking)
                    }
                    labeled("cat sit") {
                        RoamingPoser(kind: .catSitting)
                    }
                }
            }
        }
    }

    private func labeled(_ text: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(spacing: 8) {
            content()
                .scaleEffect(1.9)
                .frame(width: 175, height: 205)
            Text(text).font(Theme.edge(11)).foregroundStyle(.white)
        }
    }
}

/// Renders the real figures in fixed poses.
struct RoamingPoser: View {
    enum Kind { case dogWalking, dogSitting, catWalking, catSitting }
    let kind: Kind

    var body: some View {
        switch kind {
        case .dogWalking:
            DebugDog(walking: true, sitting: false)
        case .dogSitting:
            DebugDog(walking: false, sitting: true)
        case .catWalking:
            DebugCat(walking: true, sitting: false)
        case .catSitting:
            DebugCat(walking: false, sitting: true)
        }
    }
}
#endif
