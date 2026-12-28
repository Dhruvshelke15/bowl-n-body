import DietCore
import Foundation
import SwiftData

enum Step { case welcome, health, birthDate, body, activity, food }

// What the person has typed so far. Nothing is stored until the last page
struct Draft {
    var name = ""
    var answers: [HealthFlag: Bool] = [:]
    var day = ""
    var month: Int?
    var year = ""
    var sex: Sex?
    var height = ""
    var inches = ""
    var weight = ""
    var goal: Goal?
    var goalWeight = ""
    var waist = ""
    var activity: Activity?
    var liftDays = 0
    var cardioDays = 0
    var cardioType = ""
    var watchCalories = ""
    var diet: DietType?
    var allergies: Set<String> = []
    var dislikes: Set<String> = []
    // Most kitchens have these. Without any tools there are too few recipes
    var tools: Set<String> = ["stove", "microwave", "fridge"]
    var cookMinutes = 30
    var budget = ""
    var people = 1
    private(set) var usesPounds: Bool
    private(set) var usesFeet: Bool

    init(profile: Profile?, weight: WeightEntry?) {
        let isUS = Locale.current.measurementSystem == .us
        usesPounds = UserDefaults.standard.object(forKey: "usesPounds") as? Bool ?? isUS
        usesFeet = UserDefaults.standard.object(forKey: "usesFeet") as? Bool ?? isUS
        guard let p = profile else { return }
        name = p.name
        for question in healthQuestions { answers[question.flag] = p.healthFlags.contains(question.flag) }
        if let date = p.birthDate {
            let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)
            day = String(parts.day!)
            month = parts.month
            year = String(parts.year!)
        }
        sex = p.sex
        setHeight(p.heightCm)
        self.weight = weightText(weight?.kg)
        goal = p.goal
        goalWeight = weightText(p.goalKg)
        waist = lengthText(p.waistCm)
        activity = p.activity
        liftDays = p.liftDays
        cardioDays = p.cardioDays
        cardioType = p.cardioType
        watchCalories = text(p.watchCalories)
        diet = p.dietType
        allergies = Set(p.allergies)
        dislikes = Set(p.dislikes)
        tools = Set(p.tools)
        cookMinutes = p.cookMinutes
        budget = text(p.monthlyBudget)
        people = p.people
    }

    // MARK: Values

    var flags: Set<HealthFlag> { Set(answers.filter(\.value).keys) }

    var born: Date? {
        guard let d = Int(day), let month, let y = Int(year) else { return nil }
        return DietCore.birthDate(year: y, month: month, day: d)
    }

    var heightCm: Double? {
        guard let first = number(height) else { return nil }
        guard usesFeet else { return first }
        let rest = inches.isEmpty ? 0 : number(inches)
        guard let rest, (0..<12).contains(rest) else { return nil }
        return cm(feet: first, inches: rest)
    }

    var weightKg: Double? { kilos(weight) }
    var goalKg: Double? { goal == .maintain ? weightKg : kilos(goalWeight) }
    var waistCm: Double? { number(waist).map { usesFeet ? cm(feet: 0, inches: $0) : $0 } }

    // Some gates end the form early, so nobody is asked for more than needed
    var steps: [Step] {
        if earlyGate(flags: flags, age: nil) == .noNumbers { return [.welcome, .health, .food] }
        if let born, earlyGate(flags: flags, age: age(bornOn: born)) != nil { return [.welcome, .health, .birthDate] }
        return [.welcome, .health, .birthDate, .body, .activity, .food]
    }

    // MARK: Units

    mutating func usePounds(_ on: Bool) {
        let (now, target) = (kilos(weight), kilos(goalWeight))
        usesPounds = on
        UserDefaults.standard.set(on, forKey: "usesPounds")
        weight = weightText(now)
        goalWeight = weightText(target)
    }

    mutating func useFeet(_ on: Bool) {
        let (tall, around) = (heightCm, waistCm)
        usesFeet = on
        UserDefaults.standard.set(on, forKey: "usesFeet")
        setHeight(tall)
        waist = lengthText(around)
    }

    private mutating func setHeight(_ value: Double?) {
        inches = ""
        guard let value else { height = ""; return }
        if usesFeet {
            let parts = feetAndInches(fromCm: value)
            height = String(parts.feet)
            inches = text(parts.inches)
        } else {
            height = text(value)
        }
    }

    private func kilos(_ s: String) -> Double? { number(s).map { usesPounds ? kg(fromPounds: $0) : $0 } }
    private func weightText(_ kg: Double?) -> String { text(kg.map { usesPounds ? pounds(fromKg: $0) : $0 }) }
    private func lengthText(_ cm: Double?) -> String { text(cm.map { usesFeet ? $0 / 2.54 : $0 }) }
    private func number(_ s: String) -> Double? { try? Double(s, format: .number) }
    private func text(_ value: Double?) -> String {
        value.map { $0.formatted(.number.precision(.fractionLength(0...1)).grouping(.never)) } ?? ""
    }

    // MARK: Checks

    // The first thing to fix on a page, or nil when it is fine
    func problem(on step: Step) -> String? {
        switch step {
        case .welcome: return nil
        case .health:
            // A yes to the first question ends the questions, so the rest are not needed
            if earlyGate(flags: flags, age: nil) == .noNumbers { return nil }
            return healthQuestions.allSatisfy { answers[$0.flag] != nil } ? nil : "Answer every question to go on."
        case .birthDate:
            guard let born else { return "Enter a real date, with a 4 digit year." }
            return born <= .now && age(bornOn: born) <= FormLimits.maxAge ? nil : "Check the year."
        case .body: return bodyProblem
        case .activity:
            if activity == nil { return "Pick your activity level." }
            return optionalProblem(watchCalories, in: 0...3000, "Check your watch calories. Use the active number, not the total.")
        case .food:
            if diet == nil { return "Pick your diet type." }
            return optionalProblem(budget, in: FormLimits.monthlyBudget, "Check your budget, or leave it empty.")
        }
    }

    private var bodyProblem: String? {
        if sex == nil { return "Pick which formula to use." }
        guard let heightCm, FormLimits.heightCm.contains(heightCm) else { return "Check your height." }
        guard let weightKg, FormLimits.weightKg.contains(weightKg) else { return "Check your weight." }
        guard let goal else { return "Pick a goal." }
        guard let goalKg, FormLimits.weightKg.contains(goalKg) else { return "Check your goal weight." }
        if !goalWeightFits(goal, weightKg: weightKg, goalKg: goalKg) {
            return goal == .lose ? "To lose weight, the goal must be under your weight now."
                : "To gain weight, the goal must be over your weight now."
        }
        if !waist.isEmpty {
            guard let waistCm, FormLimits.waistCm.contains(waistCm) else {
                return "Check your waist, or leave it empty."
            }
        }
        return nil
    }

    private func optionalProblem(_ s: String, in range: ClosedRange<Double>, _ message: String) -> String? {
        if s.isEmpty { return nil }
        guard let value = number(s), range.contains(value) else { return message }
        return nil
    }

    // MARK: Save

    func save(to existing: Profile?, latest: WeightEntry?, in context: ModelContext) throws {
        let p = existing ?? Profile()
        if existing == nil { context.insert(p) }
        let done = steps
        p.name = name.trimmingCharacters(in: .whitespacesAndNewlines)

        // A clinician yes only counts for the conditions it was given for
        let clinical = Set(HealthFlag.clinical)
        let keepOk = p.healthFlags.contains(.clinicianOk)
            && clinical.intersection(p.healthFlags) == clinical.intersection(flags)
        p.healthFlags = Array(keepOk ? flags.union([.clinicianOk]) : flags)

        if done.contains(.birthDate) { p.birthDate = born }
        if done.contains(.body), let weightKg {
            // New numbers start fresh. The same numbers keep earlier changes.
            // The form was filled with the last weigh in, so that is what a typed weight is compared to
            func moved(_ a: Double?, _ b: Double?) -> Bool { a == nil || b == nil || abs(a! - b!) >= 0.1 }
            if p.targetKg == nil || moved(latest?.kg, weightKg) || p.goal != goal || goal != .maintain && moved(p.goalKg, goalKg) {
                if p.goal != goal { p.pace = nil }
                p.targetKg = weightKg
                p.goalKg = goalKg
                p.adjustment = 0
                p.lastChange = Day.today
                p.breakUntil = nil
            }
            if goal != .lose { p.dietStart = nil } else if p.goal != .lose || p.dietStart == nil { p.dietStart = Day.today }
            if let waistCm, moved(p.waistCm, waistCm) { context.insert(WaistEntry(cm: waistCm)) }
            p.sex = sex
            p.heightCm = heightCm
            p.goal = goal
            p.waistCm = waistCm
            if let latest, Calendar.current.isDateInToday(latest.date) {
                latest.kg = weightKg
            } else if latest.map({ abs($0.kg - weightKg) > 0.05 }) ?? true {
                context.insert(WeightEntry(kg: weightKg))
            }
        }
        if done.contains(.activity) {
            p.activity = activity
            p.liftDays = liftDays
            p.cardioDays = cardioDays
            p.cardioType = cardioDays == 0 ? "" : cardioType
            p.watchCalories = number(watchCalories)
        }
        if done.contains(.food) {
            p.dietType = diet
            p.allergies = allergies.sorted()
            p.dislikes = dislikes.sorted()
            p.tools = tools.sorted()
            p.cookMinutes = cookMinutes
            p.monthlyBudget = number(budget)
            p.people = people
        }
        try context.save()
    }
}
