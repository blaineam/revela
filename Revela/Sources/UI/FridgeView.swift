import SwiftUI

/// The fridge: browse the stocks, pick a box, load the camera.
struct FridgeView: View {
    @EnvironmentObject private var store: RollStore
    @Environment(\.dismiss) private var dismiss

    @State private var selected: FilmStock?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Pick a box. Every stock is the real recipe —\nexpose it the way it was meant to be exposed.")
                        .font(Theme.edge(12))
                        .foregroundStyle(Theme.silver)
                        .padding(.horizontal, 20)

                    ForEach(FilmStock.catalog) { stock in
                        Button {
                            selected = stock
                            Haptics.detent()
                        } label: {
                            FilmBoxRow(stock: stock)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 16)
            }
            .background(Theme.darkroom)
            .navigationTitle("The Fridge")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .sheet(item: $selected) { stock in
                LoadRollSheet(stock: stock) {
                    selected = nil
                    dismiss()
                }
                .presentationDetents([.medium])
            }
        }
        .preferredColorScheme(.dark)
    }
}

struct FilmBoxRow: View {
    let stock: FilmStock

    var body: some View {
        HStack(spacing: 14) {
            LinearGradient(colors: stock.swatch, startPoint: .topLeading, endPoint: .bottomTrailing)
                .frame(width: 64, height: 64)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.black.opacity(0.4)))

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(stock.name)
                        .font(Theme.display(17))
                        .foregroundStyle(Theme.paper)
                    Text("\(stock.year) · ISO \(stock.iso)")
                        .font(Theme.edge(11))
                        .foregroundStyle(Theme.amber)
                }
                Text(stock.blurb)
                    .font(.system(size: 13))
                    .foregroundStyle(Theme.silver)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            Spacer()
        }
        .padding(12)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 10))
        .padding(.horizontal, 16)
    }
}

/// Choose length and covenant, then thread the leader.
struct LoadRollSheet: View {
    @EnvironmentObject private var store: RollStore
    let stock: FilmStock
    let onLoaded: () -> Void

    @State private var capacity = 24
    @State private var honest = true
    @State private var service: LabService = .rush

    var body: some View {
        VStack(spacing: 22) {
            Capsule().fill(Theme.silver.opacity(0.4)).frame(width: 40, height: 4).padding(.top, 10)

            Text("Load \(stock.name)")
                .font(Theme.display(22))
                .foregroundStyle(Theme.paper)

            Picker("Exposures", selection: $capacity) {
                Text("12").tag(12)
                Text("24").tag(24)
                Text("36").tag(36)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 24)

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
            .padding(.horizontal, 24)

            if honest {
                Picker("Service", selection: $service) {
                    ForEach(LabService.allCases) { tier in
                        Text(tier.label).tag(tier)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 24)
            }

            Button {
                store.loadRoll(stock: stock, capacity: capacity, honest: honest, service: service)
                Haptics.advance()
                onLoaded()
            } label: {
                Text("Thread the leader")
                    .font(Theme.display(17))
                    .foregroundStyle(Theme.darkroom)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Theme.amber, in: Capsule())
            }
            .padding(.horizontal, 24)

            Spacer()
        }
        .background(Theme.darkroom)
        .preferredColorScheme(.dark)
    }
}
