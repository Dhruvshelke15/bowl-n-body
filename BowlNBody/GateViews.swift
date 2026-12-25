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

// Swaps are left out: some name blocked foods or mention calories
private struct RecipeView: View {
    let recipe: Recipe

    var body: some View {
        Page {
            Title(recipe.name)
            Note("Makes \(recipe.servings). Takes about \(recipe.totalMinutes) minutes.")
            Card {
                Text("Ingredients").font(.headline)
                ForEach(recipe.ingredients, id: \.foodId) { item in
                    Text("\(FoodData.bundled.foods[item.foodId]?.name ?? item.foodId): \(item.grams.formatted()) g")
                }
                if !recipe.spices.isEmpty { Text("Spices: \(recipe.spices.formatted(.list(type: .and)))") }
                if !recipe.checkLabels.isEmpty {
                    Note("Check the label on \(recipe.checkLabels.formatted(.list(type: .and))). Some brands add onion, garlic or wheat.")
                }
            }
            Card {
                Text("Steps").font(.headline)
                ForEach(Array(recipe.steps.enumerated()), id: \.offset) { index, step in
                    Text("\(index + 1). \(step)").fixedSize(horizontal: false, vertical: true)
                }
            }
            if !recipe.safety.isEmpty {
                Card {
                    Text("Food safety").font(.headline)
                    ForEach(recipe.safety, id: \.self) { Text($0).fixedSize(horizontal: false, vertical: true) }
                }
            }
        }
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
