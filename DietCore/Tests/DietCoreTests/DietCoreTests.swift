import Foundation
import Testing
@testable import DietCore

// Reads the repo data folder so there is no second copy
private func json(_ name: String) throws -> Data {
    let repo = URL(filePath: #filePath).appending(path: "../../../..").standardized
    return try Data(contentsOf: repo.appending(path: "data/\(name).json"))
}

private func decode<T: Decodable>(_ type: T.Type, _ data: Data) throws -> T {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    return try decoder.decode(type, from: data)
}

private func loadData() throws -> FoodData {
    try FoodData(foods: json("foods"), recipes: json("recipes"))
}

private func person(age: Int = 30, kg: Double = 64, goalKg: Double = 58,
                    flags: Set<HealthFlag> = []) -> BodyInput {
    BodyInput(sex: .female, age: age, heightCm: 162, weightKg: kg, goalWeightKg: goalKg,
              goal: .lose, activity: .light, liftDays: 2, flags: flags)
}

private struct Vectors: Decodable {
    struct Case: Decodable { let input: BodyInput; let expected: Expected }
    struct Expected: Decodable {
        let status: String
        let reason, note: String?
        let bmr, tdee, calories, proteinG, fatG, carbsG, fiberG, weeksToGoal: Int?
    }
    let cases: [Case]
}

@Test func vectorsMatch() throws {
    let cases = try decode(Vectors.self, json("test_vectors")).cases
    #expect(cases.count == 15)
    for (n, c) in cases.enumerated() {
        let e = c.expected
        switch calculateTargets(c.input) {
        case .ok(let t):
            #expect(e.status == "ok", "case \(n)")
            #expect([t.bmr, t.tdee, t.calories, t.proteinG, t.fatG, t.carbsG, t.fiberG, t.weeksToGoal]
                == [e.bmr, e.tdee, e.calories, e.proteinG, e.fatG, e.carbsG, e.fiberG, e.weeksToGoal], "case \(n)")
            #expect(t.floorApplied == (e.note == "floor_applied"), "case \(n)")
        case .blocked(let reason):
            #expect(e.status == "blocked" && e.reason == reason.rawValue, "case \(n)")
        case .noNumbers:
            #expect(e.status == "no_numbers", "case \(n)")
        case .needsClinician(let flag):
            #expect(e.status == "needs_clinician" && e.reason == flag.rawValue, "case \(n)")
        }
    }
}

@Test func gatesNotInVectors() {
    #expect(calculateTargets(person(flags: [.breastfeeding])) == .blocked(.pregnantOrBreastfeeding))
    #expect(calculateTargets(person(flags: [.heartDisease])) == .needsClinician(.heartDisease))
    #expect(calculateTargets(person(flags: [.bloodThinner])) == .needsClinician(.bloodThinner))
    // Goal BMI alone is enough to block
    #expect(calculateTargets(person(goalKg: 45)) == .blocked(.bmiTooLowForLoss))
}

@Test func gatesRunInOrder() {
    // Everything is wrong here. Fix one gate at a time
    var p = person(age: 16, kg: 45, goalKg: 42, flags: [.eatingDisorderHistory, .pregnant, .kidneyDisease])
    #expect(calculateTargets(p) == .noNumbers)
    p.flags.remove(.eatingDisorderHistory)
    #expect(calculateTargets(p) == .blocked(.under18))
    p.age = 18
    #expect(calculateTargets(p) == .blocked(.pregnantOrBreastfeeding))
    p.flags.remove(.pregnant)
    #expect(calculateTargets(p) == .blocked(.bmiTooLowForLoss))
    p.weightKg = 64
    p.goalWeightKg = 58
    #expect(calculateTargets(p) == .needsClinician(.kidneyDisease))
}

@Test func clinicianOkOnlyUnlocksTheClinicianGate() {
    #expect(calculateTargets(person(flags: [.eatingDisorderHistory, .clinicianOk])) == .noNumbers)
    #expect(calculateTargets(person(flags: [.pregnant, .clinicianOk])) == .blocked(.pregnantOrBreastfeeding))
}

@Test func recipeMacrosMatch() throws {
    struct File: Decodable {
        struct Row: Decodable { let id: String; let perServing: Macros }
        let recipes: [Row]
    }
    let data = try loadData()
    let rows = try decode(File.self, json("recipes")).recipes
    #expect(data.foods.count == 55)
    #expect(data.recipes.count == 40)
    for (recipe, row) in zip(data.recipes, rows) {
        let m = try data.macrosPerServing(recipe)
        #expect(abs(m.cal - row.perServing.cal) <= 1, "\(recipe.id)")
        for key in [\Macros.protein, \.carbs, \.fiber, \.fat] {
            #expect(abs(m[keyPath: key] - row.perServing[keyPath: key]) <= 0.1, "\(recipe.id)")
        }
    }
}

@Test func unknownFoodThrows() throws {
    #expect(throws: FoodDataError.self) {
        try FoodData(foods: Data(#"{"foods":[]}"#.utf8), recipes: json("recipes"))
    }
}
