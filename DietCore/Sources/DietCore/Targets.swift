// Safety gates and calorie math. Must match calc in tools/build_data.py

public enum Sex: String, Codable, CaseIterable, Sendable { case male, female }
public enum Goal: String, Codable, CaseIterable, Sendable { case lose, maintain, gain }

public enum Activity: String, Codable, CaseIterable, Sendable {
    case sedentary, light, moderate, hard

    var factor: Double {
        switch self {
        case .sedentary: 1.2
        case .light: 1.375
        case .moderate: 1.55
        case .hard: 1.725
        }
    }
}

public enum HealthFlag: String, Codable, Sendable {
    case eatingDisorderHistory = "eating_disorder_history"
    case pregnant, breastfeeding
    case bloodThinner = "blood_thinner"
    case diabetesMedication = "diabetes_medication"
    case heartDisease = "heart_disease"
    case kidneyDisease = "kidney_disease"
    case clinicianOk = "clinician_ok"

    // These need a clinician to agree first
    public static let clinical: [HealthFlag] = [.bloodThinner, .diabetesMedication, .heartDisease, .kidneyDisease]
}

public struct BodyInput: Codable, Sendable {
    public var sex: Sex
    public var age: Int
    public var heightCm: Double
    public var weightKg: Double
    public var goalWeightKg: Double
    public var goal: Goal
    public var activity: Activity
    public var liftDays: Int
    public var flags: Set<HealthFlag>
    // Calories a day to take off or add. Nil is the fastest pace, and nothing goes past that
    public var pace: Int?
    // Calories to take off because some food is never logged. Only for losing weight. At most 150
    public var buffer: Int?
    // Active calories a day from a watch. They stand in for the activity level
    public var watchCalories: Double?

    public init(sex: Sex, age: Int, heightCm: Double, weightKg: Double, goalWeightKg: Double,
                goal: Goal, activity: Activity, liftDays: Int, flags: Set<HealthFlag> = [], pace: Int? = nil, buffer: Int? = nil,
                watchCalories: Double? = nil) {
        self.sex = sex
        self.age = age
        self.heightCm = heightCm
        self.weightKg = weightKg
        self.goalWeightKg = goalWeightKg
        self.goal = goal
        self.activity = activity
        self.liftDays = liftDays
        self.flags = flags
        self.pace = pace
        self.buffer = buffer
        self.watchCalories = watchCalories
    }
}

public struct Targets: Codable, Equatable, Sendable {
    public let bmr: Int
    public let tdee: Int
    public let calories: Int
    public let proteinG: Int
    public let fatG: Int
    public let carbsG: Int
    public let fiberG: Int
    public let weeksToGoal: Int?
    public let floorApplied: Bool
}

public enum BlockReason: String, Sendable {
    case under18 = "under_18"
    case pregnantOrBreastfeeding = "pregnant_or_breastfeeding"
    case bmiTooLowForLoss = "bmi_too_low_for_loss"
}

// Only ok carries numbers, so a gated person can never be shown a target
public enum TargetResult: Equatable, Sendable {
    case ok(Targets)
    case blocked(BlockReason)
    case noNumbers
    case needsClinician(HealthFlag)
}

// Nobody gets a target under this, unless their own maintenance is lower
public func calorieFloor(_ sex: Sex) -> Double { sex == .male ? 1500 : 1200 }

// The adjustment is a small change the person agreed to after looking at their progress
public func calculateTargets(_ input: BodyInput, adjustment: Int = 0) -> TargetResult {
    gate(input) ?? .ok(targets(input, adjustment))
}

public struct PaceOption: Equatable, Sendable {
    public let pace: Int
    public let weeks: Int
    public let targets: Targets
}

// Every number of weeks the person can pick, fastest first. Slower than 2 years is left out
public func paceOptions(_ input: BodyInput) -> [PaceOption] {
    var found: [PaceOption] = []
    for pace in stride(from: input.goal == .gain ? 250 : 500, through: 100, by: -10) {
        var input = input
        input.pace = pace
        guard case .ok(let targets) = calculateTargets(input), let weeks = targets.weeksToGoal,
              found.last?.weeks != weeks, found.isEmpty || weeks <= 104 else { continue }
        found.append(PaceOption(pace: pace, weeks: weeks, targets: targets))
    }
    return found
}

// Weeks from the weight now, for targets that may have been made at another weight
public func weeksLeft(_ input: BodyInput, adjustment: Int = 0, fromKg: Double) -> Int? {
    var input = input
    input.buffer = nil
    guard case .ok(let t) = calculateTargets(input, adjustment: adjustment) else { return nil }
    return timeline(input, fromKg: fromKg, deficit: maintenance(input) - Double(t.calories))
}

// A tiny deficit gives a silly timeline, so show none under 100 a day
private func timeline(_ i: BodyInput, fromKg: Double, deficit: Double) -> Int? {
    let (left, daily): (Double, Double) = switch i.goal {
    case .lose: (fromKg - i.goalWeightKg, deficit)
    case .gain: (i.goalWeightKg - fromKg, -deficit)
    case .maintain: (0, 0)
    }
    return left > 0 && daily >= 100 ? Int((left * 7700 / (daily * 7)).rounded(.up)) : nil
}

private func resting(_ i: BodyInput) -> Double {
    10 * i.weightKg + 6.25 * i.heightCm - 5 * Double(i.age) + (i.sex == .male ? 5 : -161)
}

// Watches read high, so 80 in 100 counts, then 10 in 100 more for digesting food.
// It stays between the lowest and highest activity level, so a typing mistake can not give a wild number
private func maintenance(_ i: BodyInput) -> Double {
    let rest = resting(i)
    guard let watch = i.watchCalories, watch > 0 else { return rest * i.activity.factor }
    return min(max((rest + 0.8 * watch) * 1.1, 1.2 * rest), 1.725 * rest)
}

// The gates that need no weight or height, so the form can stop before asking for them.
// Pass a nil age only when it has not been asked yet
public func earlyGate(flags: Set<HealthFlag>, age: Int?) -> TargetResult? {
    if flags.contains(.eatingDisorderHistory) { return .noNumbers }
    if let age, age < 18 { return .blocked(.under18) }
    if !flags.isDisjoint(with: [.pregnant, .breastfeeding]) { return .blocked(.pregnantOrBreastfeeding) }
    return nil
}

// Order matters. See section 3 of the spec
private func gate(_ i: BodyInput) -> TargetResult? {
    if let early = earlyGate(flags: i.flags, age: i.age) { return early }
    if i.goal == .lose, min(bmi(i.weightKg, i.heightCm), bmi(i.goalWeightKg, i.heightCm)) < 18.5 {
        return .blocked(.bmiTooLowForLoss)
    }
    if !i.flags.contains(.clinicianOk), let flag = HealthFlag.clinical.first(where: i.flags.contains) {
        return .needsClinician(flag)
    }
    return nil
}

private func targets(_ i: BodyInput, _ adjustment: Int) -> Targets {
    let bmr = resting(i)
    let tdee = maintenance(i)
    let floor = calorieFloor(i.sex)

    var raw = tdee
    var floorApplied = false
    switch i.goal {
    case .lose:
        raw = tdee - min(500, 0.25 * tdee, Double(max(0, i.pace ?? .max)))
        if raw < floor {
            raw = min(floor, tdee)
            floorApplied = true
        }
    case .maintain: break
    case .gain: raw = tdee + min(250, Double(max(0, i.pace ?? .max)))
    }

    if adjustment != 0 {
        raw += Double(adjustment)
        // A cut never goes under the floor or takes more than a quarter of what the body uses
        let lowest = max(min(floor, tdee), 0.75 * tdee)
        if adjustment < 0, raw < lowest { raw = min(lowest, raw - Double(adjustment)) }
    }

    // The timeline leaves the buffer out, since that food is still eaten
    let planned = Double(roundHalfUp(raw / 10) * 10)
    if i.goal == .lose, let buffer = i.buffer { raw = max(raw - Double(min(max(0, buffer), 150)), min(floor, tdee)) }
    let calories = roundHalfUp(raw / 10) * 10
    let protein = roundHalfUp(i.goalWeightKg * (i.liftDays >= 2 ? 1.8 : 1.4))
    let fat = roundHalfUp(i.goalWeightKg * 0.7)
    let carbs = max(0, roundHalfUp(Double(calories - 4 * protein - 9 * fat) / 4))
    let fiber = max(25, roundHalfUp(Double(calories * 14) / 1000))

    // Without a chosen pace a gain shows no timeline
    let weeks = i.goal == .gain && i.pace == nil ? nil : timeline(i, fromKg: i.weightKg, deficit: tdee - planned)
    return Targets(bmr: roundHalfUp(bmr), tdee: roundHalfUp(tdee), calories: calories,
                   proteinG: protein, fatG: fat, carbsG: carbs, fiberG: fiber,
                   weeksToGoal: weeks, floorApplied: floorApplied)
}

private func bmi(_ kg: Double, _ cm: Double) -> Double { kg / ((cm / 100) * (cm / 100)) }
private func roundHalfUp(_ x: Double) -> Int { Int((x + 0.5).rounded(.down)) }
