import DietCore
import SwiftData
import SwiftUI

// Today, Plan, Grocery, Progress and Targets. Only opened when every safety gate has passed
struct MainTabs: View {
    let profile: Profile
    let request: PlanRequest
    let today: Int
    let onEdit: () -> Void

    private enum Tab { case today, plan, grocery, progress, targets }

    @Environment(\.modelContext) private var context
    @Query private var all: [PlanDay]
    @Query private var prices: [PriceOverride]
    @Query private var groceries: [GroceryItem]
    @State private var tab: Tab
    @State private var problem: PlanResult?
    @State private var failed = false
    @State private var asking = false

    init(profile: Profile, request: PlanRequest, today: Int, startOnTargets: Bool, onEdit: @escaping () -> Void) {
        self.profile = profile
        self.request = request
        self.today = today
        self.onEdit = onEdit
        _tab = State(initialValue: startOnTargets ? .targets : .today)
    }

    private var data: FoodData {
        FoodData.bundled.with(prices: Dictionary(
            prices.map { ($0.foodId, Price(packG: $0.packG, usd: $0.usd)) }, uniquingKeysWith: { a, _ in a }))
    }

    // A plan made for other answers is never shown
    private var week: Week? {
        guard let week = Week(all, today: today, data: data), week.saved[week.todayIndex].request == request else { return nil }
        return week
    }

    private struct PlanKey: Equatable {
        let request: PlanRequest
        let today: Int
    }

    var body: some View {
        TabView(selection: $tab) {
            screen {
                if let week { TodayView(week: week, request: request, profile: profile, onAsk: askAssistant) } else { noPlan }
            }
            .tabItem { Label("Today", systemImage: "sun.max") }.tag(Tab.today)
            screen {
                if let week {
                    PlanView(week: week, request: request, onAsk: askAssistant) { Task { await makePlan(seed: .random(in: 1 ... .max)) } }
                } else { noPlan }
            }
            .tabItem { Label("Plan", systemImage: "calendar") }.tag(Tab.plan)
            screen {
                if let week {
                    GroceryView(week: week, request: request, prices: prices,
                                items: groceries.filter { $0.weekStart == week.saved[0].weekStart })
                } else { noPlan }
            }
            .tabItem { Label("Grocery", systemImage: "cart") }.tag(Tab.grocery)
            screen { TrendView(profile: profile, today: today) }
                .tabItem { Label("Progress", systemImage: "chart.xyaxis.line") }.tag(Tab.progress)
            NavigationStack {
                ResultScreen(profile: profile, weightKg: nil, result: .ok(request.targets), onEdit: onEdit)
            }
            .tabItem { Label("Targets", systemImage: "target") }.tag(Tab.targets)
        }
        .task(id: PlanKey(request: request, today: today)) {
            if week == nil { await makePlan(seed: UInt64(today)) }
        }
        .alert("Your plan could not be saved. Try again.", isPresented: $failed) {}
        .sheet(isPresented: $asking) {
            if let assistant = Assistant.current {
                AssistantView(assistant: assistant, profile: profile, request: request, week: week) { plan, request in
                    try Week.replace(all, with: plan, request: request, today: today, groceries: groceries, in: context)
                }
            }
        }
    }

    // Nil when there is no assistant to talk to, which hides the button
    private var askAssistant: (() -> Void)? {
        Assistant.current == nil ? nil : { asking = true }
    }

    private func screen<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        NavigationStack {
            content().modifier(ProfileToolbar(profile: profile, canReport: true, onEdit: onEdit))
        }
    }

    private func makePlan(seed: UInt64) async {
        let request = request, data = data
        let result = await Task.detached { data.planWeek(request, seed: seed) }.value
        // The answers may have changed while this ran
        guard !Task.isCancelled, request == self.request else { return }
        var plan: WeekPlan?
        if case .week(let found) = result { plan = found }
        problem = plan == nil ? result : nil
        do { try Week.replace(all, with: plan, request: request, today: today, groceries: groceries, in: context) } catch { failed = true }
    }

    @ViewBuilder private var noPlan: some View {
        Page {
            switch problem {
            case .tooFewRecipes(let slots, let choices):
                Title("Not enough recipes yet")
                Text("We could not fill \(slots.map { $0.title.lowercased() }.formatted(.list(type: .and))) with the foods and tools you picked.")
                    .fixedSize(horizontal: false, vertical: true)
                ChoiceList(choices: choices)
                Button("Edit answers", action: onEdit).buttonStyle(FilledButton())
            case .underFloor(let choices):
                Title("We could not find enough food")
                Text("Every week we tried had too little food in it, so we did not use it.")
                    .fixedSize(horizontal: false, vertical: true)
                ChoiceList(choices: choices)
                Button("Edit answers", action: onEdit).buttonStyle(FilledButton())
            default:
                if failed {
                    Title("Your plan is not saved")
                    Button("Try again") { Task { await makePlan(seed: UInt64(today)) } }.buttonStyle(FilledButton())
                } else {
                    ProgressView("Planning your week").frame(maxWidth: .infinity)
                }
            }
        }
    }
}

struct ChoiceList: View {
    let choices: [PlanChoice]

    var body: some View {
        Card {
            Text("What can help").font(.headline)
            ForEach(choices, id: \.self) { Text($0.text).fixedSize(horizontal: false, vertical: true) }
        }
    }
}

// MARK: Today

struct TodayView: View {
    let week: Week
    let request: PlanRequest
    let profile: Profile
    let onAsk: (() -> Void)?

    private var eaten: Macros {
        week.meals[week.todayIndex].filter(\.eaten).reduce(into: Macros()) { sum, item in
            let m = item.meal.macros
            sum.cal += m.cal
            sum.protein += m.protein
            sum.carbs += m.carbs
            sum.fiber += m.fiber
        }
    }

    var body: some View {
        Page {
            Title("Today")
            AskButton(onAsk: onAsk)
            VStack(alignment: .leading, spacing: 10) {
                Text("Left for today").font(.headline)
                left("Calories", request.targets.calories, eaten.cal, unit: "")
                left("Protein", request.targets.proteinG, eaten.protein, unit: " g")
                left("Carbs", request.targets.carbsG, eaten.carbs, unit: " g")
                left("Fiber", request.targets.fiberG, eaten.fiber, unit: " g")
            }
            .foregroundStyle(Color.onBrandSoft)
            .padding(20)
            .background(Color.brandSoft, in: .rect(cornerRadius: 16))
            ForEach(Slot.allCases, id: \.self) { slot in
                MealCard(week: week, ref: MealRef(day: week.todayIndex, slot: slot), request: request)
            }
            CheckList(title: "Daily checklist", items: Checks.daily, date: week.today)
            Note("Dizzy, always tired or worried about food? Tap Help to see when to stop and call a doctor.")
        }
    }

    // Stops at zero. Eating over is never shown as a problem
    private func left(_ name: String, _ target: Int, _ used: Double, unit: String) -> some View {
        HStack {
            Text(name)
            Spacer()
            Text("\(max(0, target - Int(used.rounded())).formatted())\(unit)").font(.title3.bold())
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("left-\(name.lowercased())")
    }
}

// MARK: Plan

struct PlanView: View {
    let week: Week
    let request: PlanRequest
    let onAsk: (() -> Void)?
    let onNewWeek: () -> Void
    @State private var asking = false

    var body: some View {
        let misses = request.misses(week.days)
        Page {
            Title("Your week")
            AskButton(onAsk: onAsk)
            if !misses.isEmpty {
                Card {
                    Text("Good to know").font(.headline)
                    ForEach(misses, id: \.self) { Text($0.text).fixedSize(horizontal: false, vertical: true) }
                }
                ChoiceList(choices: misses[0].choices)
            }
            ForEach(week.days.indices, id: \.self) { day in
                VStack(alignment: .leading, spacing: 8) {
                    Text(Day.name(week.saved[day].date, today: week.today)).font(.title3.bold())
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("day-\(day)")
                    Note(week.days[day].macros.line)
                    if let cooked = cooked(day) { Label(cooked, systemImage: "frying.pan").font(.subheadline) }
                }
                .padding(.top, 8)
                ForEach(Slot.allCases, id: \.self) { slot in
                    MealCard(week: week, ref: MealRef(day: day, slot: slot), request: request)
                }
            }
            Button("Make a new week") { asking = true }.buttonStyle(TonalButton())
        }
        .confirmationDialog("Make a new week from today?", isPresented: $asking, titleVisibility: .visible) {
            Button("Make a new week", action: onNewWeek)
        } message: {
            Text("Your swaps will be replaced. Meals you already ate stay.")
        }
    }

    // The main dishes cooked fresh that day
    private func cooked(_ day: Int) -> String? {
        let names = [Slot.lunch, .dinner].map { MealRef(day: day, slot: $0) }
            .filter { week.days[$0].recipe != nil && !week.days.isLeftover($0) }.map { week.days[$0].title }
        return names.isEmpty ? nil : "Cook day: \(names.formatted(.list(type: .and)))"
    }
}

// MARK: One meal

struct MealCard: View {
    let week: Week
    let ref: MealRef
    let request: PlanRequest

    @Environment(\.modelContext) private var context
    @State private var swapping = false
    @State private var failed = false

    var body: some View {
        let meal = week.days[ref]
        let eaten = week.isEaten(ref)
        let id = "\(ref.day)-\(ref.slot.rawValue)"
        Card {
            HStack {
                Text(ref.slot.title).font(.subheadline.weight(.medium)).foregroundStyle(Color.inkSoft)
                Spacer()
                if week.days.isLeftover(ref) {
                    Label("Leftovers", systemImage: "takeoutbag.and.cup.and.straw").font(.subheadline)
                        .foregroundStyle(Color.inkSoft)
                }
            }
            NavigationLink { MealDetail(week: week, ref: ref) } label: {
                HStack {
                    Text(meal.title).font(.headline).multilineTextAlignment(.leading)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right").accessibilityHidden(true)
                }
                .foregroundStyle(Color.ink)
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("open-\(id)")
            if !meal.sideText.isEmpty { Note(meal.sideText) }
            Text(meal.macros.line).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("macros-\(id)")
            if ref.day == week.todayIndex {
                ChoiceRow(title: "Eaten", selected: eaten, multiple: true) {
                    do { try week.setEaten(!eaten, ref, in: context) } catch { failed = true }
                }
                .accessibilityIdentifier("eaten-\(id)")
            }
            if !week.locked.contains(ref) {
                Button("Swap") { swapping = true }.buttonStyle(TonalButton())
                    .accessibilityLabel("Swap \(ref.slot.title.lowercased())")
                    .accessibilityIdentifier("swap-\(id)")
            }
        }
        .sheet(isPresented: $swapping) { SwapSheet(week: week, ref: ref, request: request) }
        .alert("That could not be saved. Try again.", isPresented: $failed) {}
    }
}

private struct SwapSheet: View {
    let week: Week
    let ref: MealRef
    let request: PlanRequest

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var options: [SwapOption]?
    @State private var failed = false

    var body: some View {
        NavigationStack {
            Page {
                Title("Swap \(week.days[ref].title)")
                Note("Now: \(week.days[ref].macros.line)")
                if let others = options?.first?.changed.filter({ $0 != ref }), !others.isEmpty {
                    Text("This dish is cooked once for more than one meal. Swapping it also changes \(week.names(others)).")
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let options, options.isEmpty {
                    Text("Nothing else is close enough in calories and protein and fits your cooking time.")
                        .fixedSize(horizontal: false, vertical: true)
                }
                ForEach(options ?? []) { option in
                    Button {
                        do {
                            try week.apply(option, in: context)
                            dismiss()
                        } catch { failed = true }
                    } label: {
                        Card {
                            Text(option.meal.title).font(.headline)
                            if !option.meal.sideText.isEmpty { Note(option.meal.sideText) }
                            Text(option.macros.line).font(.subheadline)
                        }
                        .multilineTextAlignment(.leading)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("option")
                }
            }
            .navigationTitle("Swap")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Cancel") { dismiss() } }
        }
        .onAppear {
            options = week.data.swaps(for: ref, in: week.days, request: request, locked: week.locked)
        }
        .alert("That could not be saved. Try again.", isPresented: $failed) {}
    }
}
