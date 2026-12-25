// The shopping list for a week. See section 8 of the spec

public struct GroceryLine: Identifiable, Sendable {
    public let food: Food
    public let price: Price
    // Grams for the whole week, at home before shopping, and bought so far
    public let needed: Double
    public let atHome: Double
    public let bought: Double

    public var id: String { food.id }

    // Whole packs still missing. A gram or so of rounding does not need a new pack
    public var packs: Int {
        let missing = needed - atHome - bought
        return missing > 1 ? Int((missing / Double(price.packG)).rounded(.up)) : 0
    }
    public var isDone: Bool { packs == 0 }
    public var costToBuy: Double { Double(packs) * price.usd }
    public var costBought: Double { bought / Double(price.packG) * price.usd }
}

public struct Stock: Equatable, Sendable {
    public var atHome: Double
    public var bought: Double

    public init(atHome: Double = 0, bought: Double = 0) {
        self.atHome = atHome
        self.bought = bought
    }
}

public struct SavingTip: Equatable, Sendable {
    public let from: String
    public let to: String
}

extension FoodData {
    // Grams of each food. The plan is for one person, so everyone who eats gets the same amount
    public func groceryNeeds(_ days: [PlannedDay], people: Int) -> [String: Double] {
        var grams: [String: Double] = [:]
        for meal in days.flatMap(\.meals) {
            for side in meal.sides { grams[side.foodId, default: 0] += side.grams * Double(people) }
            guard let recipe = meal.recipeId.flatMap(recipe) else { continue }
            let scale = meal.servings / Double(recipe.servings) * Double(people)
            for item in recipe.ingredients { grams[item.foodId, default: 0] += item.grams * scale }
        }
        return grams
    }

    public func groceryList(_ days: [PlannedDay], people: Int, stock: [String: Stock]) -> [GroceryLine] {
        groceryNeeds(days, people: people).compactMap { id, needed in
            guard let food = foods[id], let price = food.price else { return nil }
            let have = stock[id] ?? Stock()
            return GroceryLine(food: food, price: price, needed: needed, atHome: have.atHome, bought: have.bought)
        }
        .sorted { ($0.food.name, $0.id) < ($1.food.name, $1.id) }
    }

    // What is still at home when a new week starts. Fresh food only counts while the old week is running
    // ponytail: fresh food keeps its place each time the week is remade, add buy dates if that goes wrong
    public func leftOver(_ stock: [String: Stock], used: [PlannedDay], people: Int, sameWeek: Bool) -> [String: Double] {
        let gone = groceryNeeds(used, people: people)
        var left: [String: Double] = [:]
        for (id, have) in stock where sameWeek || foods[id]?.keeps == true {
            let grams = have.atHome + have.bought - gone[id, default: 0]
            if grams > 1 { left[id] = grams }
        }
        return left
    }

    // Cheaper foods for a week over budget, in the order the spec gives. Only names foods the person can eat
    public func savingTips(_ needs: [String: Double], request: PlanRequest) -> [SavingTip] {
        let order: [([String], [String])] = [
            (["berries_frozen", "pear"], ["banana", "apple"]),
            (["chicken_breast_raw"], ["chicken_leg_bone_in"]),
            (["broccoli", "spinach", "bell_pepper"], ["mixed_veg_frozen", "peas_frozen"]),
            (["whey"], ["egg", "black_beans_dry"]),
        ]
        return order.flatMap { from, to -> [SavingTip] in
            let cheaper = to.first {
                foods[$0]?.fits(diet: request.diet, allergies: request.allergies, dislikes: request.dislikes) ?? false
            }
            guard let cheaper else { return [] }
            return from.filter { needs[$0, default: 0] > 0 }.map { SavingTip(from: $0, to: cheaper) }
        }
    }
}
