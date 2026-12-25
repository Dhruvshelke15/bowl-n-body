import Foundation
import Testing
@testable import DietCore

@Test func unitsConvertBothWays() {
    #expect(abs(kg(fromPounds: 150) - 68.0389) < 0.001)
    #expect(abs(pounds(fromKg: kg(fromPounds: 187.4)) - 187.4) < 0.0001)
    #expect(abs(cm(feet: 5, inches: 9) - 175.26) < 0.0001)
    #expect(feetAndInches(fromCm: 175.26) == (5, 9))
    #expect(feetAndInches(fromCm: 182.8) == (6, 0))
}

@Test func goalWeightMustPointTheRightWay() {
    #expect(goalWeightFits(.lose, weightKg: 80, goalKg: 72))
    #expect(!goalWeightFits(.lose, weightKg: 80, goalKg: 80))
    #expect(!goalWeightFits(.gain, weightKg: 80, goalKg: 72))
}

@Test func ageTurnsOnTheBirthday() throws {
    let born = try #require(birthDate(year: 2008, month: 6, day: 15))
    #expect(age(bornOn: born, now: try #require(birthDate(year: 2026, month: 6, day: 14))) == 17)
    #expect(age(bornOn: born, now: try #require(birthDate(year: 2026, month: 6, day: 15))) == 18)
    #expect(birthDate(year: 2001, month: 2, day: 29) == nil)
}

@Test func earlyGateNeedsNoBodyData() {
    #expect(earlyGate(flags: [.eatingDisorderHistory], age: nil) == .noNumbers)
    #expect(earlyGate(flags: [.pregnant], age: 17) == .blocked(.under18))
    #expect(earlyGate(flags: [.kidneyDisease], age: 30) == nil)
}

@Test func recipeFilterNeverLeaksABlockedFood() throws {
    let data = try loadData()
    let blocks: [DietType: Set<String>] = [
        .nonVegetarian: [], .eggetarian: ["meat", "fish"], .vegetarian: ["meat", "fish", "egg"],
        .vegan: ["meat", "fish", "egg", "dairy", "honey"],
        .jain: ["meat", "fish", "egg", "honey", "root", "onion_garlic"],
    ]
    let allergies = ["dairy", "egg", "fish", "gluten", "peanut", "soy", "tree_nut", "coconut"]
    for diet in DietType.allCases {
        #expect(!data.recipes(diet: diet).isEmpty)
        for allergy in allergies {
            for recipe in data.recipes(diet: diet, allergies: [allergy]) {
                let tags = Set(recipe.ingredients.flatMap { data.foods[$0.foodId]!.tags })
                #expect(tags.isDisjoint(with: blocks[diet]!.union([allergy])), "\(recipe.id) \(diet) \(allergy)")
                if allergy == "gluten" { #expect(!tags.contains("gluten_risk")) }
            }
        }
    }
    #expect(!data.recipes(diet: .vegetarian, dislikes: ["oats_dry"]).contains { $0.id == "oats_bowl" })
}
