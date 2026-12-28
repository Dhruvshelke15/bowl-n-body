import DietCore
import Foundation
import SwiftData

struct SavedMeal: Codable, Equatable {
    var meal: PlannedMeal
    var eaten = false
}

// One planned day. Dates are numbers such as 20261225, so changing time zone does not move a day
@Model final class PlanDay {
    @Attribute(.unique) var date: Int
    var weekStart: Int
    // JSON keeps the stored shape simple and safe to extend
    var mealsData: Data
    // The answers this day was planned for
    var requestData: Data

    init(date: Int, weekStart: Int, meals: [SavedMeal], request: PlanRequest) throws {
        self.date = date
        self.weekStart = weekStart
        mealsData = try JSONEncoder().encode(meals)
        requestData = try JSONEncoder().encode(request)
    }

    var meals: [SavedMeal] { (try? JSONDecoder().decode([SavedMeal].self, from: mealsData)) ?? [] }
    var request: PlanRequest? { try? JSONDecoder().decode(PlanRequest.self, from: requestData) }
}

// What the person has of one food in the current week, in grams
@Model final class GroceryItem {
    var foodId: String
    var weekStart: Int
    var atHome: Double
    var bought: Double

    init(foodId: String, weekStart: Int, atHome: Double = 0, bought: Double = 0) {
        self.foodId = foodId
        self.weekStart = weekStart
        self.atHome = atHome
        self.bought = bought
    }

    var stock: Stock { Stock(atHome: atHome, bought: bought) }
}

@Model final class PriceOverride {
    @Attribute(.unique) var foodId: String
    var packG: Int
    var usd: Double

    init(foodId: String, packG: Int, usd: Double) {
        self.foodId = foodId
        self.packG = packG
        self.usd = usd
    }
}

enum Day {
    private static let calendar = Calendar(identifier: .gregorian)

    static var today: Int {
        var date = Date.now
        #if DEBUG
        if let days = ProcessInfo.processInfo.environment["UITEST_DAYS_LATER"].flatMap(Int.init) {
            date = calendar.date(byAdding: .day, value: days, to: date)!
        }
        #endif
        return key(date)
    }

    static func key(_ date: Date) -> Int {
        let p = calendar.dateComponents([.year, .month, .day], from: date)
        return p.year! * 10_000 + p.month! * 100 + p.day!
    }

    static func date(_ key: Int) -> Date {
        calendar.date(from: DateComponents(year: key / 10_000, month: key / 100 % 100, day: key % 100))!
    }

    static func adding(_ days: Int, to key: Int) -> Int {
        self.key(calendar.date(byAdding: .day, value: days, to: date(key))!)
    }

    // Goes up by one each day
    static func count(_ key: Int) -> Int {
        calendar.dateComponents([.day], from: date(20_200_101), to: date(key)).day!
    }

    static func monday(of key: Int) -> Int {
        // Sunday is 1
        let weekday = calendar.component(.weekday, from: date(key))
        return adding(-((weekday + 5) % 7), to: key)
    }

    static func name(_ key: Int, today: Int) -> String {
        if key == today { return "Today" }
        if key == adding(1, to: today) { return "Tomorrow" }
        return date(key).formatted(.dateTime.weekday(.wide).day().month(.abbreviated))
    }
}

// The saved week around today, ready for the screens
struct Week {
    let saved: [PlanDay]
    let meals: [[SavedMeal]]
    let days: [PlannedDay]
    let today: Int
    let todayIndex: Int
    // Foods and recipes with the person's own prices
    let data: FoodData

    init?(_ all: [PlanDay], today: Int, data: FoodData) {
        guard let current = all.first(where: { $0.date == today }) else { return nil }
        saved = all.filter { $0.weekStart == current.weekStart }.sorted { $0.date < $1.date }
        meals = saved.map(\.meals)
        let days = meals.compactMap { try? data.plannedDay($0.map(\.meal)) }
        // Never show half a plan if something could not be read
        guard days.count == saved.count, meals.allSatisfy({ $0.count == 4 }) else { return nil }
        self.days = days
        self.data = data
        self.today = today
        todayIndex = saved.firstIndex { $0.date == today }!
    }

    func isEaten(_ ref: MealRef) -> Bool { meals[ref.day].first { $0.meal.slot == ref.slot }!.eaten }

    // Past and eaten meals can not be swapped
    var locked: Set<MealRef> {
        var refs = Set<MealRef>()
        for day in days.indices {
            for slot in Slot.allCases {
                let ref = MealRef(day: day, slot: slot)
                if day < todayIndex || isEaten(ref) { refs.insert(ref) }
            }
        }
        return refs
    }

    // Such as "today's lunch and dinner on Tuesday"
    func names(_ refs: [MealRef]) -> String {
        refs.map { ref in
            let meal = ref.slot.title.lowercased()
            let day = Day.name(saved[ref.day].date, today: today)
            return ["Today", "Tomorrow"].contains(day) ? "\(day.lowercased())'s \(meal)" : "\(meal) on \(day)"
        }
        .formatted(.list(type: .and))
    }

    func setEaten(_ eaten: Bool, _ ref: MealRef, in context: ModelContext) throws {
        let next = meals[ref.day].map { SavedMeal(meal: $0.meal, eaten: $0.meal.slot == ref.slot ? eaten : $0.eaten) }
        saved[ref.day].mealsData = try JSONEncoder().encode(next)
        try save(context)
    }

    func apply(_ option: SwapOption, in context: ModelContext) throws {
        for day in Set(option.changed.map(\.day)) {
            let next = zip(option.days[day].meals, meals[day]).map { SavedMeal(meal: $0, eaten: $1.eaten) }
            saved[day].mealsData = try JSONEncoder().encode(next)
        }
        try save(context)
    }

    // Swaps in a new week from today. Past days and meals eaten today stay
    static func replace(_ all: [PlanDay], with plan: WeekPlan?, request: PlanRequest, today: Int,
                        groceries: [GroceryItem], in context: ModelContext) throws {
        try carryGroceries(groceries, from: all, today: today, in: context)
        let eaten = all.first { $0.date == today }?.meals.filter(\.eaten) ?? []
        for day in all where day.date >= today { context.delete(day) }
        // Deletes go first, because dates are unique
        try context.save()
        for (i, day) in (plan?.days ?? []).enumerated() {
            let kept = i == 0 ? eaten : []
            let final = try FoodData.bundled.keepEaten(kept.map(\.meal), in: day, request: request)
            let slots = Set(kept.map(\.meal.slot))
            context.insert(try PlanDay(date: Day.adding(i, to: today), weekStart: today,
                                       meals: final.meals.map { SavedMeal(meal: $0, eaten: slots.contains($0.slot)) },
                                       request: request))
        }
        try save(context)
    }

    // Moves food that is still at home to the new week. Meals eaten today are in the new week too,
    // so only the days before today count as used
    private static func carryGroceries(_ items: [GroceryItem], from all: [PlanDay], today: Int,
                                       in context: ModelContext) throws {
        guard let start = items.map(\.weekStart).max() else { return }
        let old = items.filter { $0.weekStart == start }
        let days = all.filter { $0.weekStart == start }
        let people = days.first?.request?.people ?? 1
        let used = days.filter { $0.date < today }.compactMap {
            try? FoodData.bundled.plannedDay($0.meals.map(\.meal))
        }
        let left = FoodData.bundled.leftOver(
            Dictionary(old.map { ($0.foodId, $0.stock) }, uniquingKeysWith: { a, _ in a }),
            used: used, people: people, sameWeek: today < Day.adding(7, to: start))
        for item in items { context.delete(item) }
        try context.save()
        for (id, grams) in left { context.insert(GroceryItem(foodId: id, weekStart: today, atHome: grams)) }
    }

    private func save(_ context: ModelContext) throws { try Self.save(context) }
    private static func save(_ context: ModelContext) throws {
        do { try context.save() } catch {
            context.rollback()
            throw error
        }
    }
}

// MARK: Words for meals

extension Slot {
    var title: String {
        switch self {
        case .breakfast: "Breakfast"
        case .lunch: "Lunch"
        case .snack: "Snack"
        case .dinner: "Dinner"
        }
    }
}

func foodName(_ id: String) -> String { FoodData.bundled.foods[id]?.name ?? id }

extension PlannedMeal {
    var recipe: Recipe? { recipeId.flatMap { id in FoodData.bundled.recipes.first { $0.id == id } } }

    var title: String {
        if let recipe { return recipe.name }
        // Short names, so "Banana and Peanut butter" and not the full label
        return sides.map { foodName($0.foodId).components(separatedBy: ",")[0] }.formatted(.list(type: .and))
    }

    var sideText: String {
        recipe == nil || sides.isEmpty ? ""
            : "With " + sides.map { "\(foodName($0.foodId)) \(grams($0.grams))" }.joined(separator: ". ")
    }

    var macros: Macros { (try? FoodData.bundled.macros(of: self)) ?? Macros() }
}

func grams(_ value: Double) -> String { "\(value.formatted(.number.precision(.fractionLength(0...1)))) g" }

extension Macros {
    // Always these four together
    var line: String {
        "\(cal.formatted(.number.precision(.fractionLength(0)))) calories. Protein \(whole(protein)) g, "
            + "carbs \(whole(carbs)) g, fiber \(whole(fiber)) g"
    }
    private func whole(_ x: Double) -> String { x.formatted(.number.precision(.fractionLength(0))) }
}

extension Miss {
    var text: String {
        switch self {
        case .calories: "Some days are a little off your calorie target."
        case .protein: "Some days are low on protein."
        case .fiber: "Some days are low on fiber."
        case .fat: "Some days are low on fat."
        case .cost: "This week costs more than your budget."
        }
    }
}

extension PlanChoice {
    var text: String {
        switch self {
        case .allowMoreProteinFoods: "Allow more protein foods, such as soy chunks, tofu or protein powder"
        case .raiseBudget: "Raise your food budget"
        case .moreCookingTime: "Allow more cooking time"
        case .moreTools: "Add more kitchen tools"
        case .fewerDislikes: "Take some foods off your skip list"
        }
    }
}
