import SwiftUI

import MillerKit
/// The instruction manual booklet — found by long-pressing the REVELA badge
/// on the fridge, the way real manuals live in the drawer nobody opens.
/// Quiet settings live between the care instructions.
struct ManualView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: RollStore
    @ObservedObject private var household = PetHousehold.shared
    @ObservedObject private var radio = RadioState.shared
    @State private var saveToPhotos = PhotoArchive.saveToPhotosEnabled
    @State private var autoReload = RollStore.autoReloadEnabled
    @State private var restoring = false
    @State private var restoreStatus = ""
    @ObservedObject private var ledger = Ledger.shared
    @State private var showLedger = false
    @State private var showSuite = false
    @State private var showCounter = false
    private let gate = RevelaGate.shared
    private let suite = SuiteMembership.shared

    private let paper = Color(red: 0.93, green: 0.90, blue: 0.82)
    private let ink = Color(red: 0.24, green: 0.20, blue: 0.16)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                // Cover block
                VStack(spacing: 6) {
                    Text("REVELA")
                        .font(Theme.display(30))
                    Text("OWNER'S MANUAL")
                        .font(Theme.edge(12))
                        .kerning(3)
                    Text("Model No. 1974 · Read before operating")
                        .font(Theme.edge(9))
                        .foregroundStyle(ink.opacity(0.55))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 26)
                .overlay(Rectangle().frame(height: 2).foregroundStyle(ink), alignment: .bottom)

                section("1 · LOADING") {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Keep film refrigerated. Load with clean hands. An honest roll cannot be unloaded — that is not a defect.")

                        Toggle(isOn: $autoReload) {
                            Text("Reload my usual roll on launch")
                                .font(Theme.display(14))
                        }
                        .tint(Theme.stopBath)
                        .accessibilityIdentifier("manual.autoReload")
                        .onChange(of: autoReload) { _, on in
                            RollStore.autoReloadEnabled = on
                            if on { store.autoReloadIfWanted() }
                        }
                        Text("Opens straight to the finder with a fresh roll of whatever you loaded last. Until the first exposure, picking a different box from the fridge swaps the roll — after that, it's film.")
                            .font(.system(size: 12))
                            .foregroundStyle(ink.opacity(0.65))
                    }
                }

                section("2 · THE ARCHIVE") {
                    VStack(alignment: .leading, spacing: 14) {
                        Toggle(isOn: $saveToPhotos) {
                            Text("Deliver prints to the Photos library")
                        }
                        .accessibilityIdentifier("manual.saveToPhotos")
                        .onChange(of: saveToPhotos) { _, on in
                            PhotoArchive.saveToPhotosEnabled = on
                        }
                        Text("Every delivered print carries its roll and frame inside its own metadata. On a new phone, this button reads the Revela album and puts every box back on the shelf.")
                            .font(.system(size: 12))
                            .foregroundStyle(ink.opacity(0.65))
                        Button {
                            guard !restoring else { return }
                            restoring = true
                            restoreStatus = "Looking for the album…"
                            Task {
                                _ = await PhotoArchive.restore(into: store) { status in
                                    restoreStatus = status
                                }
                                restoring = false
                            }
                        } label: {
                            HStack {
                                if restoring { ProgressView().controlSize(.small) }
                                Text(restoring ? "Restoring…" : "Restore boxes from Photos")
                                    .font(Theme.edge(12))
                            }
                        }
                        .buttonStyle(.bordered)
                        .tint(ink)
                        .accessibilityIdentifier("manual.restore")
                        if !restoreStatus.isEmpty {
                            Text(restoreStatus)
                                .font(.system(size: 11))
                                .foregroundStyle(ink.opacity(0.6))
                        }
                    }
                }

                section("3 · THE HOUSEHOLD") {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Animals are drawn to studios where film gets developed. Should you prefer to work alone:")

                        Toggle(isOn: $household.dogsEnabled) {
                            Text("Dogs about the studio")
                                .font(Theme.display(14))
                        }
                        .tint(Theme.stopBath)
                        .accessibilityIdentifier("manual.dogs")

                        Toggle(isOn: $household.catsEnabled) {
                            Text("Cats on the shelves")
                                .font(Theme.display(14))
                        }
                        .tint(Theme.stopBath)
                        .accessibilityIdentifier("manual.cats")

                        if !household.ownedDogs.isEmpty || !household.ownedCats.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("REGISTERED TO THIS HOUSEHOLD:")
                                    .font(Theme.edge(9))
                                    .foregroundStyle(ink.opacity(0.55))
                                ForEach(household.ownedDogs) { dog in
                                    Text("🐕  \(dog.displayName)")
                                        .font(.custom("Noteworthy-Bold", size: 13))
                                }
                                ForEach(household.ownedCats) { cat in
                                    Text("🐈  \(cat.displayName)")
                                        .font(.custom("Noteworthy-Bold", size: 13))
                                }
                            }
                            .padding(.top, 4)
                        }
                    }
                }

                section("4 · THE RADIO") {
                    Text("The radio on the shelf controls the music. Tap it. The dial lamp tells you which way it went. It moves around the shelf occasionally, as radios do.")
                }

                section("5 · DEVELOPING") {
                    Text("Rush service takes an hour. Overnight takes a night. Send-away takes three days and is worth it. The lab has never lost a roll, and never will — that is a promise, not a boast.")
                }

                section("6 · CARE OF PRINTS") {
                    Text("Prints live in boxes on the shelf. Flick through them like you mean it; they are made of sturdier stuff than pixels. The projector is for evenings with people you like.")
                }

                section("7 · THE LEDGER") {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("A book is kept in the darkroom. It records what you have actually done with this camera — rolls developed, frames printed, stocks tried — and it does not forget when you throw a box away.")
                        Button {
                            showLedger = true
                        } label: {
                            HStack(spacing: 8) {
                                Text("Open the darkroom ledger")
                                    .font(Theme.edge(12))
                                Text("\(ledger.earnedCount)/\(Achievement.catalog.count)")
                                    .font(Theme.edge(11))
                                    .monospacedDigit()
                                    .opacity(0.7)
                            }
                        }
                        .buttonStyle(.bordered)
                        .tint(ink)
                        .accessibilityIdentifier("manual.ledger")
                        Text("The ledger is written and read on this device only. There is no account behind it, nothing is uploaded, and no other person or company is ever told what it says.")
                            .font(.system(size: 12))
                            .foregroundStyle(ink.opacity(0.65))
                    }
                }

                // Uses the booklet's own `section()` helper and the Rows
                // variants so the shared kit inherits Revela's paper styling
                // rather than dropping a stock Form section into it.
                section("Write to the darkroom") {
                    SupportRows(app: .revela)
                }

                section("If Revela earned it") {
                    LoveThisAppRows(app: .revela)
                }

                section("THE FILM COUNTER") {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(gate.hasAnswer && gate.access.hasEverything
                             ? "Every film, the darkroom and the fast lab are yours, now and later."
                             : "Your first film is free. Here is where the others come from, along with the darkroom and a faster lab.")
                        Button {
                            showCounter = true
                        } label: {
                            Text("Visit the film counter")
                                .font(Theme.edge(12))
                        }
                        .buttonStyle(.bordered)
                        .tint(ink)
                        .accessibilityIdentifier("manual.counter")
                    }
                }

                // Only once the App Store has listed the plans, or one is owned.
                if suite.showsEntry {
                    section("MILLER SUITE") {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Optional plans that include everything in Revela and unlock paid features in my other apps.")
                            Button {
                                showSuite = true
                            } label: {
                                Text("See the Miller Suite plans")
                                    .font(Theme.edge(12))
                            }
                            .buttonStyle(.bordered)
                            .tint(ink)
                            .accessibilityIdentifier("manual.suite")
                        }
                    }
                }

                // The booklet carried no version or privacy row at all.
                // AboutRows is the container-agnostic variant, so it inherits
                // the paper styling here the same way SupportRows does above.
                section("8 · COLOPHON") {
                    AboutRows(app: .revela)
                }

                Text("No. 001 · Printed where the light is safe")
                    .font(Theme.edge(8))
                    .foregroundStyle(ink.opacity(0.4))
                    .frame(maxWidth: .infinity)
                    .padding(.top, 16)
            }
            .padding(26)
            .foregroundStyle(ink)
        }
        .background(
            ZStack {
                paper
                Speckle(density: 500, lightAlpha: 0.15, darkAlpha: 0.04, seed: 0xB00C)
            }
            .ignoresSafeArea()
        )
        .overlay(alignment: .topTrailing) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(ink.opacity(0.6))
                    .padding(10)
                    .background(ink.opacity(0.08), in: Circle())
            }
            .accessibilityLabel("Close the manual")
            .accessibilityIdentifier("manual.close")
            .padding(14)
            .clearOfStatusColumn()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("manual.root")
        .sheet(isPresented: $showLedger) { LedgerView() }
        .sheet(isPresented: $showSuite) { RevelaPlansView(focus: .plans) }
        .sheet(isPresented: $showCounter) { RevelaPlansView() }
        .task {
            await RevelaShop.shared.refresh()
            await suite.loadPlans()
        }
        .preferredColorScheme(.light)
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(Theme.edge(11))
                .kerning(1.5)
                .foregroundStyle(ink.opacity(0.65))
            content()
                .font(.system(size: 14.5))
                .lineSpacing(3)
        }
    }
}
