import Charts
import DietCore
import SwiftData
import SwiftUI

// Weight and waist in the units picked on the form
struct Units {
    let pounds: Bool
    let inches: Bool

    static var current: Units {
        Units(pounds: UserDefaults.standard.object(forKey: "usesPounds") as? Bool ?? isUS,
              inches: UserDefaults.standard.object(forKey: "usesFeet") as? Bool ?? isUS)
    }

    // Used until the person picks units
    static var isUS: Bool { Locale.current.measurementSystem == .us }

    var weightUnit: String { pounds ? "lb" : "kg" }
    var waistUnit: String { inches ? "inches" : "cm" }
    func weight(_ kg: Double) -> Double { pounds ? DietCore.pounds(fromKg: kg) : kg }
    func waist(_ cm: Double) -> Double { inches ? cm / 2.54 : cm }
    func weightText(_ kg: Double) -> String { "\(one(weight(kg))) \(weightUnit)" }
    func waistText(_ cm: Double) -> String { "\(one(waist(cm))) \(waistUnit)" }
    private func one(_ x: Double) -> String { x.formatted(.number.precision(.fractionLength(1))) }
}

struct TrendView: View {
    let profile: Profile
    let today: Int

    @Environment(\.modelContext) private var context
    @Query(sort: \WeightEntry.date, order: .reverse) private var weights: [WeightEntry]
    @Query(sort: \WaistEntry.date, order: .reverse) private var waists: [WaistEntry]
    @State private var logging: LogSheet.Kind?
    @State private var failed = false

    @AppStorage("usesPounds") private var pounds = Units.isUS
    @AppStorage("usesFeet") private var inches = Units.isUS
    private var units: Units { Units(pounds: pounds, inches: inches) }

    var body: some View {
        Page {
            Title("Your progress")
            if let suggestion = profile.suggestion(weights: weights, today: today), let average = averageKg(weights) {
                SuggestionCard(suggestion: suggestion) {
                    save { profile.apply(suggestion, averageKg: average, today: today) }
                } onLater: {
                    save { profile.hideSuggestionsUntil = Day.adding(7, to: today) }
                }
            }
            if profile.isOnBreak(today), let end = profile.breakUntil {
                Card {
                    Text("Your week off from dieting").font(.headline)
                    Text("Your usual targets come back on \(Day.date(end).formatted(date: .abbreviated, time: .omitted)).")
                }
            }
            weightCard
            waistCard
            CheckList(title: "This week", items: Checks.weekly(profile), date: Day.monday(of: today))
            PhotosCard()
        }
        .sheet(item: $logging) { LogSheet(kind: $0, units: units, profile: profile, weights: weights, waists: waists) }
        .alert("That could not be saved. Try again.", isPresented: $failed) {}
    }

    private var weightCard: some View {
        Card {
            Text("Weight").font(.headline).accessibilityAddTraits(.isHeader)
            if let average = averageKg(weights) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(units.weightText(average)).font(.largeTitle.bold())
                    Note("7 day average")
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("average")
            }
            if Set(weights.map { Day.key($0.date) }).count > 1 {
                WeightChart(weights: weights, goalKg: profile.goal == .maintain ? nil : profile.goalKg, units: units)
            } else {
                Text("Log your weight on a few mornings to see a trend.").fixedSize(horizontal: false, vertical: true)
            }
            Button("Log weight") { logging = .weight }.buttonStyle(FilledButton())
            NavigationLink("All weights") {
                HistoryList(title: "All weights", rows: weights.map { entry in
                    HistoryList.Row(id: entry.persistentModelID, date: entry.date, text: units.weightText(entry.kg)) {
                        context.delete(entry)
                    }
                }, keepLast: true)
            }
            .buttonStyle(TonalButton())
            Note("Salt, carbs and creatine move water weight, so single days jump around. Only the average counts.")
        }
    }

    private var waistCard: some View {
        Card {
            Text("Waist").font(.headline).accessibilityAddTraits(.isHeader)
            if let latest = waists.first {
                Text(units.waistText(latest.cm)).font(.title2.bold())
                if let before = waists.dropFirst().first {
                    Note("Before: \(units.waistText(before.cm)) on \(before.date.formatted(date: .abbreviated, time: .omitted))")
                }
            }
            Note("Measure every 2 to 4 weeks, at the same spot.")
            Button("Log waist") { logging = .waist }.buttonStyle(TonalButton())
            if !waists.isEmpty {
                NavigationLink("All waist entries") {
                    HistoryList(title: "All waist entries", rows: waists.map { entry in
                        HistoryList.Row(id: entry.persistentModelID, date: entry.date, text: units.waistText(entry.cm)) {
                            context.delete(entry)
                        }
                    }, keepLast: false)
                }
                .frame(minHeight: 44)
                .foregroundStyle(Color.brand)
            }
        }
    }

    private func save(_ edit: () -> Void) {
        edit()
        do { try context.save() } catch {
            context.rollback()
            failed = true
        }
    }
}

// MARK: Suggestion

private struct SuggestionCard: View {
    let suggestion: Suggestion
    let onYes: () -> Void
    let onLater: () -> Void

    private var words: (title: String, text: String, yes: String?) {
        switch suggestion {
        case .goalReached:
            ("You reached your goal", "You can now eat to stay at this weight.", "Stay at this weight")
        case .eatMore(let calories):
            ("You are losing weight fast", "It has been over 1 kg (2.2 lb) a week for 2 weeks. A bit more food keeps your energy and muscle. "
                + "If you feel unwell, talk to your doctor.", "Add \(calories) calories a day")
        case .newTargets:
            ("Your weight has changed a lot", "Your targets were made for a different weight. New ones will fit you better.",
             "Update my targets")
        case .plateau(let cut):
            ("Your average has been steady for 3 weeks", "First check your oil, nuts and portions, since they are easy to miss. "
                + (cut == nil ? "Your calories are already as low as they should go, so add 1 cardio day instead."
                   : "If those are right, take off a little or add 1 cardio day."),
             cut.map { "Take off \($0) calories a day" })
        case .dietBreak(let weeks):
            ("You have been dieting for \(weeks) weeks", "A week of eating to stay the same can help you rest. "
                + "Your usual targets come back after 7 days.", "Start a week off")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(words.title).font(.headline)
            Text(words.text)
            if let yes = words.yes { Button(yes, action: onYes).buttonStyle(FilledButton()) }
            if words.yes != nil { Note("This makes new targets and a new week from today.") }
            Button("Not now", action: onLater).foregroundStyle(Color.onBrandSoft).font(.headline)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(Color.onBrandSoft)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.brandSoft, in: .rect(cornerRadius: 16))
    }
}

// MARK: Chart

private struct WeightChart: View {
    let weights: [WeightEntry]
    let goalKg: Double?
    let units: Units
    @State private var picked: Date?

    private struct Point: Identifiable {
        let id: Int
        let date: Date
        let value: Double
        let average: Double
    }

    // The last 90 days that have a weigh in
    private var points: [Point] {
        let all = weights.map(\.weighIn)
        guard let last = all.map(\.day).max() else { return [] }
        return weights.filter { last - $0.weighIn.day <= 90 }.sorted { $0.date < $1.date }.map {
            let day = $0.weighIn.day
            return Point(id: day, date: Day.date(Day.key($0.date)), value: units.weight($0.kg),
                         average: units.weight(weekAverage(all, on: day) ?? $0.kg))
        }
    }

    var body: some View {
        let points = points
        let goal = goalKg.map(units.weight)
        let shown = picked.flatMap { date in
            points.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }
        }
        let values = points.map(\.value) + [goal].compactMap { $0 }
        VStack(alignment: .leading, spacing: 8) {
            Note(shown.map { "\($0.date.formatted(.dateTime.day().month())): \(number($0.value)), average \(number($0.average))" }
                 ?? "Dots are single days. The line is the 7 day average.")
            Chart {
                ForEach(points) { point in
                    PointMark(x: .value("Day", point.date), y: .value("Weight", point.value))
                        .symbolSize(24).foregroundStyle(Color.line.opacity(0.6))
                }
                ForEach(points) { point in
                    LineMark(x: .value("Day", point.date), y: .value("7 day average", point.average))
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        .foregroundStyle(Color.brand)
                }
                if let goal {
                    RuleMark(y: .value("Goal", goal))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [5, 4])).foregroundStyle(Color.inkSoft)
                        .annotation(position: .top, alignment: .leading) {
                            Text("Goal \(number(goal))").font(.caption).foregroundStyle(Color.inkSoft)
                        }
                }
                if let shown {
                    RuleMark(x: .value("Day", shown.date)).lineStyle(StrokeStyle(lineWidth: 1)).foregroundStyle(Color.line)
                    PointMark(x: .value("Day", shown.date), y: .value("7 day average", shown.average))
                        .symbolSize(70).foregroundStyle(Color.brand)
                }
            }
            .chartYScale(domain: ((values.min() ?? 0) - 1)...((values.max() ?? 1) + 1))
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) {
                    AxisValueLabel(format: .dateTime.day().month(.abbreviated)).foregroundStyle(Color.inkSoft)
                }
            }
            .chartYAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) {
                    AxisGridLine().foregroundStyle(Color.line.opacity(0.25))
                    AxisValueLabel().foregroundStyle(Color.inkSoft)
                }
            }
            .chartXSelection(value: $picked)
            .frame(height: 220)
            .accessibilityIdentifier("weight-chart")
        }
    }

    private func number(_ x: Double) -> String {
        "\(x.formatted(.number.precision(.fractionLength(1)))) \(units.weightUnit)"
    }
}

// MARK: Lists and logging

private struct HistoryList: View {
    struct Row: Identifiable {
        let id: PersistentIdentifier
        let date: Date
        let text: String
        let delete: () -> Void
    }

    let title: String
    let rows: [Row]
    // Targets need at least one weight
    let keepLast: Bool

    @Environment(\.modelContext) private var context
    @State private var deleting: Row?
    @State private var failed = false

    var body: some View {
        Page {
            Title(title)
            ForEach(rows) { row in
                Card {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(row.text).font(.headline)
                            Note(row.date.formatted(date: .abbreviated, time: .omitted))
                        }
                        .accessibilityElement(children: .combine)
                        Spacer()
                        if !keepLast || rows.count > 1 {
                            Button { deleting = row } label: {
                                Image(systemName: "trash").foregroundStyle(Color.brand).frame(width: 44, height: 44)
                            }
                            .accessibilityLabel("Delete \(row.text)")
                        }
                    }
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Delete this entry?", isPresented: Binding { deleting != nil } set: { if !$0 { deleting = nil } },
                            titleVisibility: .visible, presenting: deleting) { row in
            Button("Delete \(row.text)", role: .destructive) {
                row.delete()
                do { try context.save() } catch {
                    context.rollback()
                    failed = true
                }
            }
        }
        .alert("That could not be saved. Try again.", isPresented: $failed) {}
    }
}

struct LogSheet: View {
    enum Kind: String, Identifiable {
        case weight, waist
        var id: String { rawValue }
    }

    let kind: Kind
    let units: Units
    let profile: Profile
    let weights: [WeightEntry]
    let waists: [WaistEntry]

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var date = Day.date(Day.today)
    @State private var problem: String?
    @State private var checking: Double?

    var body: some View {
        NavigationStack {
            Page {
                Title(kind == .weight ? "Log your weight" : "Log your waist")
                Card {
                    Field(label: kind == .weight ? "Weight" : "Waist",
                          unit: kind == .weight ? units.weightUnit : units.waistUnit, text: $text)
                    DatePicker("Day", selection: $date, in: ...Day.date(Day.today), displayedComponents: .date)
                    if kind == .weight { Note("Mornings before breakfast work best.") }
                }
                if let problem { Text(problem).foregroundStyle(Color.problem) }
                Button("Save", action: check).buttonStyle(FilledButton())
            }
            .navigationTitle("Log")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Cancel") { dismiss() } }
        }
        .confirmationDialog("This is far from your average. Is it right?",
                            isPresented: Binding { checking != nil } set: { if !$0 { checking = nil } },
                            titleVisibility: .visible, presenting: checking) { value in
            Button("Yes, save \(units.weightText(value))") { save(value) }
        }
    }

    private func check() {
        let typed = try? Double(text, format: .number)
        switch kind {
        case .weight:
            guard let kilos = typed.map({ units.pounds ? kg(fromPounds: $0) : $0 }), FormLimits.weightKg.contains(kilos)
            else { problem = "Check your weight."; return }
            // A typing mistake here could change what the app says is safe
            if let average = averageKg(weights), abs(kilos - average) > 0.07 * average { checking = kilos } else { save(kilos) }
        case .waist:
            guard let size = typed.map({ units.inches ? cm(feet: 0, inches: $0) : $0 }), FormLimits.waistCm.contains(size)
            else { problem = "Check your waist."; return }
            save(size)
        }
    }

    // One entry a day. A second one replaces the first
    private func save(_ value: Double) {
        let day = Day.key(date)
        switch kind {
        case .weight:
            // Lock the weight behind the targets before new weights arrive
            if profile.targetKg == nil { profile.targetKg = weights.first?.kg }
            if let same = weights.first(where: { Day.key($0.date) == day }) { same.kg = value } else {
                context.insert(WeightEntry(date: date, kg: value))
            }
        case .waist:
            if let same = waists.first(where: { Day.key($0.date) == day }) { same.cm = value } else {
                context.insert(WaistEntry(date: date, cm: value))
            }
        }
        do {
            try context.save()
            dismiss()
        } catch {
            context.rollback()
            problem = "That could not be saved. Try again."
        }
    }
}
