import SwiftUI

/// The instruction manual booklet — found by long-pressing the REVELA badge
/// on the fridge, the way real manuals live in the drawer nobody opens.
/// Quiet settings live between the care instructions.
struct ManualView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var household = PetHousehold.shared
    @ObservedObject private var radio = RadioState.shared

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
                    Text("Keep film refrigerated. Load with clean hands. An honest roll cannot be unloaded — that is not a defect.")
                }

                section("2 · THE HOUSEHOLD") {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Animals are drawn to studios where film gets developed. Should you prefer to work alone:")

                        Toggle(isOn: $household.dogsEnabled) {
                            Text("Dogs about the studio")
                                .font(Theme.display(14))
                        }
                        .tint(Theme.stopBath)

                        Toggle(isOn: $household.catsEnabled) {
                            Text("Cats on the shelves")
                                .font(Theme.display(14))
                        }
                        .tint(Theme.stopBath)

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

                section("3 · THE RADIO") {
                    Text("The radio on the shelf controls the music. Tap it. The dial lamp tells you which way it went. It moves around the shelf occasionally, as radios do.")
                }

                section("4 · DEVELOPING") {
                    Text("Rush service takes an hour. Overnight takes a night. Send-away takes three days and is worth it. The lab has never lost a roll, and never will — that is a promise, not a boast.")
                }

                section("5 · CARE OF PRINTS") {
                    Text("Prints live in boxes on the shelf. Flick through them like you mean it; they are made of sturdier stuff than pixels. The projector is for evenings with people you like.")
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
            .padding(14)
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
