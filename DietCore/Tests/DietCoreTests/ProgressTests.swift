import Testing
@testable import DietCore

private func body(kg: Double = 84, goalKg: Double = 70, goal: Goal = .lose, sex: Sex = .male,
                  activity: Activity = .light) -> BodyInput {
    BodyInput(sex: sex, age: 28, heightCm: 172, weightKg: kg, goalWeightKg: goalKg, goal: goal,
              activity: activity, liftDays: 3)
}

// One weigh in a day for 60 days, ending on day 100
private func days(_ kg: (Int) -> Double) -> [WeighIn] { (41...100).map { WeighIn(day: $0, kg: kg(100 - $0)) } }

private func ask(_ weighIns: [WeighIn], _ b: BodyInput = body(), adjustment: Int = 0, lastChange: Int = 0,
                 dietStart: Int? = nil) -> Suggestion? {
    suggestion(ProgressInput(weighIns: weighIns, today: 100, body: b, adjustment: adjustment,
                             lastChange: lastChange, dietStart: dietStart))
}

@Test func averageSmoothsSingleDays() {
    let list = [WeighIn(day: 1, kg: 80), WeighIn(day: 7, kg: 82), WeighIn(day: 8, kg: 90)]
    #expect(weekAverage(list, on: 7) == 81)
    #expect(weekAverage(list, on: 8) == 86)
    #expect(weekAverage(list, on: 20) == nil)
    #expect(weekAverage(list, on: 7, atLeast: 3) == nil)
}

@Test func suggestionsFollowThePattern() {
    // Losing 1.4 kg a week, then a normal 0.5 kg a week
    #expect(ask(days { 82 + 0.2 * Double($0) }) == .eatMore(calories: 150))
    #expect(ask(days { 82 + 0.07 * Double($0) }) == nil)
    // Flat, with daily ups and downs
    #expect(ask(days { 83 + ($0 % 2 == 0 ? 0.4 : -0.4) }) == .plateau(cut: 100))
    #expect(ask(days { _ in 78.9 }) == .newTargets)
    #expect(ask(days { _ in 69.9 }) == .goalReached)
    #expect(ask(days { 82 + 0.07 * Double($0) }, dietStart: 40) == .dietBreak(weeks: 8))
    #expect(ask(days { 82 + 0.07 * Double($0) }, dietStart: 50) == nil)
    // Staying the same is what maintain is for
    #expect(ask(days { _ in 84 }, body(goalKg: 84, goal: .maintain)) == nil)
}

@Test func suggestionsWaitAfterAChangeAndNeedData() {
    #expect(ask(days { 82 + 0.2 * Double($0) }, lastChange: 90) == nil)
    #expect(ask(days { _ in 83 }, lastChange: 80) == nil)
    #expect(ask([WeighIn(day: 79, kg: 83), WeighIn(day: 100, kg: 83)]) == nil)
    // Nobody behind a gate gets a suggestion
    var gated = body()
    gated.flags = [.eatingDisorderHistory]
    #expect(ask(days { _ in 83 }, gated) == nil)
}

@Test func adjustmentsNeverBreakTheFloor() {
    for sex in Sex.allCases {
        for activity in Activity.allCases {
            for kg in stride(from: 58.0, through: 130, by: 6) {
                let b = body(kg: kg, goalKg: 57, sex: sex, activity: activity)
                guard case .ok(let base) = calculateTargets(b) else { continue }
                var last = base.calories
                for cut in stride(from: 0, through: -600, by: -100) {
                    guard case .ok(let t) = calculateTargets(b, adjustment: cut) else { continue }
                    #expect(Double(t.calories) >= min(calorieFloor(sex), Double(t.tdee)) - 5)
                    #expect(Double(t.calories) >= 0.75 * Double(t.tdee) - 6)
                    #expect(t.calories <= last)
                    last = t.calories
                }
                guard case .ok(let more) = calculateTargets(b, adjustment: 150) else { continue }
                #expect(more.calories - base.calories == 150)
            }
        }
    }
}
