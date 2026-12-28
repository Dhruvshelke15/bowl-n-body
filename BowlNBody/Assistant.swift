import DietCore
import Foundation

// What leaves the phone. Keep this to the words typed, the planned meals and the recipes that fit.
// Never add the name, age, weight, health answers, allergies or skipped foods
struct AssistantRequest: Encodable, Sendable {
    struct Turn: Encodable, Sendable { let fromUser: Bool, text: String }
    struct Meal: Encodable, Sendable { let day: Int, dayName: String, slot: Slot, title: String, canChange: Bool }
    struct Dish: Encodable, Sendable { let id, name: String, slots: [String], minutes: Int, foods: [String] }
    struct Item: Encodable, Sendable { let id, name: String }

    let turns: [Turn]
    let meals: [Meal]
    let recipes: [Dish]
    // Every food in the app, so it says nothing about the person
    let foods: [Item]

    init(turns: [Turn], week: Week, request: PlanRequest) {
        self.turns = turns
        meals = week.days.indices.filter { $0 >= week.todayIndex }.flatMap { day in
            Slot.allCases.map { slot in
                let ref = MealRef(day: day, slot: slot)
                return Meal(day: day, dayName: Day.name(week.saved[day].date, today: week.today), slot: slot,
                            title: week.days[ref].title, canChange: !week.locked.contains(ref))
            }
        }
        recipes = week.data.recipes(diet: request.diet, allergies: request.allergies, dislikes: request.dislikes).map {
            Dish(id: $0.id, name: $0.name, slots: $0.slots, minutes: $0.totalMinutes, foods: $0.ingredients.map(\.foodId))
        }
        foods = week.data.foods.values.sorted { $0.id < $1.id }.map { Item(id: $0.id, name: $0.name) }
    }
}

struct AssistantReply: Decodable, Sendable {
    let message: String
    var action: AssistantAction?
}

struct Assistant: Sendable {
    let isPractice: Bool
    let send: @Sendable (AssistantRequest) async throws -> AssistantReply

    // The server in the server folder
    private static let server = URL(string: "https://bowl-n-body.vitorr.workers.dev/ask")!

    static var current: Assistant? {
        #if DEBUG
        let env = ProcessInfo.processInfo.environment
        // Lets a test build talk to a server on the Mac
        if let url = env["ASSISTANT_URL"].flatMap(URL.init) { return online(url) }
        // UI tests use the practice version, so they send nothing and cost nothing
        return env["UITEST_STORE"] == nil ? online(server) : Assistant(isPractice: true, send: practice)
        #else
        // Off in the App Store until the assistant list in docs/RELEASE.md is done
        return nil
        #endif
    }

    // The key for the AI stays on the server
    private static func online(_ url: URL) -> Assistant {
        Assistant(isPractice: false) { question in
            var request = URLRequest(url: url, timeoutInterval: 45)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(question)
            // No cookies or cache, so nothing about the chat stays on the phone
            let (data, response) = try await URLSession(configuration: .ephemeral).data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            return try JSONDecoder().decode(AssistantReply.self, from: data)
        }
    }

    #if DEBUG
    // Spots a few words, so the screen can be tried and tested without a server
    @Sendable private static func practice(_ request: AssistantRequest) async throws -> AssistantReply {
        let text = request.turns.last?.text.lowercased() ?? ""
        try await Task.sleep(for: .milliseconds(300))
        if text.contains("offline") { throw URLError(.notConnectedToInternet) }
        let words = text.split { !$0.isLetter }.map(String.init).filter { $0.count > 3 }
        func matches(_ id: String) -> Bool { words.contains { id.contains($0) } }

        // Non vegetarian goes first, since it holds the word vegetarian
        let kinds: [(String, DietType)] = [("non veg", .nonVegetarian), ("meat", .nonVegetarian), ("vegetarian", .vegetarian),
                                           ("egg", .eggetarian), ("vegan", .vegan), ("jain", .jain)]
        let diet = kinds.first { text.contains($0.0) }?.1

        if let slot = Slot.allCases.first(where: { text.contains($0.rawValue) }) {
            let day = (request.meals.first?.day ?? 0) + (text.contains("tomorrow") ? 1 : 0)
            let ids = diet != nil ? [] : request.recipes.filter { dish in matches(dish.id) || dish.foods.contains(where: matches) }.map(\.id)
            return AssistantReply(message: "Here is what I found.",
                                  action: AssistantAction(type: .swap, day: day, slot: slot, recipeIds: ids, diet: diet))
        }
        if let diet, text.contains("week") || text.contains("switch") {
            return AssistantReply(message: "Here is a week like that.", action: AssistantAction(type: .week, diet: diet))
        }
        let foods = request.foods.map(\.id).filter(matches)
        if !foods.isEmpty, ["without", "don't like", "no ", "skip"].contains(where: text.contains) {
            return AssistantReply(message: "Here is a week without that.",
                                  action: AssistantAction(type: .week, skipFoods: foods))
        }
        let aims: [(String, AssistantAction.Aim)] = [("cheap", .cheaper), ("protein", .moreProtein), ("fiber", .moreFiber),
                                                     ("less cooking", .lessCooking), ("quick", .lessCooking)]
        if let aim = aims.first(where: { text.contains($0.0) })?.1 {
            return AssistantReply(message: "Here is a new week.", action: AssistantAction(type: .week, aim: aim))
        }
        if text.contains("week") {
            return AssistantReply(message: "Here is a new week.", action: AssistantAction(type: .week))
        }
        if text.contains("number") { return AssistantReply(message: "You should eat 900 calories.") }
        return AssistantReply(message: "I can swap a meal or make a new week. Tell me what you would like.")
    }
    #endif
}
