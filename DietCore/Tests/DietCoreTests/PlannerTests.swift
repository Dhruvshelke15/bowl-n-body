import Foundation
import Testing
@testable import DietCore

private struct Seeded: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state ^ (state >> 29)
    }
}

private let blocks: [DietType: Set<String>] = [
    .nonVegetarian: [], .eggetarian: ["meat", "fish"], .vegetarian: ["meat", "fish", "egg"],
    .vegan: ["meat", "fish", "egg", "dairy", "honey"],
    .jain: ["meat", "fish", "egg", "honey", "root", "onion_garlic"],
]
private let allAllergies = ["dairy", "egg", "fish", "gluten", "peanut", "soy", "tree_nut", "coconut"]
private let allTools = ["air_fryer", "blender", "fridge", "microwave", "oven", "pressure_cooker", "stove"]

private func randomRequest(_ number: Int, _ data: FoodData) -> PlanRequest {
    var rng = Seeded(state: UInt64(number) &* 0x9E37_79B9_7F4A_7C15 &+ 7)
    while true {
        let kg = Double.random(in: 45...130, using: &rng)
        let goal = Goal.allCases.randomElement(using: &rng)!
        let goalKg = switch goal {
        case .lose: kg * .random(in: 0.75...0.97, using: &rng)
        case .maintain: kg
        case .gain: kg * .random(in: 1.03...1.15, using: &rng)
        }
        let sex = Sex.allCases.randomElement(using: &rng)!
        let body = BodyInput(sex: sex, age: .random(in: 18...80, using: &rng),
                             heightCm: .random(in: 145...195, using: &rng), weightKg: kg, goalWeightKg: goalKg,
                             goal: goal, activity: Activity.allCases.randomElement(using: &rng)!,
                             liftDays: .random(in: 0...6, using: &rng))
        guard case .ok(let targets) = calculateTargets(body) else { continue }
        let allergies = Int.random(in: 0..<3, using: &rng) == 0 ? 1 : 0
        let hasBudget = Bool.random(using: &rng)
        return PlanRequest(
            targets: targets, sex: sex, goalKg: goalKg, diet: DietType.allCases[number % 5],
            allergies: Set(allAllergies.shuffled(using: &rng).prefix(allergies)),
            dislikes: Set(data.foods.keys.sorted().shuffled(using: &rng).prefix(.random(in: 0...4, using: &rng))),
            tools: Set(allTools.shuffled(using: &rng).prefix(.random(in: 3...7, using: &rng))).union(["stove"]),
            cookMinutes: .random(in: 2...9, using: &rng) * 10,
            monthlyBudget: hasBudget ? .random(in: 150...400, using: &rng) : nil)
    }
}

// Checks a week from the raw data, without using the planner's own filters or totals
private func problems(_ plan: WeekPlan, _ r: PlanRequest, _ data: FoodData) throws -> [String] {
    var found: [String] = []
    let recipes = Dictionary(uniqueKeysWithValues: data.recipes.map { ($0.id, $0) })
    var blocked = blocks[r.diet]!.union(r.allergies)
    if r.allergies.contains("gluten") { blocked.insert("gluten_risk") }
    if plan.days.count != 7 { found.append("days") }

    var missed = Set<Miss>()
    var cost = 0.0
    for day in plan.days {
        var total = Macros()
        if day.meals.map(\.slot) != Slot.allCases { found.append("slots") }
        for meal in day.meals {
            var items = meal.sides
            if let id = meal.recipeId {
                let recipe = recipes[id]!
                if !blocked.isDisjoint(with: recipe.contains) { found.append("blocked recipe \(id)") }
                if !recipe.slots.contains(meal.slot.rawValue) { found.append("slot \(id)") }
                if !r.tools.union(["none"]).isSuperset(of: recipe.tools) { found.append("tools \(id)") }
                if meal.servings < 0.75 || meal.servings > 2 { found.append("servings \(id)") }
                items += recipe.ingredients.map {
                    Ingredient(foodId: $0.foodId, grams: $0.grams * meal.servings / Double(recipe.servings))
                }
            }
            for item in items {
                let food = data.foods[item.foodId]!
                if !blocked.isDisjoint(with: food.tags) { found.append("blocked food \(food.id)") }
                if r.dislikes.contains(food.id) { found.append("disliked \(food.id)") }
                total.add(food.per100G, times: item.grams / 100)
                cost += food.price!.usd / Double(food.price!.packG) * item.grams
            }
        }
        // Real meals: veg with lunch and dinner, fruit with the snack, no pile of bread
        let sides = day.meals.map { Dictionary($0.sides.map { ($0.foodId, $0.grams) }, uniquingKeysWith: +) }
        func has(_ category: String, _ slot: Int) -> Bool { sides[slot].keys.contains { data.foods[$0]!.category == category } }
        let open = data.foods.values.filter {
            blocked.isDisjoint(with: $0.tags) && !r.dislikes.contains($0.id)
        }.map(\.id)
        if open.contains("cucumber"), !has("veg", 1) || !has("veg", 3) { found.append("no veg") }
        if open.contains("banana"), !has("fruit", 2) { found.append("no fruit") }
        if sides.contains(where: { $0["bread_multigrain", default: 0] > 90 }) { found.append("too much bread") }
        if abs(total.cal - day.macros.cal) > 0.01 || abs(total.protein - day.macros.protein) > 0.01 {
            found.append("totals do not match the ingredients")
        }
        let target = Double(r.targets.calories)
        if total.cal < min(r.sex == .male ? 1500 : 1200, target) - 0.01 { found.append("under floor \(total.cal)") }
        if abs(total.cal - target) > 0.05 * target + 0.01 { missed.insert(.calories) }
        if total.protein < 0.95 * Double(r.targets.proteinG) - 0.01 { missed.insert(.protein) }
        if total.fiber < 25 - 0.01 { missed.insert(.fiber) }
        if total.fat < 0.6 * r.goalKg - 0.01 { missed.insert(.fat) }
    }
    if let budget = r.monthlyBudget, cost > budget * 7 / 30.4 + 0.01 { missed.insert(.cost) }
    // A miss must always be reported
    if !missed.isSubset(of: plan.misses) { found.append("hidden miss \(missed)") }

    let dinners = Dictionary(grouping: plan.days.compactMap { $0.meals.last?.recipeId }) { $0 }
    if dinners.values.contains(where: { $0.count > 2 }) { found.append("dinner more than twice") }

    // Cooking time, worked out here again. Leftovers are free and sides cook next to the main dish
    let sideMinutes = ["rice_dry": 20, "roti_whole_wheat": 3, "mixed_veg_frozen": 5, "broccoli": 5,
                       "green_beans": 8, "peas_frozen": 5, "soy_chunks_dry": 10]
    var cookedBatches = Set<Int>()
    for day in plan.days {
        var light = 0, main = 0, side = 0
        for meal in day.meals {
            let minutes = meal.recipeId.map { recipes[$0]!.totalMinutes } ?? 0
            guard let batch = meal.batch else { light += minutes; continue }
            if cookedBatches.insert(batch).inserted { main += minutes }
            side = max(side, meal.sides.map { sideMinutes[$0.foodId] ?? 0 }.max() ?? 0)
        }
        if light + max(main, side) > r.cookMinutes { found.append("time over \(r.cookMinutes)") }
    }
    // A batch is one dish, eaten within 3 days
    let batched = plan.days.enumerated().flatMap { i, day in day.meals.filter { $0.batch != nil }.map { (i, $0) } }
    for (batch, meals) in Dictionary(grouping: batched, by: { $0.1.batch! }) {
        if Set(meals.map(\.1.recipeId)).count != 1 { found.append("batch \(batch) mixes dishes") }
        if meals.map(\.0).max()! - meals.map(\.0).min()! > 2 { found.append("batch \(batch) kept too long") }
    }
    return found
}

@Test func fiveHundredRandomProfilesAreSafe() throws {
    let data = try loadData()
    let count = 500
    let lock = NSLock()
    nonisolated(unsafe) var lines: [String] = []
    nonisolated(unsafe) var stats: [String: Int] = [:]
    DispatchQueue.concurrentPerform(iterations: count) { number in
        let request = randomRequest(number, data)
        let result = data.planWeek(request, seed: UInt64(number))
        var bad: [String] = []
        var keys = ["\(request.diet) total"]
        switch result {
        case .week(let plan):
            bad = (try? problems(plan, request, data)) ?? ["threw"]
            // Swap two meals in every week. Each offer has to pass the same checks as a new plan
            let refs = [MealRef(day: number % 7, slot: Slot.allCases[number % 4]),
                        MealRef(day: (number / 7) % 7, slot: number % 2 == 0 ? .lunch : .dinner)]
            for ref in refs {
                let options = data.swaps(for: ref, in: plan.days, request: request)
                keys.append(options.isEmpty ? "swaps none" : "swaps some")
                for option in options {
                    let week = WeekPlan(days: option.days, misses: request.misses(option.days))
                    bad += ((try? problems(week, request, data)) ?? ["threw"]).map { "swap \(option.id): \($0)" }
                }
            }
            keys.append("\(request.diet) \(plan.misses.isEmpty ? "full" : "partial")")
            keys += plan.misses.map { "\(request.diet) missed \($0)" }
        case .tooFewRecipes: keys.append("\(request.diet) too few")
        case .underFloor: keys.append("\(request.diet) under floor")
        }
        lock.withLock {
            lines += bad.map { "profile \(number): \($0)" }
            for key in keys { stats[key, default: 0] += 1 }
        }
    }
    #expect(lines.isEmpty, "\(lines.prefix(20))")
    for key in stats.keys.sorted() { print("STATS \(key): \(stats[key]!)") }
}

@Test func plannerIsRepeatableAndHonest() throws {
    let data = try loadData()
    guard case .ok(let targets) = calculateTargets(BodyInput(
        sex: .female, age: 28, heightCm: 162, weightKg: 64, goalWeightKg: 58, goal: .lose, activity: .light,
        liftDays: 2)) else { Issue.record("gate"); return }
    var request = PlanRequest(targets: targets, sex: .female, goalKg: 58, diet: .jain, tools: Set(allTools), cookMinutes: 60)
    let first = data.planWeek(request, seed: 3)
    #expect(first == data.planWeek(request, seed: 3))
    guard case .week(let plan) = first else { Issue.record("no Jain week"); return }
    #expect(plan.misses.isEmpty)

    // Nothing costs this little, so the plan has to say so
    request.monthlyBudget = 10
    guard case .week(let cheap) = data.planWeek(request) else { Issue.record("no week"); return }
    #expect(cheap.misses.contains(.cost))

    // No tools and no time leaves too few recipes
    request.tools = []
    request.cookMinutes = 5
    guard case .tooFewRecipes(let slots, _) = data.planWeek(request) else { Issue.record("expected too few"); return }
    #expect(slots.contains(.dinner))
}

@Test func spiceTagsBlockRecipes() throws {
    let data = try loadData()
    let chicken = try #require(data.recipes.first { $0.id == "oat_crusted_chicken" })
    #expect(chicken.contains.contains("onion_garlic"))
    // Hing often has wheat flour in it
    #expect(!data.recipes(diet: .jain, allergies: ["gluten"]).contains { $0.spices.contains("hing") })
    #expect(!data.recipes(diet: .jain).contains { $0.spices.contains("garlic powder") || $0.spices.contains("ginger") })
}

@Test func swapsFollowLeftoversAndKeepEatenMeals() throws {
    let data = try loadData()
    guard case .ok(let targets) = calculateTargets(BodyInput(
        sex: .male, age: 26, heightCm: 168, weightKg: 75, goalWeightKg: 68, goal: .lose, activity: .light,
        liftDays: 4)) else { Issue.record("gate"); return }
    let request = PlanRequest(targets: targets, sex: .male, goalKg: 68, diet: .nonVegetarian, tools: Set(allTools), cookMinutes: 90)
    guard case .week(let plan) = data.planWeek(request, seed: 5) else { Issue.record("no week"); return }
    let cooked = MealRef(day: 2, slot: .dinner), leftover = MealRef(day: 3, slot: .dinner)
    #expect(!plan.days.isLeftover(cooked) && plan.days.isLeftover(leftover))

    // Swapping the leftover changes the cooked meal too
    let both = try #require(data.swaps(for: leftover, in: plan.days, request: request).first)
    #expect(both.changed == [cooked, leftover])
    #expect(both.days[cooked].recipeId == both.meal.recipeId && !both.days.isLeftover(cooked))

    // Once the first one is eaten it stays, and the new dish is cooked fresh
    let one = try #require(data.swaps(for: leftover, in: plan.days, request: request, locked: [cooked]).first)
    #expect(one.changed == [leftover])
    #expect(one.days[cooked] == plan.days[cooked] && !one.days.isLeftover(leftover))
    #expect(data.swaps(for: leftover, in: plan.days, request: request, locked: [leftover]).isEmpty)

    // A tiny eaten lunch must not pull a new day under the floor
    let tiny = PlannedMeal(slot: .lunch, recipeId: nil, servings: 0, sides: [Ingredient(foodId: "cucumber", grams: 100)], batch: 9)
    let day = try data.keepEaten([tiny], in: plan.days[0], request: request)
    #expect(day.meal(.lunch).sides == tiny.sides)
    #expect(day.macros.cal >= request.floor)
}

@Test func timersReadSteps() throws {
    #expect(timers(in: "Air fry at 380F for 20 to 22 minutes, flip halfway, then 2 minutes at 400F.") == [1200, 120])
    #expect(timers(in: "Cook the oats for 90 seconds.") == [90])
    #expect(timers(in: "Soak the beans 8 hours, then drain and rinse.").isEmpty)
}
