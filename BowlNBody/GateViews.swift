import DietCore
import SwiftUI

struct GateView<Actions: View>: View {
    let icon: String
    let title: String
    let text: String
    @ViewBuilder var actions: Actions

    var body: some View {
        Page {
            Card {
                Image(systemName: icon).font(.largeTitle).foregroundStyle(Color.brand).accessibilityHidden(true)
                Title(title)
                Text(text).fixedSize(horizontal: false, vertical: true)
            }
            actions
        }
    }
}

extension GateView where Actions == EmptyView {
    init(icon: String, title: String, text: String) {
        self.init(icon: icon, title: title, text: text) { EmptyView() }
    }
}

// Never put a calorie, macro, weight or target on this screen or the ones it opens
struct NoNumbersView: View {
    let profile: Profile
    let onEdit: () -> Void

    var body: some View {
        GateView(icon: "heart", title: "We are glad you are here",
                 text: "You deserve support that fits you. A doctor or dietitian can help you with food in a safe way. "
                    + "You can still use our recipes. They have no nutrition numbers.") {
            if let diet = profile.dietType {
                NavigationLink("See recipes") {
                    RecipeList(recipes: FoodData.bundled.recipes(
                        diet: diet, allergies: Set(profile.allergies), dislikes: Set(profile.dislikes)))
                }
                .buttonStyle(FilledButton())
            } else {
                // The form stopped before the food page, so nothing can be filtered yet
                Button("Choose your diet to see recipes", action: onEdit).buttonStyle(FilledButton())
            }
        }
    }
}

private struct RecipeList: View {
    let recipes: [Recipe]

    var body: some View {
        Page {
            Note("Spice blends differ by brand. Check the label if you have an allergy or follow a Jain diet.")
            if recipes.isEmpty { Text("No recipes fit your food choices yet.") }
            ForEach(recipes) { recipe in
                NavigationLink { RecipeView(recipe: recipe) } label: {
                    Card {
                        HStack {
                            Text(recipe.name).font(.headline).multilineTextAlignment(.leading)
                            Spacer()
                            Image(systemName: "chevron.right").accessibilityHidden(true)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .navigationTitle("Recipes")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct HelpSheet: View {
    let canReport: Bool
    let onReport: () -> Void
    @Environment(\.dismiss) private var dismiss

    private let signs = [
        "Dizziness or fainting",
        "Hair falling out in patches, or heavy shedding for months",
        "Missed periods",
        "Constant tiredness, or feeling cold all the time",
        "Lifts dropping fast week after week",
        "Thinking about food all the time, or binge eating",
    ]

    var body: some View {
        NavigationStack {
            Page {
                Title("Stop and see a doctor if you notice")
                Card {
                    ForEach(signs, id: \.self) { sign in
                        Label(sign, systemImage: "circle.fill").labelStyle(BulletStyle())
                    }
                }
                if canReport {
                    Card {
                        Text("Is food on your mind all the time, or are you binge eating?").font(.headline)
                            .fixedSize(horizontal: false, vertical: true)
                        Note("It happens to many people, and help works. We can hide all the numbers for you.")
                        Button("Yes, hide the numbers") {
                            onReport()
                            dismiss()
                        }
                        .buttonStyle(TonalButton())
                    }
                }
            }
            .navigationTitle("Help")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
    }
}

private struct BulletStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            configuration.icon.font(.system(size: 7)).foregroundStyle(Color.brand)
            configuration.title.fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}
