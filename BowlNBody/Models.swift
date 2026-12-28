import DietCore
import Foundation
import SwiftData

// Body fields are optional because some gates stop the form before asking for them
@Model final class Profile {
    var name = ""
    var healthFlags: [HealthFlag] = []
    var birthDate: Date?
    var sex: Sex?
    var heightCm: Double?
    var goalKg: Double?
    var goal: Goal?
    var waistCm: Double?
    var activity: Activity?
    var liftDays = 0
    var cardioDays = 0
    var cardioType = ""
    var watchCalories: Double?
    var dietType: DietType?
    var allergies: [String] = []
    var dislikes: [String] = []
    var tools: [String] = []
    var cookMinutes = 30
    var monthlyBudget: Double?
    var people = 1

    // The weight the targets were made for. Weigh ins do not change it, so the plan stays put
    var targetKg: Double?
    // Calories added or taken off after a suggestion
    var adjustment = 0
    // Calories a day to take off or add, picked with the weeks slider. Nil is the fastest safe pace
    var pace: Int?
    // Take off a bit for food that is easy to miss when logging
    var usesBuffer = false
    // Days as numbers, such as 20261225
    var dietStart: Int?
    var lastChange: Int?
    var breakUntil: Int?
    var hideSuggestionsUntil: Int?
    // Said yes to sending chat words and meals to the assistant
    var assistantAllowed = false

    init() {}

    func isOnBreak(_ today: Int) -> Bool { breakUntil.map { today < $0 } ?? false }

    func body(kg: Double, today: Int) -> BodyInput? {
        guard let birthDate, let sex, let heightCm, let goalKg, let goal, let activity, dietType != nil else { return nil }
        return BodyInput(
            sex: sex, age: DietCore.age(bornOn: birthDate), heightCm: heightCm, weightKg: kg, goalWeightKg: goalKg,
            goal: isOnBreak(today) ? .maintain : goal, activity: activity, liftDays: liftDays, flags: Set(healthFlags), pace: pace,
            buffer: usesBuffer ? 150 : nil, watchCalories: watchCalories)
    }

    // Nil means the form is not finished
    func result(weights: [WeightEntry], today: Int) -> TargetResult? {
        if let early = earlyGate(flags: Set(healthFlags), age: birthDate.map { DietCore.age(bornOn: $0) }) { return early }
        guard let latest = weights.max(by: { $0.date < $1.date }),
              let input = body(kg: targetKg ?? latest.kg, today: today) else { return nil }
        // The gates also look at the real weight now, so someone who has lost too much is stopped
        if let average = averageKg(weights), let now = body(kg: average, today: today),
           case .blocked(let reason) = calculateTargets(now) { return .blocked(reason) }
        return calculateTargets(input, adjustment: isOnBreak(today) ? 0 : adjustment)
    }

    func suggestion(weights: [WeightEntry], today: Int) -> Suggestion? {
        guard !isOnBreak(today), today >= hideSuggestionsUntil ?? 0, let latest = weights.max(by: { $0.date < $1.date }),
              let input = body(kg: targetKg ?? latest.kg, today: today) else { return nil }
        return DietCore.suggestion(ProgressInput(
            weighIns: weights.map(\.weighIn), today: Day.count(today), body: input, adjustment: adjustment,
            lastChange: lastChange.map(Day.count) ?? 0, dietStart: dietStart.map(Day.count)))
    }

    // A new pace starts fresh, without earlier small changes
    func setPace(_ calories: Int, averageKg: Double, today: Int) {
        pace = calories
        targetKg = averageKg
        adjustment = 0
        lastChange = today
    }

    // Only runs after the person taps yes
    func apply(_ suggestion: Suggestion, averageKg: Double, today: Int) {
        lastChange = today
        switch suggestion {
        case .eatMore(let calories): adjustment += calories
        case .plateau(let cut): adjustment -= cut ?? 0
        case .newTargets:
            targetKg = averageKg
            adjustment = 0
        case .goalReached:
            goal = .maintain
            pace = nil
            goalKg = averageKg
            targetKg = averageKg
            adjustment = 0
            dietStart = nil
        case .dietBreak:
            let end = Day.adding(7, to: today)
            breakUntil = end
            dietStart = end
            lastChange = end
        }
    }
}

// The average of the 7 days up to the last weigh in
func averageKg(_ weights: [WeightEntry]) -> Double? {
    let all = weights.map(\.weighIn)
    guard let last = all.map(\.day).max() else { return nil }
    return weekAverage(all, on: last)
}

extension Profile {
    func planRequest(_ targets: Targets) -> PlanRequest? {
        guard let sex, let goalKg, let dietType else { return nil }
        return PlanRequest(targets: targets, sex: sex, goalKg: goalKg, diet: dietType, allergies: Set(allergies),
                           dislikes: Set(dislikes), tools: Set(tools), cookMinutes: cookMinutes,
                           monthlyBudget: monthlyBudget, people: people)
    }
}

@Model final class WeightEntry {
    var date: Date
    var kg: Double

    init(date: Date = .now, kg: Double) {
        self.date = date
        self.kg = kg
    }

    var weighIn: WeighIn { WeighIn(day: Day.count(Day.key(date)), kg: kg) }
}

@Model final class WaistEntry {
    var date: Date
    var cm: Double

    init(date: Date = .now, cm: Double) {
        self.date = date
        self.cm = cm
    }
}

// One ticked item. Weekly items use the Monday of that week
@Model final class CheckEntry {
    var date: Int
    var itemKey: String

    init(date: Int, itemKey: String) {
        self.date = date
        self.itemKey = itemKey
    }
}

@Model final class PhotoEntry {
    var date: Date
    var fileName: String

    init(date: Date = .now, fileName: String) {
        self.date = date
        self.fileName = fileName
    }
}

enum Store {
    // Health data stays on this phone: no iCloud sync, and left out of iCloud backups
    static let folder: URL = {
        #if DEBUG
        if let name = ProcessInfo.processInfo.environment["UITEST_STORE"] {
            return URL.temporaryDirectory.appending(path: name)
        }
        #endif
        return URL.applicationSupportDirectory.appending(path: "Private")
    }()

    static func open() throws -> ModelContainer {
        var folder = folder
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        let config = ModelConfiguration(url: folder.appending(path: "diet.store"), cloudKitDatabase: .none)
        return try ModelContainer(for: Profile.self, WeightEntry.self, PlanDay.self, PriceOverride.self,
                                  GroceryItem.self, WaistEntry.self, CheckEntry.self, PhotoEntry.self,
                                  configurations: config)
    }
}

extension FoodData {
    // The files ship inside the app, so a failure here is a build mistake
    static let bundled: FoodData = {
        func file(_ name: String) throws -> Data {
            try Data(contentsOf: Bundle.main.url(forResource: name, withExtension: "json")!)
        }
        return try! FoodData(foods: file("foods"), recipes: file("recipes"))
    }()
}
