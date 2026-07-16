import SwiftUI

/// The shelf: every roll you've shot — at the lab, or developed and ready to relive.
struct ShelfView: View {
    @EnvironmentObject private var store: RollStore
    @Environment(\.dismiss) private var dismiss

    private var shelfRolls: [Roll] {
        store.rolls.filter { $0.status != .loaded }
    }

    var body: some View {
        NavigationStack {
            Group {
                if shelfRolls.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "tray")
                            .font(.system(size: 36))
                            .foregroundStyle(Theme.silver.opacity(0.5))
                        Text("Nothing on the shelf yet.\nFinish a roll and it lands here.")
                            .multilineTextAlignment(.center)
                            .font(Theme.edge(13))
                            .foregroundStyle(Theme.silver)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        VStack(spacing: 14) {
                            ForEach(shelfRolls) { roll in
                                RollCard(roll: roll)
                            }
                        }
                        .padding(16)
                    }
                }
            }
            .background(Theme.darkroom)
            .navigationTitle("The Shelf")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                #if DEBUG
                ToolbarItem(placement: .primaryAction) {
                    Button("Lab magic") { store.labMagic() }
                        .font(Theme.edge(11))
                }
                #endif
            }
        }
        .preferredColorScheme(.dark)
    }
}

struct RollCard: View {
    @EnvironmentObject private var store: RollStore
    let roll: Roll

    var body: some View {
        switch roll.status {
        case .atLab(let ready):
            atLab(ready: ready)
        case .developed:
            NavigationLink {
                RollDetailView(roll: roll)
            } label: {
                developed
            }
            .buttonStyle(.plain)
        case .loaded:
            EmptyView()
        }
    }

    private func atLab(ready: Date) -> some View {
        HStack(spacing: 14) {
            Image(systemName: store.developingRollIDs.contains(roll.id)
                  ? "drop.circle" : "envelope")
                .font(.system(size: 26))
                .foregroundStyle(Theme.amber)
                .frame(width: 56, height: 56)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 3) {
                Text("\(roll.stock.name) · \(roll.shotsUsed) frames")
                    .font(Theme.display(16))
                    .foregroundStyle(Theme.paper)
                if store.developingRollIDs.contains(roll.id) {
                    Text("In the bath…")
                        .font(Theme.edge(12))
                        .foregroundStyle(Theme.amber)
                } else if Date() < ready {
                    Text("At the lab — ready \(ready.formatted(date: .abbreviated, time: .shortened))")
                        .font(Theme.edge(12))
                        .foregroundStyle(Theme.silver)
                } else {
                    Text("Ready — opening the envelope…")
                        .font(Theme.edge(12))
                        .foregroundStyle(Theme.amber)
                }
            }
            Spacer()
        }
        .padding(12)
        .background(Theme.surface.opacity(0.6), in: RoundedRectangle(cornerRadius: 10))
        .onAppear { store.developIfReady() }
    }

    private var developed: some View {
        HStack(spacing: 14) {
            RollThumbnail(roll: roll)
                .frame(width: 56, height: 56)
                .clipShape(RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 3) {
                Text("\(roll.stock.name) · \(roll.shotsUsed) frames")
                    .font(Theme.display(16))
                    .foregroundStyle(Theme.paper)
                Text(roll.loadedAt.formatted(date: .abbreviated, time: .omitted))
                    .font(Theme.edge(12))
                    .foregroundStyle(Theme.silver)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .foregroundStyle(Theme.silver.opacity(0.5))
        }
        .padding(12)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 10))
    }
}

struct RollThumbnail: View {
    @EnvironmentObject private var store: RollStore
    let roll: Roll
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Theme.surface
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            }
        }
        .task {
            guard image == nil, let first = roll.frames.first else { return }
            let url = store.frameURL(roll, index: first.index)
            image = await Task.detached {
                ImageLoading.downsampled(url: url, maxDimension: 120)
            }.value
        }
    }
}

/// Reveal day: the developed frames, full screen on tap.
struct RollDetailView: View {
    @EnvironmentObject private var store: RollStore
    let roll: Roll

    private let columns = [GridItem(.adaptive(minimum: 110), spacing: 4)]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(roll.frames) { frame in
                    NavigationLink {
                        FrameView(roll: roll, frame: frame)
                    } label: {
                        FrameThumb(roll: roll, frame: frame)
                    }
                }
            }
            .padding(8)
        }
        .background(Theme.darkroom)
        .navigationTitle("\(roll.stock.name) · \(roll.loadedAt.formatted(date: .abbreviated, time: .omitted))")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct FrameThumb: View {
    @EnvironmentObject private var store: RollStore
    let roll: Roll
    let frame: Frame
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Rectangle().fill(Theme.surface)
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .clipped()
        .overlay(alignment: .bottomTrailing) {
            Text(String(format: "%02d", frame.index))
                .font(Theme.edge(9))
                .foregroundStyle(Theme.amber)
                .padding(3)
        }
        .task {
            guard image == nil else { return }
            let url = store.frameURL(roll, index: frame.index)
            image = await Task.detached {
                ImageLoading.downsampled(url: url, maxDimension: 220)
            }.value
        }
    }
}

struct FrameView: View {
    @EnvironmentObject private var store: RollStore
    let roll: Roll
    let frame: Frame
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
            } else {
                ProgressView().tint(Theme.amber)
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                // Share the full-resolution developed file, not the
                // screen-sized preview bitmap.
                ShareLink(item: store.frameURL(roll, index: frame.index),
                          preview: SharePreview("\(roll.stock.name) · frame \(frame.index)"))
            }
        }
        .task {
            let url = store.frameURL(roll, index: frame.index)
            image = await Task.detached {
                ImageLoading.downsampled(url: url, maxDimension: 1400)
            }.value
        }
    }
}
