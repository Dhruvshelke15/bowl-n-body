// Builds a week of meals. See section 5 of the spec.
// Blocked foods never enter the pools, so no later step can pick one

public enum Slot: String, Codable, CaseIterable, Sendable { case breakfast, lunch, snack, dinner }

// Needs Targets, which only exist when every safety gate has passed
public struct PlanRequest: Codable, Equatable, Sendable {
    public var targets: Targets
    public var sex: Sex
    public var goalKg: Double
    public var diet: DietType
    public var allergies: Set<String>
    public var dislikes: Set<String>
    public var tools: Set<String>
    public var cookMinutes: Int
    public var monthlyBudget: Double?
    public var people: Int

    public init(targets: Targets, sex: Sex, goalKg: Double, diet: DietType, allergies: Set<String> = [],
                dislikes: Set<String> = [], tools: Set<String>, cookMinutes: Int,
                monthlyBudget: Double? = nil, people: Int = 1) {
        self.targets = targets
        self.sex = sex
        self.goalKg = goalKg
        self.diet = diet
        self.allergies = allergies
        self.dislikes = dislikes
        self.tools = tools
        self.cookMinutes = cookMinutes
        self.monthlyBudget = monthlyBudget
        self.people = people
    }

    // The budget covers everyone who eats. The plan is for one person
    public var weeklyBudget: Double? { monthlyBudget.map { $0 / Double(max(1, people)) * 7 / 30.4 } }

    // No planned day may go under this
    public var floor: Double { min(calorieFloor(sex), Double(targets.calories)) }

    public var ranges: PlanRanges {
        let target = Double(targets.calories)
        // 5 in 100 under the target must not slip below the floor
        let low = max(0.95 * target, floor)
        return PlanRanges(calories: low...(1.05 * target), minProtein: 0.95 * Double(targets.proteinG),
                          minFiber: 25, minFat: 0.6 * goalKg)
    }

    // Which targets these days miss. The budget is for 7 days, so it scales with the number of days
    public func misses(_ days: [PlannedDay]) -> [Miss] {
        let ranges = ranges
        return Miss.allCases.filter { miss in
            switch miss {
            case .calories: days.contains { !ranges.calories.contains($0.macros.cal) }
            case .protein: days.contains { $0.macros.protein < ranges.minProtein }
            case .fiber: days.contains { $0.macros.fiber < ranges.minFiber }
            case .fat: days.contains { $0.macros.fat < ranges.minFat }
            case .cost:
                days.reduce(0) { $0 + $1.cost } > (weeklyBudget ?? .infinity) * Double(days.count) / 7
            }
        }
    }
}

public struct PlanRanges: Sendable {
    public let calories: ClosedRange<Double>
    public let minProtein: Double
    public let minFiber: Double
    public let minFat: Double
}

public struct PlannedMeal: Codable, Equatable, Sendable {
    public let slot: Slot
    public let recipeId: String?
    public let servings: Double
    public let sides: [Ingredient]
    // Lunches and dinners with the same number are cooked together. Nil is made fresh
    public let batch: Int?
}

public struct PlannedDay: Equatable, Sendable {
    public let meals: [PlannedMeal]
    public let macros: Macros
    public let cost: Double

    public func meal(_ slot: Slot) -> PlannedMeal { meals.first { $0.slot == slot }! }
}

public enum Miss: String, CaseIterable, Sendable {
    case calories, protein, fiber, fat, cost

    // Things the person can change, best first
    public var choices: [PlanChoice] {
        switch self {
        case .protein: [.allowMoreProteinFoods, .moreCookingTime, .raiseBudget]
        case .cost: [.raiseBudget, .fewerDislikes, .moreCookingTime]
        case .calories, .fiber, .fat: [.fewerDislikes, .moreCookingTime, .moreTools]
        }
    }
}

public enum PlanChoice: Sendable {
    case allowMoreProteinFoods, raiseBudget, moreCookingTime, moreTools, fewerDislikes
}

public struct WeekPlan: Equatable, Sendable {
    public let days: [PlannedDay]
    public let misses: [Miss]
    public var cost: Double { days.reduce(0) { $0 + $1.cost } }
}

public enum PlanResult: Equatable, Sendable {
    case week(WeekPlan)
    // Too little is left after the filters to fill these slots
    case tooFewRecipes([Slot], choices: [PlanChoice])
    // The closest week still went under the calorie floor, so it is not offered
    case underFloor(choices: [PlanChoice])
}

extension FoodData {
    // The same seed gives the same week. Use a new seed for a fresh one
    public func planWeek(_ request: PlanRequest, seed: UInt64 = 1) -> PlanResult {
        var planner = Planner(data: self, request: request, seed: seed)
        return planner.run()
    }

    public func macros(of meal: PlannedMeal) throws -> Macros {
        var total = Macros()
        if let id = meal.recipeId {
            guard let recipe = recipes.first(where: { $0.id == id }) else { throw FoodDataError.unknownRecipe(id) }
            total.add(try macrosPerServing(recipe), times: meal.servings)
        }
        for side in meal.sides {
            guard let food = foods[side.foodId] else { throw FoodDataError.unknownFood(side.foodId) }
            total.add(food.per100G, times: side.grams / 100)
        }
        return total
    }
}

// MARK: Sides

// Plain foods added next to a recipe. Any one of the tools is enough. Empty means no tool is needed.
// Sides cook while the main dish cooks, so a day takes as long as the slower of the two
struct SideFood {
    let id: String
    let step: Double
    let maxSteps: Int
    var tools: [String] = []
    var minutes = 0
}

private let heat = ["stove", "microwave"]

enum Sides {
    static func minutes(_ id: String) -> Int {
        (mainCarbs + mainVeg + mainProtein).first { $0.id == id }?.minutes ?? 0
    }

    static let mainCarbs = [
        SideFood(id: "rice_dry", step: 25, maxSteps: 5, tools: ["stove", "microwave", "pressure_cooker"], minutes: 20),
        SideFood(id: "roti_whole_wheat", step: 40, maxSteps: 4, tools: heat, minutes: 3),
    ]
    // Sliced bread with a curry is a last resort
    static let backupCarbs = [SideFood(id: "bread_multigrain", step: 45, maxSteps: 2)]
    static let mainVeg = [
        SideFood(id: "mixed_veg_frozen", step: 50, maxSteps: 4, tools: heat, minutes: 5),
        SideFood(id: "broccoli", step: 50, maxSteps: 4, tools: heat, minutes: 5),
        SideFood(id: "green_beans", step: 50, maxSteps: 4, tools: heat, minutes: 8),
        SideFood(id: "peas_frozen", step: 50, maxSteps: 3, tools: heat, minutes: 5),
        SideFood(id: "cabbage", step: 50, maxSteps: 4),
        SideFood(id: "cucumber", step: 50, maxSteps: 4),
        SideFood(id: "carrot", step: 50, maxSteps: 3),
    ]
    static let mainProtein = [
        SideFood(id: "greek_yogurt_nonfat", step: 50, maxSteps: 4),
        SideFood(id: "soy_chunks_dry", step: 10, maxSteps: 4, tools: heat, minutes: 10),
        SideFood(id: "tofu_extra_firm", step: 50, maxSteps: 4),
        SideFood(id: "black_beans_canned", step: 60, maxSteps: 3),
        SideFood(id: "tuna_light_drained", step: 56.5, maxSteps: 2),
    ]
    static let mainFat = [SideFood(id: "oil", step: 4.5, maxSteps: 3)]
    static let fruit = [
        SideFood(id: "banana", step: 50, maxSteps: 4),
        SideFood(id: "apple", step: 90, maxSteps: 2),
        SideFood(id: "pear", step: 90, maxSteps: 2),
        SideFood(id: "berries_frozen", step: 50, maxSteps: 3),
    ]
    static let lightProtein = [
        SideFood(id: "greek_yogurt_nonfat", step: 50, maxSteps: 5),
        SideFood(id: "milk_skim", step: 120, maxSteps: 3),
        SideFood(id: "soy_milk", step: 120, maxSteps: 3),
        SideFood(id: "whey", step: 15, maxSteps: 2),
        SideFood(id: "pea_protein", step: 15, maxSteps: 2),
    ]
    static let seedsAndNuts = [
        SideFood(id: "flax_ground", step: 7, maxSteps: 2),
        SideFood(id: "chia", step: 6, maxSteps: 2),
        SideFood(id: "almonds", step: 10, maxSteps: 4),
        SideFood(id: "peanut_butter", step: 8, maxSteps: 5),
        SideFood(id: "peanuts", step: 10, maxSteps: 4),
    ]
    static let breakfastCarbs = [SideFood(id: "bread_multigrain", step: 45, maxSteps: 2)]
}

// MARK: Planner

// calories, protein, carbs, fiber, fat, cost
private typealias Totals = SIMD8<Double>

private struct Dish {
    let recipe: Recipe
    let perServing: Totals
}

// One thing the day solver can turn up or down
private struct Knob {
    let slot: Int
    let food: String?
    let step: Double
    let perStep: Totals
    let range: ClosedRange<Int>
    var count: Int
}

private struct SplitMix: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

// Which recipes the week uses. Each day cooks at most one main dish and the next day eats the rest:
// day      1   2   3   4   5   6   7
// lunch    D0  L0  L0  L1  L1  L2  L2
// dinner   D0  D0  D1  D1  D2  D2  D3
// The first dinner is cooked at lunch on day 1. No dinner shows up more than twice
private struct Menu {
    var breakfasts: [Int]
    var snacks: [Int?]
    var lunches: [Int]
    var dinners: [Int]
    var sideSeeds: [UInt64]

    func lunch(_ day: Int) -> Int { day == 0 ? dinners[0] : lunches[(day - 1) / 2] }
    func dinner(_ day: Int) -> Int { dinners[day / 2] }

    // The main dish that is cooked fresh that day
    func cooked(_ day: Int) -> Int { day % 2 == 0 ? dinner(day) : lunch(day) }
}

private struct SolvedDay {
    let day: PlannedDay
    let error: Double
}

private struct Planner {
    let request: PlanRequest
    let ranges: PlanRanges
    let floor: Double
    let dailyBudget: Double?
    let foods: [String: Food]
    let dishes: [Dish]
    let byId: [String: Recipe]
    let people: Double
    let breakfasts, snacks, lunches, dinners: [Int]
    var rng: SplitMix

    init(data: FoodData, request: PlanRequest, seed: UInt64) {
        self.request = request
        ranges = request.ranges
        floor = request.floor
        dailyBudget = request.weeklyBudget.map { $0 / 7 }
        rng = SplitMix(state: seed)
        foods = data.foods
        let tools = request.tools.union(["none"])
        dishes = data.recipes(diet: request.diet, allergies: request.allergies, dislikes: request.dislikes)
            .filter { tools.isSuperset(of: $0.tools) && $0.totalMinutes <= request.cookMinutes }
            .map { recipe in
                let total = recipe.ingredients.reduce(Totals()) { $0 + Self.totals(data.foods[$1.foodId]!, $1.grams) }
                return Dish(recipe: recipe, perServing: total / Double(recipe.servings))
            }
        let dishes = self.dishes
        byId = Dictionary(uniqueKeysWithValues: dishes.map { ($0.recipe.id, $0.recipe) })
        people = Double(max(1, request.people))
        func pool(_ slot: Slot) -> [Int] {
            dishes.indices.filter { dishes[$0].recipe.slots.contains(slot.rawValue) }
        }
        breakfasts = pool(.breakfast)
        snacks = pool(.snack)
        // The quickest breakfast has to fit on the same day as the main dish
        let left = request.cookMinutes - (breakfasts.map { dishes[$0].recipe.totalMinutes }.min() ?? 0)
        lunches = pool(.lunch).filter { dishes[$0].recipe.totalMinutes <= left }
        dinners = pool(.dinner).filter { dishes[$0].recipe.totalMinutes <= left }
    }

    static func totals(_ food: Food, _ grams: Double) -> Totals {
        let m = food.per100G
        let price = food.price.map { $0.usd / Double($0.packG) * 100 } ?? 0
        return Totals(m.cal, m.protein, m.carbs, m.fiber, m.fat, price, 0, 0) * (grams / 100)
    }

    mutating func run() -> PlanResult {
        var short: [Slot] = []
        if breakfasts.isEmpty { short.append(.breakfast) }
        if lunches.isEmpty { short.append(.lunch) }
        if dinners.count < 4 || !dinners.contains(where: lunches.contains) { short.append(.dinner) }
        if !short.isEmpty {
            return .tooFewRecipes(short, choices: [.moreCookingTime, .moreTools, .fewerDislikes])
        }

        var menu = firstMenu()
        var days = (0..<7).map { solve(menu, day: $0) }
        var best = score(menu, days)
        // Change one thing at a time and keep it when the week gets better
        for _ in 0..<300 {
            guard let (next, changed) = mutate(menu) else { continue }
            var nextDays = days
            for day in changed { nextDays[day] = solve(next, day: day) }
            let nextScore = score(next, nextDays)
            if nextScore < best { (menu, days, best) = (next, nextDays, nextScore) }
        }

        let week = days.map(\.day)
        if week.contains(where: { $0.macros.cal < floor }) {
            return .underFloor(choices: Miss.calories.choices)
        }
        return .week(WeekPlan(days: week, misses: request.misses(week)))
    }

    // MARK: Menu

    private func minutes(_ dish: Int?) -> Int { dish.map { dishes[$0].recipe.totalMinutes } ?? 0 }

    private func fitsTime(_ menu: Menu) -> Bool {
        (0..<7).allSatisfy { day in
            minutes(menu.breakfasts[day % 2]) + minutes(menu.snacks[day % 2]) + minutes(menu.cooked(day))
                <= request.cookMinutes
        }
    }

    private mutating func firstMenu() -> Menu {
        let quick = breakfasts.min { minutes($0) < minutes($1) }!
        let first = dinners.filter(lunches.contains).randomElement(using: &rng)!
        let rest = dinners.filter { $0 != first }.shuffled(using: &rng).prefix(3)
        return Menu(breakfasts: [quick, quick], snacks: [nil, nil],
                    lunches: (0..<3).map { _ in lunches.randomElement(using: &rng)! },
                    dinners: [first] + rest, sideSeeds: (0..<7).map { _ in rng.next() })
    }

    // Returns the new menu and the days it touches, or nil when the change is not allowed
    private mutating func mutate(_ old: Menu) -> (Menu, [Int])? {
        var menu = old
        let changed: [Int]
        switch Int.random(in: 0..<10, using: &rng) {
        case 0:
            let i = Int.random(in: 0..<2, using: &rng)
            menu.breakfasts[i] = breakfasts.randomElement(using: &rng)!
            changed = Array(stride(from: i, to: 7, by: 2))
        case 1:
            let i = Int.random(in: 0..<2, using: &rng)
            menu.snacks[i] = (snacks.map(Optional.some) + [nil]).randomElement(using: &rng)!
            changed = Array(stride(from: i, to: 7, by: 2))
        case 2...4:
            let i = Int.random(in: 0..<3, using: &rng)
            menu.lunches[i] = lunches.randomElement(using: &rng)!
            changed = [i * 2 + 1, i * 2 + 2]
        case 5...7:
            let i = Int.random(in: 0..<4, using: &rng)
            menu.dinners[i] = dinners.randomElement(using: &rng)!
            guard Set(menu.dinners).count == 4, lunches.contains(menu.dinners[0]) else { return nil }
            changed = i == 3 ? [6] : [i * 2, i * 2 + 1]
        default:
            let day = Int.random(in: 0..<7, using: &rng)
            // Often copy the sides of another day, so fewer foods have to be bought
            menu.sideSeeds[day] = Bool.random(using: &rng) ? menu.sideSeeds.randomElement(using: &rng)! : rng.next()
            changed = [day]
        }
        return fitsTime(menu) ? (menu, changed) : nil
    }

    // Lower is better
    private func score(_ menu: Menu, _ days: [SolvedDay]) -> Double {
        let mains = menu.lunches + menu.dinners
        let repeats = Double(mains.count - Set(mains).count)
        // What the week costs at the store in whole packs. This keeps the list short and wastes less
        var grams: [String: Double] = [:]
        for meal in days.flatMap(\.day.meals) {
            for side in meal.sides { grams[side.foodId, default: 0] += side.grams }
            guard let dish = meal.recipeId.flatMap({ byId[$0] }) else { continue }
            for item in dish.ingredients {
                grams[item.foodId, default: 0] += item.grams * meal.servings / Double(dish.servings)
            }
        }
        // Sorted, so adding up gives the same total on every run
        let store = grams.sorted { $0.key < $1.key }.reduce(0.0) { sum, item in
            guard let price = foods[item.key]?.price else { return sum }
            return sum + (item.value * people / Double(price.packG)).rounded(.up) * price.usd / people
        }
        return days.reduce(0) { $0 + $1.error } + 0.5 * repeats + 0.1 * store + offStyle(menu)
    }

    // Cheap bean dishes would win every time, so people who eat meat or eggs get a nudge towards them
    private func offStyle(_ menu: Menu) -> Double {
        func has(_ dish: Int) -> Bool { dishes[dish].recipe.has(request.diet) }
        switch request.diet {
        case .nonVegetarian:
            return 2 * Double((menu.lunches + menu.dinners).filter { !has($0) }.count)
        case .eggetarian:
            return 2 * Double((0..<7).filter { !has(menu.breakfasts[$0 % 2]) && !has(menu.lunch($0)) && !has(menu.dinner($0)) }.count)
        case .vegetarian, .vegan, .jain: return 0
        }
    }

    // MARK: One day

    private func allowed(_ side: SideFood, within limit: Int) -> Bool {
        guard side.minutes <= limit, let food = foods[side.id], food.price != nil else { return false }
        return food.fits(diet: request.diet, allergies: request.allergies, dislikes: request.dislikes)
            && (side.tools.isEmpty || !request.tools.isDisjoint(with: side.tools))
    }

    private func knobs(_ menu: Menu, day: Int) -> [Knob] {
        var rng = SplitMix(state: menu.sideSeeds[day])
        var result: [Knob] = []
        let left = request.cookMinutes - minutes(menu.breakfasts[day % 2]) - minutes(menu.snacks[day % 2])
        // No soy chunks next to a soy chunk curry
        var inDish = [Set<String>](repeating: [], count: 4)
        func dish(_ index: Int?, _ slot: Int) {
            guard let index else { return }
            inDish[slot] = Set(dishes[index].recipe.ingredients.map(\.foodId)).subtracting(["oil"])
            result.append(Knob(slot: slot, food: nil, step: 0.25, perStep: dishes[index].perServing * 0.25,
                               range: 3...8, count: 4))
        }
        // atLeast keeps the food on the plate even when the numbers do not need it
        func side(_ options: [SideFood], _ slot: Int, atLeast: Int = 0) {
            guard let pick = options.filter({ allowed($0, within: left) && !inDish[slot].contains($0.id) }).randomElement(using: &rng), let food = foods[pick.id] else { return }
            result.append(Knob(slot: slot, food: pick.id, step: pick.step, perStep: Self.totals(food, pick.step),
                               range: atLeast...pick.maxSteps, count: atLeast))
        }
        dish(menu.breakfasts[day % 2], 0)
        side(Sides.breakfastCarbs, 0)
        side(Sides.fruit, 0)
        side(Sides.lightProtein, 0)
        side(Sides.seedsAndNuts, 0)
        for (slot, main) in [(1, menu.lunch(day)), (3, menu.dinner(day))] {
            dish(main, slot)
            side(Sides.mainCarbs.contains(where: { allowed($0, within: left) }) ? Sides.mainCarbs : Sides.backupCarbs, slot)
            side(Sides.mainVeg, slot, atLeast: 2)
            side(Sides.mainProtein, slot)
            side(Sides.mainFat, slot)
        }
        dish(menu.snacks[day % 2], 2)
        side(Sides.fruit, 2, atLeast: 1)
        side(Sides.lightProtein, 2)
        side(Sides.seedsAndNuts, 2)
        return result
    }

    private func solve(_ menu: Menu, day: Int) -> SolvedDay {
        var knobs = knobs(menu, day: day)
        var total = Totals()
        var slots = SIMD4<Double>()
        for k in knobs {
            total += k.perStep * Double(k.count)
            slots[k.slot] += k.perStep[0] * Double(k.count)
        }
        var best = error(total, slots)

        // Turn one knob, then try trading one against another. Stop when nothing helps
        func shift(_ i: Int, _ by: Int, _ total: inout Totals, _ slots: inout SIMD4<Double>) -> Bool {
            guard knobs[i].range.contains(knobs[i].count + by) else { return false }
            total += knobs[i].perStep * Double(by)
            slots[knobs[i].slot] += knobs[i].perStep[0] * Double(by)
            return true
        }
        for _ in 0..<80 {
            var move: [(Int, Int)] = []
            for i in knobs.indices {
                for by in [-2, -1, 1, 2] {
                    var (t, s) = (total, slots)
                    guard shift(i, by, &t, &s) else { continue }
                    let e = error(t, s)
                    if e < best - 1e-9 { (best, move) = (e, [(i, by)]) }
                }
            }
            if move.isEmpty {
                for i in knobs.indices {
                    for a in [-1, 1] {
                        var (t1, s1) = (total, slots)
                        guard shift(i, a, &t1, &s1) else { continue }
                        for j in knobs.indices where j > i {
                            for b in [-1, 1] {
                                var (t, s) = (t1, s1)
                                guard shift(j, b, &t, &s) else { continue }
                                let e = error(t, s)
                                if e < best - 1e-9 { (best, move) = (e, [(i, a), (j, b)]) }
                            }
                        }
                    }
                }
            }
            if move.isEmpty { break }
            for (i, by) in move {
                _ = shift(i, by, &total, &slots)
                knobs[i].count += by
            }
        }

        let recipes: [Int?] = [menu.breakfasts[day % 2], menu.lunch(day), menu.snacks[day % 2], menu.dinner(day)]
        let batches: [Int?] = [nil, day == 0 ? 0 : 4 + (day - 1) / 2, nil, day / 2]
        let meals = Slot.allCases.enumerated().map { index, slot in
            let mine = knobs.filter { $0.slot == index }
            return PlannedMeal(
                slot: slot, recipeId: recipes[index].map { dishes[$0].recipe.id },
                servings: mine.first { $0.food == nil }.map { Double($0.count) * $0.step } ?? 0,
                sides: mine.compactMap { k in
                    guard let food = k.food, k.count > 0 else { return nil }
                    return Ingredient(foodId: food, grams: Double(k.count) * k.step)
                }, batch: batches[index])
        }
        let macros = Macros(cal: total[0], protein: total[1], carbs: total[2], fiber: total[3], fat: total[4])
        return SolvedDay(day: PlannedDay(meals: meals, macros: macros, cost: total[5]), error: best)
    }

    // How far a day is from the targets. Leaving an accepted range costs far more than anything else
    private func error(_ t: Totals, _ slots: SIMD4<Double>) -> Double {
        let target = Double(request.targets.calories)
        let protein = Double(request.targets.proteinG)
        func under(_ value: Double, _ limit: Double) -> Double { max(0, limit - value) / limit }
        func over(_ value: Double, _ limit: Double) -> Double { max(0, value - limit) / limit }
        func outside(_ miss: Double) -> Double { miss > 0 ? 5 + 100 * miss : 0 }

        var e = 8 * abs(t[0] - target) / target
        // The floor beats everything, even a budget that is far too small
        if t[0] < floor { e += 1000 + 10_000 * under(t[0], floor) }
        e += outside(under(t[0], ranges.calories.lowerBound)) + outside(over(t[0], ranges.calories.upperBound))
        e += 6 * under(t[1], protein) + 5 * over(t[1], 1.15 * protein) + outside(under(t[1], ranges.minProtein))
        e += 2 * under(t[3], Double(request.targets.fiberG)) + 2 * over(t[3], 60) + outside(under(t[3], ranges.minFiber))
        e += 3 * over(t[4] * 9, 0.35 * target) + outside(under(t[4], ranges.minFat))
        if let dailyBudget { e += 0.5 * t[5] / dailyBudget + outside(over(t[5], dailyBudget)) }

        // Rough share of the day for breakfast, lunch, snack and dinner
        let low = SIMD4(0.20, 0.27, 0.08, 0.27), high = SIMD4(0.28, 0.35, 0.17, 0.37)
        let share = slots / max(1, t[0])
        for i in 0..<4 { e += 4 * (max(0, low[i] - share[i]) + max(0, share[i] - high[i])) }
        return e
    }
}
