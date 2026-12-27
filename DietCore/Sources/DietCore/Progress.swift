// Weight trend and gentle suggestions. See section 9 of the spec

public struct WeighIn: Equatable, Sendable {
    // Any day count that goes up by one each day
    public let day: Int
    public let kg: Double

    public init(day: Int, kg: Double) {
        self.day = day
        self.kg = kg
    }
}

// The mean of the 7 days that end on this day. Nil when there are too few weigh ins to trust it
public func weekAverage(_ all: [WeighIn], on day: Int, atLeast count: Int = 1) -> Double? {
    let week = all.filter { (day - 6...day).contains($0.day) }
    guard !week.isEmpty, week.count >= count else { return nil }
    return week.reduce(0) { $0 + $1.kg } / Double(week.count)
}

public enum Suggestion: Equatable, Sendable {
    case goalReached
    // Losing over 1 kg a week for 2 weeks
    case eatMore(calories: Int)
    // 5 kg away from the weight the targets were made for
    case newTargets
    // No change for 3 weeks. Nil when there is no safe room to cut
    case plateau(cut: Int?)
    // Eat at maintenance for a week after a long time of dieting
    case dietBreak(weeks: Int)
}

public struct ProgressInput: Sendable {
    public var weighIns: [WeighIn]
    public var today: Int
    // The body and weight the targets were made for
    public var body: BodyInput
    public var adjustment: Int
    // Suggestions only look at days after the last change, so each change gets time to work
    public var lastChange: Int
    public var dietStart: Int?

    public init(weighIns: [WeighIn], today: Int, body: BodyInput, adjustment: Int = 0, lastChange: Int, dietStart: Int?) {
        self.weighIns = weighIns
        self.today = today
        self.body = body
        self.adjustment = adjustment
        self.lastChange = lastChange
        self.dietStart = dietStart
    }
}

// One at a time, most important first
public func suggestion(_ p: ProgressInput) -> Suggestion? {
    // Three weigh ins a week is the least that gives a steady average
    func average(_ daysAgo: Int) -> Double? { weekAverage(p.weighIns, on: p.today - daysAgo, atLeast: 3) }
    guard case .ok = calculateTargets(p.body, adjustment: p.adjustment), let now = average(0) else { return nil }
    let sinceChange = p.today - p.lastChange
    let goal = p.body.goal

    if goal == .lose && now <= p.body.goalWeightKg || goal == .gain && now >= p.body.goalWeightKg { return .goalReached }
    if sinceChange >= 14, let one = average(7), let two = average(14), one - now > 1, two - one > 1 {
        return .eatMore(calories: 150)
    }
    if goal != .maintain, abs(p.body.weightKg - now) >= 5 { return .newTargets }
    guard goal == .lose else { return nil }
    // Every average in the 3 weeks has to stay within 300 g
    if sinceChange >= 21 {
        let averages = [0, 7, 14, 21].compactMap(average)
        if averages.count == 4, averages.max()! - averages.min()! < 0.3 { return .plateau(cut: safeCut(p)) }
    }
    if let start = p.dietStart, p.today - start >= 56 { return .dietBreak(weeks: (p.today - start) / 7) }
    return nil
}

private func safeCut(_ p: ProgressInput) -> Int? {
    guard case .ok(let now) = calculateTargets(p.body, adjustment: p.adjustment),
          case .ok(let next) = calculateTargets(p.body, adjustment: p.adjustment - 100),
          now.calories - next.calories >= 90 else { return nil }
    return 100
}
