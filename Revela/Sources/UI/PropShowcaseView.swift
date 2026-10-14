#if DEBUG
import SwiftUI

/// `-showProps`: every constructed prop on one screen, so geometry and
/// shading can be iterated against screenshots without touring the app.
struct PropShowcaseView: View {
    @Environment(\.dismiss) private var dismiss

    private var demoOpened: Roll {
        var r = Roll.new(stock: FilmStock.catalog[1], capacity: 24,
                         honest: true, audioMode: .silent, service: .rush)
        r.status = .developed
        r.opened = true
        r.frames = (1...8).map { Frame(id: UUID(), index: $0, capturedAt: Date(), isRaw: false) }
        return r
    }
    private var demoWaiting: Roll {
        var r = Roll.new(stock: FilmStock.catalog[3], capacity: 24,
                         honest: true, audioMode: .silent, service: .sendAway)
        r.status = .atLab(ready: Date().addingTimeInterval(86_400))
        return r
    }
    private var demoReady: Roll {
        var r = Roll.new(stock: FilmStock.catalog[5], capacity: 24,
                         honest: true, audioMode: .silent, service: .rush)
        r.status = .developed
        r.opened = false
        return r
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                Text("PROPS")
                    .font(Theme.display(20))
                    .foregroundStyle(Theme.paper)
                    .padding(.top, 60)

                // Film boxes + canister, at fridge scale
                row("film boxes + canister") {
                    HStack(alignment: .bottom, spacing: 18) {
                        FilmBoxView(stock: FilmStock.catalog[0])
                        FilmBoxView(stock: FilmStock.catalog[4])
                        CanisterTopDown(stock: FilmStock.catalog[4])
                    }
                }

                // A real shelf row: everything must SIT on the plank
                row("shelf seating") {
                    VStack(spacing: 0) {
                        HStack(alignment: .bottom, spacing: 8) {
                            PhotoBoxView(roll: demoOpened)
                            ShelfEnvelopeView(roll: demoWaiting,
                                              ready: Date().addingTimeInterval(86_400))
                            ShelfEnvelopeView(roll: demoReady, isReady: true)
                        }
                        .padding(.bottom, -14)
                        .zIndex(1)
                        WoodPlank()
                        HStack(alignment: .bottom, spacing: 8) {
                            HourglassTimer(progress: 0.55, pinCallout: true)
                            HourglassTimer(progress: 0.55,
                                           ready: Date().addingTimeInterval(50),
                                           pinCallout: true)
                            ShelfCalendarView(roll: demoWaiting,
                                              ready: Date().addingTimeInterval(86_400))
                            Spacer().frame(width: 100)
                        }
                        .padding(.bottom, -14)
                        .zIndex(1)
                        WoodPlank()
                    }
                    .padding(.horizontal, 14)
                }

                // The lab door, on its own patch of floor
                row("lab door") {
                    LabDoor().scaleEffect(0.85).frame(height: 290)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.bottom, 60)
        }
        .background(Theme.darkroom.ignoresSafeArea())
        .overlay(alignment: .topTrailing) {
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .foregroundStyle(Theme.silver)
                    .padding(14)
            }
            .padding(.top, 46)
            .clearOfStatusColumn()
        }
    }

    private func row(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(spacing: 12) {
            Text(title)
                .font(Theme.edge(10))
                .foregroundStyle(Theme.silver.opacity(0.7))
            content()
        }
    }
}
#endif
