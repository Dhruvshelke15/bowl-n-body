import Foundation

// Unit conversion and limits for the form. Everything is stored in metric

public func kg(fromPounds lb: Double) -> Double { lb * 0.45359237 }
public func pounds(fromKg kg: Double) -> Double { kg / 0.45359237 }
public func cm(feet: Double, inches: Double) -> Double { (feet * 12 + inches) * 2.54 }

public func feetAndInches(fromCm cm: Double) -> (feet: Int, inches: Double) {
    // Round first so 182.8 cm gives 6 ft 0 in and not 5 ft 12 in
    let inches = (cm / 2.54 * 10).rounded() / 10
    let feet = Int(inches / 12)
    return (feet, ((inches - Double(feet) * 12) * 10).rounded() / 10)
}

public enum FormLimits {
    public static let weightKg = 25.0...350.0
    public static let heightCm = 100.0...250.0
    public static let waistCm = 40.0...250.0
    public static let maxAge = 110
    public static let cookMinutes = 10...180
    public static let monthlyBudget = 1.0...100_000.0
}

public func goalWeightFits(_ goal: Goal, weightKg: Double, goalKg: Double) -> Bool {
    switch goal {
    case .lose: goalKg < weightKg
    case .maintain: true
    case .gain: goalKg > weightKg
    }
}

// Nil for dates that do not exist, such as February 30
public func birthDate(year: Int, month: Int, day: Int) -> Date? {
    let calendar = Calendar(identifier: .gregorian)
    let parts = DateComponents(calendar: calendar, year: year, month: month, day: day)
    return parts.isValidDate ? parts.date : nil
}

public func age(bornOn date: Date, now: Date = .now) -> Int {
    Calendar(identifier: .gregorian).dateComponents([.year], from: date, to: now).year ?? 0
}
