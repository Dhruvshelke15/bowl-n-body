// The assistant turns words into one of these changes. It never picks grams, calories or prices.
// Everything it asks for goes through the same rules as the rest of the app

public struct AssistantAction: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case swap, week
        // The person may need help with food worries, so show support and change nothing
        case care
    }
    public enum Aim: String, Codable, Sendable {
        case cheaper, moreProtein = "more_protein", moreFiber = "more_fiber", lessCooking = "less_cooking"
    }

    public var type: Kind
    // Swap one meal. Recipes are in order, best first. For a week they are the ones to include
    public var day: Int?
    public var slot: Slot?
    public var recipeIds: [String]?
    // The kind of food asked for. A swap stays inside the diet type. A week changes the diet type, so the
    // app says that in the offer
    public var diet: DietType?
    // Changes that need a new week. Allergies are missing on purpose
    public var skipFoods: [String]?
    public var allowFoods: [String]?
    public var cookMinutes: Int?
    public var monthlyBudget: Double?
    public var aim: Aim?

    public init(type: Kind, day: Int? = nil, slot: Slot? = nil, recipeIds: [String]? = nil, diet: DietType? = nil, skipFoods: [String]? = nil,
                allowFoods: [String]? = nil, cookMinutes: Int? = nil, monthlyBudget: Double? = nil, aim: Aim? = nil) {
        self.type = type
        self.day = day
        self.slot = slot
        self.recipeIds = recipeIds
        self.diet = diet
        self.skipFoods = skipFoods
        self.allowFoods = allowFoods
        self.cookMinutes = cookMinutes
        self.monthlyBudget = monthlyBudget
        self.aim = aim
    }
}

public enum Proposal: Sendable {
    // Exact is false when nothing asked for fits, so these are the closest meals
    case swap(MealRef, [SwapOption], exact: Bool)
    // The request holds the new answers. Missing lists wanted recipes that did not fit
    case week(WeekPlan, PlanRequest, missing: [String])
    case locked
    // A single meal of this kind is not part of the diet type
    case outsideDiet(DietType)
    case nothingFits
    case notUnderstood
}

extension FoodData {
    public func proposal(for action: AssistantAction, days: [PlannedDay], locked: Set<MealRef>,
                         eatenToday: [PlannedMeal], request: PlanRequest, seed: UInt64) -> Proposal {
        switch action.type {
        case .care: .notUnderstood
        case .swap: swapProposal(action, days: days, locked: locked, request: request)
        case .week: weekProposal(action, eatenToday: eatenToday, request: request, seed: seed)
        }
    }

    private func swapProposal(_ action: AssistantAction, days: [PlannedDay], locked: Set<MealRef>,
                              request: PlanRequest) -> Proposal {
        guard let day = action.day, days.indices.contains(day), let slot = action.slot else { return .notUnderstood }
        let ref = MealRef(day: day, slot: slot)
        if locked.contains(ref) { return .locked }
        var options = swaps(for: ref, in: days, request: request, locked: locked)
        if let diet = action.diet {
            let allowed: [DietType] = switch request.diet {
            case .nonVegetarian: DietType.allCases
            case .eggetarian: [.eggetarian, .vegetarian, .vegan, .jain]
            case .vegetarian: [.vegetarian, .vegan, .jain]
            case .vegan, .jain: [request.diet]
            }
            guard allowed.contains(diet) else { return .outsideDiet(diet) }
            options = options.filter { isKind($0.meal, diet) }
        }
        let wanted = action.recipeIds ?? []
        if let match = wanted.lazy.compactMap({ id in options.first { $0.id == id } }).first {
            return .swap(ref, [match], exact: true)
        }
        return options.isEmpty ? .nothingFits : .swap(ref, Array(options.prefix(3)), exact: wanted.isEmpty)
    }

    private func isKind(_ meal: PlannedMeal, _ diet: DietType) -> Bool {
        let dish = meal.recipeId.flatMap(recipe)
        switch diet {
        case .nonVegetarian, .eggetarian: return dish?.has(diet) ?? false
        case .vegetarian, .vegan, .jain:
            return dish?.has(diet) ?? true && meal.sides.allSatisfy { foods[$0.foodId]?.allowedDiets.contains(diet) ?? false }
        }
    }

    private func weekProposal(_ action: AssistantAction, eatenToday: [PlannedMeal], request old: PlanRequest,
                              seed: UInt64) -> Proposal {
        var request = old
        request.diet = action.diet ?? old.diet
        let skip = action.skipFoods ?? [], allow = action.allowFoods ?? []
        guard (skip + allow).allSatisfy({ foods[$0] != nil }) else { return .notUnderstood }
        request.dislikes = old.dislikes.union(skip).subtracting(allow)
        if let minutes = action.cookMinutes {
            guard FormLimits.cookMinutes.contains(minutes) else { return .notUnderstood }
            request.cookMinutes = minutes
        }
        if let budget = action.monthlyBudget {
            guard FormLimits.monthlyBudget.contains(budget) else { return .notUnderstood }
            request.monthlyBudget = budget
        }

        // Plan a few weeks and keep the one that misses the fewest targets, then fits the wish best
        let wanted = Set(action.recipeIds ?? [])
        var best: (plan: WeekPlan, score: (Double, Double, Double))?
        for step in 0..<12 {
            guard case .week(let plan) = planWeek(request, seed: seed &+ UInt64(step)) else { continue }
            let used = Set(plan.days.flatMap(\.meals).compactMap(\.recipeId))
            let score = (Double(plan.misses.count), -Double(wanted.intersection(used).count),
                         cost(of: plan, aim: action.aim, people: request.people))
            if best == nil || score < best!.score { best = (plan, score) }
        }
        guard var plan = best?.plan else { return .nothingFits }
        // Show the same first day that will be saved
        if !eatenToday.isEmpty {
            guard let first = try? keepEaten(eatenToday, in: plan.days[0], request: request) else { return .nothingFits }
            let days = [first] + plan.days.dropFirst()
            plan = WeekPlan(days: days, misses: request.misses(days))
        }
        let used = Set(plan.days.flatMap(\.meals).compactMap(\.recipeId))
        return .week(plan, request, missing: wanted.subtracting(used).filter { recipe($0) != nil }.sorted())
    }

    // Lower is better
    private func cost(of plan: WeekPlan, aim: AssistantAction.Aim?, people: Int) -> Double {
        switch aim {
        case nil: 0
        case .cheaper: groceryList(plan.days, people: people, stock: [:]).reduce(0) { $0 + $1.costToBuy }
        case .moreProtein: -plan.days.reduce(0) { $0 + $1.macros.protein }
        case .moreFiber: -plan.days.reduce(0) { $0 + $1.macros.fiber }
        case .lessCooking: Double(plan.days.indices.reduce(0) { $0 + cookMinutes($1, in: plan.days) })
        }
    }
}

// Checked on the phone before anything is sent.
// ponytail: a short word list, so it misses things. The assistant can also answer with care
public func needsCare(_ text: String) -> Bool {
    let text = text.lowercased()
    return ["binge", "binging", "purge", "purging", "throw up", "throwing up", "vomit", "laxative", "starve", "starving",
            "stop eating", "not eat for", "eating disorder", "anorexi", "bulimi", "hate my body", "kill myself",
            "hurt myself", "suicid"].contains { text.contains($0) }
}

// Numbers for food or medicine must come from the app, so a reply with one, or with any big number, is not shown
public func isSafeReply(_ text: String) -> Bool {
    text.firstMatch(of: /(?i)\d[\d,.]*\s*(k?cal|calorie|mg\b|mcg|iu\b|g\b|gram)|\d{3,}|\d,\d{3}/) == nil
}
