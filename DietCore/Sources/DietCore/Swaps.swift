import Foundation

// Changes to a week after it was planned: swaps, and keeping meals that were already eaten

public struct MealRef: Hashable, Sendable {
    public let day: Int
    public let slot: Slot

    public init(day: Int, slot: Slot) {
        self.day = day
        self.slot = slot
    }
}

public struct SwapOption: Identifiable, Sendable {
    public let id: String
    public let meal: PlannedMeal
    public let macros: Macros
    // The whole week after the swap, and which meals are different
    public let days: [PlannedDay]
    public let changed: [MealRef]
}

extension [PlannedDay] {
    public subscript(ref: MealRef) -> PlannedMeal { self[ref.day].meal(ref.slot) }

    // Every meal cooked together with this one, first to last
    public func batch(of ref: MealRef) -> [MealRef] {
        guard let batch = self[ref].batch else { return [ref] }
        return indices.flatMap { day in
            self[day].meals.filter { $0.batch == batch }.map { MealRef(day: day, slot: $0.slot) }
        }
    }

    public func isLeftover(_ ref: MealRef) -> Bool { batch(of: ref).first != ref }
}

extension FoodData {
    public func recipe(_ id: String) -> Recipe? { recipes.first { $0.id == id } }

    public func plannedDay(_ meals: [PlannedMeal]) throws -> PlannedDay {
        var total = Macros()
        var cost = 0.0
        func pay(_ id: String, _ grams: Double) {
            if let price = foods[id]?.price { cost += price.usd / Double(price.packG) * grams }
        }
        for meal in meals {
            total.add(try macros(of: meal), times: 1)
            meal.sides.forEach { pay($0.foodId, $0.grams) }
            if let id = meal.recipeId, let recipe = recipe(id) {
                recipe.ingredients.forEach { pay($0.foodId, $0.grams * meal.servings / Double(recipe.servings)) }
            }
        }
        return PlannedDay(meals: meals, macros: total, cost: cost)
    }

    // Cooking time for one day. Leftovers take none, and sides cook next to the main dish
    public func cookMinutes(_ day: Int, in days: [PlannedDay]) -> Int {
        var light = 0, main = 0, sides = 0
        for meal in days[day].meals {
            let minutes = meal.recipeId.flatMap(recipe)?.totalMinutes ?? 0
            if meal.slot == .breakfast || meal.slot == .snack {
                light += minutes
            } else {
                if !days.isLeftover(MealRef(day: day, slot: meal.slot)) { main += minutes }
                sides = max(sides, meal.sides.map { Sides.minutes($0.foodId) }.max() ?? 0)
            }
        }
        return light + max(main, sides)
    }

    // Meals with similar calories and protein, closest first. Leftovers of the same dish change too.
    // Locked meals were eaten or are in the past, so they stay
    public func swaps(for ref: MealRef, in days: [PlannedDay], request: PlanRequest,
                      locked: Set<MealRef> = []) -> [SwapOption] {
        let old = days[ref]
        let linked = days.batch(of: ref).filter { !locked.contains($0) }
        guard linked.contains(ref) else { return [] }
        let newBatch = old.batch == nil ? nil : (days.flatMap(\.meals).compactMap(\.batch).max() ?? 0) + 1
        let tools = request.tools.union(["none"])
        var found: [(option: SwapOption, distance: Double)] = []

        func add(_ id: String, _ make: (PlannedMeal) -> PlannedMeal?) {
            var next = days
            for link in linked {
                guard let meal = make(days[link]) else { return }
                let meals = next[link.day].meals.map { $0.slot == link.slot ? meal : $0 }
                guard let day = try? plannedDay(meals) else { return }
                next[link.day] = day
            }
            guard keepsRules(next, before: days, changed: Set(linked.map(\.day)), request: request),
                  let macros = try? macros(of: next[ref]), let was = try? self.macros(of: old) else { return }
            found.append((SwapOption(id: id, meal: next[ref], macros: macros, days: next, changed: linked),
                          distance(macros, was)))
        }

        for recipe in recipes(diet: request.diet, allergies: request.allergies, dislikes: request.dislikes)
        where recipe.id != old.recipeId && tools.isSuperset(of: recipe.tools)
            && linked.allSatisfy({ recipe.slots.contains($0.slot.rawValue) }) {
            add(recipe.id) { closest(recipe, to: $0, batch: newBatch) }
        }
        if ref.slot == .snack {
            for snack in plainSnacks(like: old, request: request) { add(snackId(snack)) { _ in snack } }
        }
        return found.sorted { ($0.distance, $0.option.id) < ($1.distance, $1.option.id) }.map(\.option)
    }

    // Puts meals that were already eaten back into a new plan for today
    public func keepEaten(_ eaten: [PlannedMeal], in day: PlannedDay, request: PlanRequest) throws -> PlannedDay {
        var meals = day.meals.map { meal in
            guard let kept = eaten.first(where: { $0.slot == meal.slot }) else { return meal }
            return PlannedMeal(slot: kept.slot, recipeId: kept.recipeId, servings: kept.servings,
                               sides: kept.sides, batch: nil)
        }
        var result = try plannedDay(meals)
        let done = Set(eaten.map(\.slot))
        // Make the meals that are left bigger if the day would now go under the floor
        while result.macros.cal < request.floor,
              let i = meals.indices.filter({
                  !done.contains(meals[$0].slot) && meals[$0].recipeId != nil && meals[$0].servings < 2
              }).min(by: { meals[$0].servings < meals[$1].servings }) {
            let m = meals[i]
            meals[i] = PlannedMeal(slot: m.slot, recipeId: m.recipeId, servings: m.servings + 0.25,
                                   sides: m.sides, batch: m.batch)
            result = try plannedDay(meals)
        }
        return result
    }

    // MARK: Helpers

    private func distance(_ a: Macros, _ b: Macros) -> Double {
        abs(a.cal - b.cal) / max(b.cal, 1) + 0.5 * abs(a.protein - b.protein) / max(b.protein, 10)
    }

    private func isSimilar(_ a: Macros, _ b: Macros) -> Bool {
        abs(a.cal - b.cal) <= max(60, 0.2 * b.cal) && abs(a.protein - b.protein) <= max(8, 0.3 * b.protein)
    }

    // Finds the serving size that comes closest. Rice or bread may be dropped, veg and fruit stay
    private func closest(_ recipe: Recipe, to old: PlannedMeal, batch: Int?) -> PlannedMeal? {
        guard let target = try? macros(of: old) else { return nil }
        let light = old.sides.filter { ["veg", "fruit"].contains(foods[$0.foodId]?.category) }
        var best: (meal: PlannedMeal, distance: Double)?
        for sides in [old.sides, light] {
            for servings in stride(from: 0.75, through: 2, by: 0.25) {
                let meal = PlannedMeal(slot: old.slot, recipeId: recipe.id, servings: servings, sides: sides, batch: batch)
                guard let m = try? macros(of: meal), isSimilar(m, target) else { continue }
                let d = distance(m, target)
                if d < best?.distance ?? .infinity { best = (meal, d) }
            }
        }
        return best?.meal
    }

    // One fruit with one protein food, nut or seed
    private func plainSnacks(like old: PlannedMeal, request: PlanRequest) -> [PlannedMeal] {
        guard let target = try? macros(of: old) else { return [] }
        func open(_ sides: [SideFood]) -> [SideFood] {
            sides.filter {
                foods[$0.id]?.fits(diet: request.diet, allergies: request.allergies, dislikes: request.dislikes) ?? false
            }
        }
        return open(Sides.fruit).flatMap { fruit in
            open(Sides.lightProtein + Sides.seedsAndNuts).compactMap { extra in
                var best: (meal: PlannedMeal, distance: Double)?
                for a in 1...fruit.maxSteps {
                    for b in 1...extra.maxSteps {
                        let meal = PlannedMeal(slot: .snack, recipeId: nil, servings: 0, sides: [
                            Ingredient(foodId: fruit.id, grams: Double(a) * fruit.step),
                            Ingredient(foodId: extra.id, grams: Double(b) * extra.step),
                        ], batch: nil)
                        guard let m = try? macros(of: meal), isSimilar(m, target) else { continue }
                        let d = distance(m, target)
                        if d < best?.distance ?? .infinity { best = (meal, d) }
                    }
                }
                guard let meal = best?.meal, snackId(meal) != snackId(old) else { return nil }
                return meal
            }
        }
    }

    private func snackId(_ meal: PlannedMeal) -> String {
        meal.recipeId ?? meal.sides.map(\.foodId).sorted().joined(separator: "+")
    }

    private func keepsRules(_ next: [PlannedDay], before: [PlannedDay], changed: Set<Int>, request: PlanRequest) -> Bool {
        let range = request.ranges.calories
        for day in changed {
            let (now, was) = (next[day].macros.cal, before[day].macros.cal)
            if now < min(request.floor, was) { return false }
            if range.contains(was), !range.contains(now) { return false }
            if cookMinutes(day, in: next) > max(request.cookMinutes, cookMinutes(day, in: before)) { return false }
        }
        let dinners = Dictionary(grouping: next.compactMap { $0.meal(.dinner).recipeId }) { $0 }
        return dinners.values.allSatisfy { $0.count <= 2 }
    }
}

// MARK: Step timers

// Times named in a recipe step, in seconds. A range such as 10 to 12 minutes uses the low end, so food is checked early
public func timers(in step: String) -> [Int] {
    step.matches(of: /(\d+)(?: to \d+)? (minutes|seconds)/).compactMap { match in
        Int(match.1).map { match.2 == "minutes" ? $0 * 60 : $0 }
    }
}
