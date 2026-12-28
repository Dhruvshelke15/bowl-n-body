import Foundation
import Testing
@testable import DietCore

private func setUp(diet: DietType = .vegetarian, allergies: Set<String> = [])
    throws -> (data: FoodData, plan: WeekPlan, request: PlanRequest) {
    let data = try loadData()
    let body = BodyInput(sex: .male, age: 26, heightCm: 172, weightKg: 76, goalWeightKg: 68, goal: .lose,
                         activity: .light, liftDays: 3)
    guard case .ok(let targets) = calculateTargets(body) else { throw FoodDataError.unknownRecipe("no targets") }
    let request = PlanRequest(targets: targets, sex: .male, goalKg: 68, diet: diet, allergies: allergies,
                              tools: ["stove", "microwave", "air_fryer", "fridge", "blender", "pressure_cooker"],
                              cookMinutes: 60)
    guard case .week(let plan) = data.planWeek(request, seed: 3) else { throw FoodDataError.unknownRecipe("no week") }
    return (data, plan, request)
}

private func ask(_ action: AssistantAction, _ s: (data: FoodData, plan: WeekPlan, request: PlanRequest),
                 locked: Set<MealRef> = [], eaten: [PlannedMeal] = []) -> Proposal {
    s.data.proposal(for: action, days: s.plan.days, locked: locked, eatenToday: eaten, request: s.request, seed: 9)
}

@Test func assistantSwapsOnlyOfferAllowedMeals() throws {
    let s = try setUp()
    let ref = MealRef(day: 2, slot: .dinner)
    let allowed = s.data.swaps(for: ref, in: s.plan.days, request: s.request)
    let pick = try #require(allowed.last)
    // Unknown and blocked recipes are passed over for the first one that fits
    let action = AssistantAction(type: .swap, day: 2, slot: .dinner, recipeIds: ["made_up", "tikka_breast", pick.id])
    guard case .swap(ref, let options, exact: true) = ask(action, s) else { Issue.record("no swap"); return }
    #expect(options.map(\.id) == [pick.id])

    // A blocked recipe alone gives allowed meals, marked as not what was asked for
    let blocked = AssistantAction(type: .swap, day: 2, slot: .dinner, recipeIds: ["tikka_breast"])
    guard case .swap(_, let others, exact: false) = ask(blocked, s) else { Issue.record("no options"); return }
    #expect(others.map(\.id) == allowed.prefix(3).map(\.id))

    guard case .locked = ask(action, s, locked: [ref]) else { Issue.record("not locked"); return }
    for bad in [AssistantAction(type: .swap, day: 9, slot: .dinner), AssistantAction(type: .swap, day: 1)] {
        guard case .notUnderstood = ask(bad, s) else { Issue.record("bad swap accepted"); return }
    }
}

@Test func assistantWeeksKeepEveryRule() throws {
    let s = try setUp(allergies: ["dairy"])
    let action = AssistantAction(type: .week, recipeIds: ["chana_masala", "tikka_breast"], skipFoods: ["broccoli"],
                                 allowFoods: ["paneer_low_fat"], cookMinutes: 50, monthlyBudget: 400, aim: .moreProtein)
    guard case .week(let plan, let request, let missing) = ask(action, s) else { Issue.record("no week"); return }
    #expect(request.allergies == ["dairy"] && request.diet == .vegetarian && request.targets == s.request.targets)
    #expect(request.dislikes == ["broccoli"] && request.cookMinutes == 50 && request.monthlyBudget == 400)
    #expect(missing.contains("tikka_breast"))
    for day in plan.days {
        #expect(day.macros.cal >= request.floor)
        for meal in day.meals {
            let recipe = meal.recipeId.flatMap(s.data.recipe)
            for id in meal.sides.map(\.foodId) + (recipe?.ingredients.map(\.foodId) ?? []) {
                #expect(try #require(s.data.foods[id]).fits(diet: .vegetarian, allergies: ["dairy"], dislikes: ["broccoli"]))
            }
        }
    }
}

@Test func assistantWeeksFollowTheWish() throws {
    let s = try setUp()
    func bill(_ plan: WeekPlan) -> Double {
        s.data.groceryList(plan.days, people: 1, stock: [:]).reduce(0) { $0 + $1.costToBuy }
    }
    // The cheapest of all the weeks it tried that miss nothing
    let bills = (UInt64(9)..<21).compactMap { seed -> Double? in
        guard case .week(let plan) = s.data.planWeek(s.request, seed: seed), plan.misses.isEmpty else { return nil }
        return bill(plan)
    }
    guard case .week(let cheap, _, _) = ask(AssistantAction(type: .week, aim: .cheaper), s) else {
        Issue.record("no week"); return
    }
    #expect(bill(cheap) == bills.min())

    // Meals eaten today are already in the preview
    let eaten = s.plan.days[0].meal(.breakfast)
    guard case .week(let plan, _, _) = ask(AssistantAction(type: .week), s, eaten: [eaten]) else {
        Issue.record("no week"); return
    }
    #expect(plan.days[0].meal(.breakfast).recipeId == eaten.recipeId)
}

@Test func assistantRefusesBadValues() throws {
    let s = try setUp()
    for action in [AssistantAction(type: .week, skipFoods: ["dragon"]), AssistantAction(type: .week, cookMinutes: 0),
                   AssistantAction(type: .week, monthlyBudget: -5), AssistantAction(type: .care)] {
        guard case .notUnderstood = ask(action, s) else { Issue.record("accepted \(action)"); return }
    }
    #expect(throws: (any Error).self) {
        try JSONDecoder().decode(AssistantAction.self, from: Data(#"{"type":"set_calories","calories":800}"#.utf8))
    }
}

@Test func repliesNeverCarryFoodNumbers() {
    for bad in ["Eat 900 calories", "about 1,200 kcal", "Take 65 mg of iron", "120 g protein", "Try 1200 a day", "2,000 a day"] {
        #expect(!isSafeReply(bad), "\(bad)")
    }
    for good in ["I found a dinner with paneer.", "Here are 3 dinners under 30 minutes."] { #expect(isSafeReply(good), "\(good)") }
    #expect(needsCare("I keep BINGE eating at night") && needsCare("i want to starve myself"))
    #expect(!needsCare("Swap dinner for paneer"))
}

@Test func assistantSwitchesDiets() throws {
    // A whole week can change diet type. Allergies stay
    let s = try setUp(allergies: ["egg"])
    guard case .week(let plan, let request, _) = ask(AssistantAction(type: .week, diet: .nonVegetarian), s) else {
        Issue.record("no week"); return
    }
    #expect(request.diet == .nonVegetarian && request.allergies == ["egg"])
    let dishes = plan.days.flatMap(\.meals).compactMap { $0.recipeId.flatMap(s.data.recipe) }
    #expect(dishes.contains { $0.has(.nonVegetarian) })
    #expect(!dishes.contains { $0.contains.contains("egg") })

    // One meal can not leave the diet type, but can be stricter
    guard case .outsideDiet(.nonVegetarian) = ask(AssistantAction(type: .swap, day: 1, slot: .dinner, diet: .nonVegetarian), s) else {
        Issue.record("meat offered to a vegetarian"); return
    }
    let action = AssistantAction(type: .swap, day: 2, slot: .dinner, diet: .vegan)
    guard case .swap(_, let options, _) = ask(action, s) else { Issue.record("no vegan dinner"); return }
    for option in options {
        let foods = option.meal.sides.map(\.foodId) + (option.meal.recipeId.flatMap(s.data.recipe)?.ingredients.map(\.foodId) ?? [])
        for id in foods { #expect(try #require(s.data.foods[id]).allowedDiets.contains(.vegan)) }
    }
}

@Test func meatAndEggEatersGetThoseDishes() throws {
    let s = try setUp()
    for diet in [DietType.nonVegetarian, .eggetarian] {
        var request = s.request
        request.diet = diet
        for seed in 1...10 {
            guard case .week(let plan) = s.data.planWeek(request, seed: UInt64(seed)) else { Issue.record("no week"); continue }
            let days = plan.days.filter { day in day.meals.contains { $0.recipeId.flatMap(s.data.recipe)?.has(diet) ?? false } }
            #expect(days.count >= 6, "\(diet) \(seed)")
        }
    }
}
