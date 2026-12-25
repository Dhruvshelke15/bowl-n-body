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
}

public struct Food: Decodable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let category: String
    public let per100G: Macros
    public let tags: [String]
    public let price: Price?
    public let allowedDiets: [DietType]
}

public struct Ingredient: Decodable, Sendable {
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
    public let steps: [String]
    public let swaps: [String]
    public let safety: [String]
    public let contains: [String]
    public let allowedDiets: [DietType]
}

public enum FoodDataError: Error, Equatable {
    case unknownFood(String)
}

public struct FoodData: Sendable {
    public let foods: [String: Food]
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

    public func macrosPerServing(_ recipe: Recipe) throws -> Macros {
        var total = Macros()
        for item in recipe.ingredients {
            guard let food = foods[item.foodId] else { throw FoodDataError.unknownFood(item.foodId) }
            total.add(food.per100G, times: item.grams / 100 / Double(recipe.servings))
        }
        return total
    }

    // Hard filters. A recipe is out if any ingredient is blocked. Spices have no tags yet, so they are not checked
    public func recipes(diet: DietType, allergies: Set<String> = [], dislikes: Set<String> = []) -> [Recipe] {
        var blocked = allergies
        if allergies.contains("gluten") { blocked.insert("gluten_risk") }
        return recipes.filter { recipe in
            recipe.allowedDiets.contains(diet)
                && blocked.isDisjoint(with: recipe.contains)
                && recipe.ingredients.allSatisfy { item in
                    guard let food = foods[item.foodId] else { return false }
                    return food.allowedDiets.contains(diet)
                        && blocked.isDisjoint(with: food.tags)
                        && !dislikes.contains(food.id)
                }
        }
    }
}
