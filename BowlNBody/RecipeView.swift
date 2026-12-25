import DietCore
import SwiftUI

// A planned meal: the dish, its numbers and what goes with it
struct MealDetail: View {
    let week: Week
    let ref: MealRef

    var body: some View {
        let meal = week.days[ref]
        let batch = week.days.batch(of: ref)
        let cookNow = batch.reduce(0) { $0 + week.days[$1].servings }
        if let recipe = meal.recipe {
            RecipeView(recipe: recipe, servings: week.days.isLeftover(ref) ? meal.servings : cookNow) {
                Card {
                    Text("Your \(ref.slot.title.lowercased())").font(.headline)
                    Text(meal.macros.line).fixedSize(horizontal: false, vertical: true)
                    Text("Fat \(Int(meal.macros.fat.rounded())) g")
                    Text("Your part: \(servingText(meal.servings))")
                    if !meal.sideText.isEmpty { Text(meal.sideText).fixedSize(horizontal: false, vertical: true) }
                    if week.days.isLeftover(ref) {
                        Note("Already cooked. Keep it in the fridge and heat it until steaming.")
                    } else if batch.count > 1 {
                        Note("Cook \(servingText(cookNow)) now. It covers \(batch.count) meals.")
                    }
                }
            }
        } else {
            Page {
                Title(meal.title)
                Card {
                    ForEach(meal.sides, id: \.foodId) { Text("\(foodName($0.foodId)): \(grams($0.grams))") }
                }
                Card {
                    Text(meal.macros.line).fixedSize(horizontal: false, vertical: true)
                    Text("Fat \(Int(meal.macros.fat.rounded())) g")
                }
            }
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

func servingText(_ value: Double) -> String {
    "\(value.formatted(.number.precision(.fractionLength(0...2)))) \(value == 1 ? "serving" : "servings")"
}

// Has no nutrition numbers of its own, so people with numbers hidden can use it.
// Recipe swaps are left out: some name blocked foods or mention calories
struct RecipeView<Extra: View>: View {
    let recipe: Recipe
    @State private var servings: Double
    private let extra: Extra

    init(recipe: Recipe, servings: Double, @ViewBuilder extra: () -> Extra) {
        self.recipe = recipe
        _servings = State(initialValue: servings)
        self.extra = extra()
    }

    var body: some View {
        Page {
            Title(recipe.name)
            Note("Takes about \(recipe.totalMinutes) minutes.")
            extra
            Card {
                Text("Ingredients").font(.headline)
                Stepper("Makes \(servingText(servings))", value: $servings, in: 0.5...12, step: 0.25)
                    .accessibilityIdentifier("servings")
                ForEach(recipe.ingredients, id: \.foodId) { item in
                    Text("\(foodName(item.foodId)): \(amount(item.grams * servings / Double(recipe.servings)))")
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("ingredient")
                }
                if !recipe.spices.isEmpty { Text("Spices: \(recipe.spices.formatted(.list(type: .and)))") }
                if !recipe.checkLabels.isEmpty {
                    Note("Check the label on \(recipe.checkLabels.formatted(.list(type: .and))). Some brands add onion, garlic or wheat.")
                }
            }
            Card {
                Text("Steps").font(.headline)
                if servings != Double(recipe.servings) {
                    Note("Amounts and times in the steps are for \(servingText(Double(recipe.servings))).")
                }
                ForEach(Array(recipe.steps.enumerated()), id: \.offset) { index, step in
                    Text("\(index + 1). \(step)").fixedSize(horizontal: false, vertical: true)
                    ForEach(Array(timers(in: step).enumerated()), id: \.offset) { part, seconds in
                        TimerButton(id: "\(recipe.id)-\(index)-\(part)", dish: recipe.name, seconds: seconds)
                    }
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

    // Whole grams, except for small amounts such as oil
    private func amount(_ value: Double) -> String {
        grams(value < 10 ? value : value.rounded())
    }
}

extension RecipeView where Extra == EmptyView {
    init(recipe: Recipe) {
        self.init(recipe: recipe, servings: Double(recipe.servings)) { EmptyView() }
    }
}
