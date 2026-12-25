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

    init() {}

    // Nil means the form is not finished
    func result(weightKg: Double?) -> TargetResult? {
        let age = birthDate.map { DietCore.age(bornOn: $0) }
        if let early = earlyGate(flags: Set(healthFlags), age: age) { return early }
        guard let age, let sex, let heightCm, let weightKg, let goalKg, let goal, let activity, dietType != nil
        else { return nil }
        return calculateTargets(BodyInput(
            sex: sex, age: age, heightCm: heightCm, weightKg: weightKg, goalWeightKg: goalKg,
            goal: goal, activity: activity, liftDays: liftDays, flags: Set(healthFlags)))
    }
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
}

enum Store {
    // Health data stays on this phone: no iCloud sync, and left out of iCloud backups
    static func open() throws -> ModelContainer {
        var folder = URL.applicationSupportDirectory.appending(path: "Private")
        #if DEBUG
        if let name = ProcessInfo.processInfo.environment["UITEST_STORE"] {
            folder = URL.temporaryDirectory.appending(path: name)
        }
        #endif
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        let config = ModelConfiguration(url: folder.appending(path: "diet.store"), cloudKitDatabase: .none)
        return try ModelContainer(for: Profile.self, WeightEntry.self, PlanDay.self,
                                  PriceOverride.self, GroceryItem.self, configurations: config)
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
