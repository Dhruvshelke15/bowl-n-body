import Foundation
import Testing
@testable import DietCore

private func week(_ data: FoodData, diet: DietType = .nonVegetarian, budget: Double? = nil) throws -> (WeekPlan, PlanRequest) {
    guard case .ok(let targets) = calculateTargets(BodyInput(
        sex: .male, age: 26, heightCm: 168, weightKg: 75, goalWeightKg: 68, goal: .lose, activity: .light, liftDays: 4)),
        case let request = PlanRequest(targets: targets, sex: .male, goalKg: 68, diet: diet,
                                       tools: ["stove", "microwave", "air_fryer", "fridge", "blender", "pressure_cooker"],
                                       cookMinutes: 60, monthlyBudget: budget),
        case .week(let plan) = data.planWeek(request, seed: 5) else { throw FoodDataError.unknownRecipe("no week") }
    return (plan, request)
}

@Test func listCostsMatchThePlan() throws {
    let data = try loadData()
    let (plan, _) = try week(data)
    let list = data.groceryList(plan.days, people: 2, stock: [:])
    // Food used, worked out from the list, is the plan cost for each person
    let used = list.reduce(0) { $0 + $1.needed / Double($1.price.packG) * $1.price.usd }
    #expect(abs(used - 2 * plan.cost) < 0.01)
    for line in list {
        #expect(Double(line.packs * line.price.packG) >= line.needed - 1)
        #expect(Double((line.packs - 1) * line.price.packG) < line.needed)
    }
}

@Test func editedPricesChangeTheTotal() throws {
    let data = try loadData()
    let (plan, _) = try week(data)
    let id = try #require(data.groceryList(plan.days, people: 1, stock: [:]).first).id
    let old = try #require(data.foods[id]?.price)
    let dearer = data.with(prices: [id: Price(packG: old.packG, usd: old.usd * 3)])
    func total(_ d: FoodData) -> Double { d.groceryList(plan.days, people: 1, stock: [:]).reduce(0) { $0 + $1.costToBuy } }
    let packs = Double(data.groceryList(plan.days, people: 1, stock: [:])[0].packs)
    #expect(abs(total(dearer) - total(data) - 2 * old.usd * packs) < 0.001)
    // The plan itself costs more too
    #expect(try dearer.plannedDay(plan.days[0].meals).macros == data.plannedDay(plan.days[0].meals).macros)
    #expect(try plan.days.map { try dearer.plannedDay($0.meals).cost }.reduce(0, +) > plan.cost)
}

@Test func stockCarriesOver() throws {
    let data = try loadData()
    let (plan, _) = try week(data)
    let needs = data.groceryNeeds(plan.days, people: 1)
    let oil = needs["oil", default: 0]
    let fresh = try #require(needs.keys.sorted().first { data.foods[$0]?.keeps == false })
    let stock = ["oil": Stock(atHome: 50, bought: 473), fresh: Stock(bought: 5000)]

    let line = try #require(data.groceryList(plan.days, people: 1, stock: stock).first { $0.id == "oil" })
    #expect(line.isDone && line.costToBuy == 0 && abs(line.costBought - 4) < 0.001)

    let next = data.leftOver(stock, used: plan.days, people: 1, sameWeek: false)
    #expect(abs(next["oil", default: 0] - (523 - oil)) < 0.001)
    #expect(next[fresh] == nil)
    // Making a new week halfway keeps fresh food
    #expect(data.leftOver(stock, used: [], people: 1, sameWeek: true)[fresh] == 5000)
}

@Test func savingTipsRespectTheDiet() throws {
    let data = try loadData()
    let (_, jain) = try week(data, diet: .jain)
    let tips = data.savingTips(["pear": 100, "broccoli": 100, "whey": 30], request: jain)
    #expect(tips == [SavingTip(from: "pear", to: "banana"), SavingTip(from: "broccoli", to: "peas_frozen"),
                     SavingTip(from: "whey", to: "black_beans_dry")])
}
