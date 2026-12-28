import Foundation

public enum DietType: String, Codable, CaseIterable, Sendable {
    case nonVegetarian = "non_vegetarian"
    case eggetarian, vegetarian, vegan, jain
}

public struct Macros: Codable, Equatable, Sendable {
    public var cal = 0.0
    public var protein = 0.0
    public var carbs = 0.0
    public var fiber = 0.0
    public var fat = 0.0

    public init(cal: Double = 0, protein: Double = 0, carbs: Double = 0, fiber: Double = 0, fat: Double = 0) {
        self.cal = cal
        self.protein = protein
        self.carbs = carbs
        self.fiber = fiber
        self.fat = fat
    }

    // Keys as seen after snake case conversion
    enum CodingKeys: String, CodingKey {
        case cal, protein = "proteinG", carbs = "carbsG", fiber = "fiberG", fat = "fatG"
    }

    mutating func add(_ other: Macros, times factor: Double) {
        cal += other.cal * factor
        protein += other.protein * factor
        carbs += other.carbs * factor
        fiber += other.fiber * factor
        fat += other.fat * factor
    }
}

public struct Price: Decodable, Sendable {
    public let packG: Int
    public let usd: Double
    public let source: String

    public init(packG: Int, usd: Double, source: String = "yours") {
        self.packG = packG
        self.usd = usd
        self.source = source
    }
}

public struct Food: Decodable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let category: String
    public let per100G: Macros
    public let tags: [String]
    public let aisle: String
    // Pantry and frozen foods. What is left can be used next week
    public let keeps: Bool
    public internal(set) var price: Price?
    public let allowedDiets: [DietType]

    // Hard filter for one food
    public func fits(diet: DietType, allergies: Set<String> = [], dislikes: Set<String> = []) -> Bool {
        allowedDiets.contains(diet) && blockedTags(allergies).isDisjoint(with: tags) && !dislikes.contains(id)
    }
}

// Oats and similar foods can carry gluten, so a gluten allergy blocks them too
func blockedTags(_ allergies: Set<String>) -> Set<String> {
    allergies.contains("gluten") ? allergies.union(["gluten_risk"]) : allergies
}

public struct Ingredient: Codable, Equatable, Sendable {
    public let foodId: String
    public let grams: Double
}

// The JSON also has per_serving. It is left out here so macros always come from ingredients
public struct Recipe: Decodable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let slots: [String]
    public let servings: Int
    public let totalMinutes: Int
    public let tools: [String]
    public let ingredients: [Ingredient]
    public let spices: [String]
    // Spice blends that differ by brand
    public let checkLabels: [String]
    public let steps: [String]
    public let swaps: [String]
    public let safety: [String]
    public let contains: [String]
    public let allowedDiets: [DietType]
}

extension Recipe {
    // True when the dish is what people mean by this kind of food: meat or fish, eggs, or one that is allowed
    public func has(_ diet: DietType) -> Bool {
        switch diet {
        case .nonVegetarian: contains.contains("meat") || contains.contains("fish")
        case .eggetarian: contains.contains("egg") && !has(.nonVegetarian)
        case .vegetarian, .vegan, .jain: allowedDiets.contains(diet)
        }
    }
}

public enum FoodDataError: Error, Equatable {
    case unknownFood(String)
    case unknownRecipe(String)
}

public struct FoodData: Sendable {
    public private(set) var foods: [String: Food]
    public let recipes: [Recipe]

    // Takes the contents of foods.json and recipes.json
    public init(foods foodsJSON: Data, recipes recipesJSON: Data) throws {
        struct FoodFile: Decodable { let foods: [Food] }
        struct RecipeFile: Decodable { let recipes: [Recipe] }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let foodList = try decoder.decode(FoodFile.self, from: foodsJSON).foods
        foods = Dictionary(uniqueKeysWithValues: foodList.map { ($0.id, $0) })
        recipes = try decoder.decode(RecipeFile.self, from: recipesJSON).recipes
        for recipe in recipes { _ = try macrosPerServing(recipe) }
    }

    // The same data with prices the person typed in
    public func with(prices: [String: Price]) -> FoodData {
        var copy = self
        for (id, price) in prices { copy.foods[id]?.price = price }
        return copy
    }

    public func macrosPerServing(_ recipe: Recipe) throws -> Macros {
        var total = Macros()
        for item in recipe.ingredients {
            guard let food = foods[item.foodId] else { throw FoodDataError.unknownFood(item.foodId) }
            total.add(food.per100G, times: item.grams / 100 / Double(recipe.servings))
        }
        return total
    }

    // Hard filters. A recipe is out if any ingredient or spice is blocked
    public func recipes(diet: DietType, allergies: Set<String> = [], dislikes: Set<String> = []) -> [Recipe] {
        recipes.filter { recipe in
            recipe.allowedDiets.contains(diet)
                && blockedTags(allergies).isDisjoint(with: recipe.contains)
                && recipe.ingredients.allSatisfy { item in
                    foods[item.foodId]?.fits(diet: diet, allergies: allergies, dislikes: dislikes) ?? false
                }
        }
    }
}
