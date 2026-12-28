import DietCore
import SwiftData
import SwiftUI

struct AskButton: View {
    let onAsk: (() -> Void)?

    var body: some View {
        if let onAsk {
            Button(action: onAsk) { Label("Ask the assistant", systemImage: "sparkles") }.buttonStyle(TonalButton())
        }
    }
}

struct AssistantView: View {
    let assistant: Assistant
    let profile: Profile
    let request: PlanRequest
    let week: Week?
    let onNewWeek: (WeekPlan, PlanRequest) throws -> Void

    private struct Line: Identifiable {
        let id = UUID()
        let fromUser: Bool
        let text: String
    }
    // A change that waits for a yes, and the plan it was made for
    private struct Offer {
        let proposal: Proposal
        let days: [PlannedDay]
        let locked: Set<MealRef>
        let request: PlanRequest
    }

    // The chat is never saved. It is gone when this screen closes
    @State private var lines: [Line] = []
    @State private var offer: Offer?
    @State private var text = ""
    @State private var work: Task<Void, Never>?
    @State private var showCare = false
    @State private var saveFailed = false
    @FocusState private var typing: Bool
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    private let ideas = ["Swap today's dinner", "Make a cheaper week", "A week with more protein", "A week with less cooking"]

    // Kinds of food that are part of the diet type now
    private var dinners: [(String, DietType)] {
        let all: [(String, DietType)] = [("meat or fish", .nonVegetarian), ("egg", .eggetarian),
                                         ("vegetarian", .vegetarian), ("vegan", .vegan)]
        switch request.diet {
        case .nonVegetarian: return all
        case .eggetarian: return Array(all.dropFirst())
        case .vegetarian: return Array(all.suffix(1))
        case .vegan, .jain: return []
        }
    }

    var body: some View {
        NavigationStack {
            Group { if profile.assistantAllowed { chat } else { consent } }
                .navigationTitle("Assistant")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("Done") { dismiss() } }
        }
        .onDisappear { work?.cancel() }
        .alert("That could not be saved. Try again.", isPresented: $saveFailed) {}
    }

    // MARK: Before the first use

    private var consent: some View {
        Page {
            Title("Meet the assistant")
            Text("Ask for changes in your own words. You see each change first, and nothing happens until you tap Apply.")
                .fixedSize(horizontal: false, vertical: true)
            Card {
                Text("What is sent").font(.headline)
                Text("What you type, your planned meals, and the names of recipes that fit your diet. "
                    + "They go over the internet to our server and to Claude, an AI made by Anthropic.")
                Text("What stays on your phone").font(.headline)
                Text("Your name, age, weight, health answers, allergies and photos. Please do not type them in the chat.")
            }
            .fixedSize(horizontal: false, vertical: true)
            if assistant.isPractice { Note("This is a practice version. It only knows a few words, and nothing is sent yet.") }
            Note("AI can be wrong. It is not a doctor, and it can not change your calorie target or allergies.")
            Button("Agree and start") {
                profile.assistantAllowed = true
                do { try context.save() } catch {
                    context.rollback()
                    saveFailed = true
                }
            }.buttonStyle(FilledButton())
            Button("Not now") { dismiss() }.buttonStyle(TonalButton())
        }
    }

    // MARK: Chat

    private var chat: some View {
        ScrollViewReader { reader in
            Page {
                if assistant.isPractice { Note("Practice version. It only knows a few words, and nothing is sent.") }
                if lines.isEmpty { Title("What would you like to change?") }
                ForEach(lines) { bubble($0).id($0.id) }
                if showCare { care }
                if let offer { offerView(offer) }
                // Always there when nothing is waiting for an answer
                if offer == nil, work == nil, !showCare { prompts }
                if work != nil { ProgressView("Thinking").frame(maxWidth: .infinity) }
            }
            // Keep the last question at the top, so a long answer is read from its start
            .onChange(of: lines.count) {
                if let last = lines.last(where: \.fromUser) { withAnimation { reader.scrollTo(last.id, anchor: .top) } }
            }
        }
        .safeAreaInset(edge: .bottom) { inputBar }
    }

    @ViewBuilder private var prompts: some View {
        ForEach(ideas, id: \.self) { idea in Button(idea) { send(idea) }.buttonStyle(TonalButton()) }
        ForEach(dinners, id: \.0) { name, _ in
            let idea = "Make today's dinner \(name)"
            Button(idea) { send(idea) }.buttonStyle(TonalButton())
        }
        Text("Switch the whole week").font(.headline).accessibilityAddTraits(.isHeader)
        ForEach(DietType.allCases.filter { $0 != request.diet }, id: \.self) { diet in
            let idea = "Switch my week to \(diet.title.lowercased())"
            Button(idea) { send(idea) }.buttonStyle(TonalButton())
        }
    }

    private func bubble(_ line: Line) -> some View {
        Text(line.text).fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(line.fromUser ? Color.onBrandSoft : Color.ink)
            .padding(14)
            .background(line.fromUser ? Color.brandSoft : Color.card, in: .rect(cornerRadius: 16))
            .frame(maxWidth: .infinity, alignment: line.fromUser ? .trailing : .leading)
            .accessibilityLabel(line.fromUser ? "You: \(line.text)" : "Assistant: \(line.text)")
    }

    private var inputBar: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField("", text: $text, prompt: Text("Ask for a change").foregroundStyle(Color.inkSoft), axis: .vertical)
                .focused($typing)
                .lineLimit(1...4)
                .padding(12)
                .frame(minHeight: 48)
                .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(Color.line) }
                .accessibilityLabel("Ask for a change")
            Button { send(text) } label: {
                Image(systemName: "arrow.up").font(.headline).foregroundStyle(Color.onBrand)
                    .frame(width: 48, height: 48).background(Color.brand, in: .circle)
            }
            .disabled(work != nil || cleaned(text).isEmpty)
            .accessibilityLabel("Send")
        }
        .foregroundStyle(Color.ink)
        .padding(12)
        .background(Color.page)
    }

    private var care: some View {
        Card {
            Text("That sounds hard").font(.headline)
            Text("You deserve support with this. Please talk to a doctor, or someone you trust. "
                + "If you might hurt yourself, call your local emergency number now. In the US you can call or text 988.")
            Text("We can also hide all the numbers. Close this screen and tap Help.")
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: The change on offer

    @ViewBuilder private func offerView(_ offer: Offer) -> some View {
        switch offer.proposal {
        case .swap(let ref, let options, let exact):
            if !exact { Text("That does not fit your day. These do.").fixedSize(horizontal: false, vertical: true) }
            ForEach(options) { option in
                Card {
                    Text("Change \(week?.names(option.changed) ?? "")").font(.subheadline).foregroundStyle(Color.inkSoft)
                    before(offer.days[ref].title, [offer.days[ref].macros.line])
                    after(option.meal.title, [option.meal.sideText, option.macros.line].filter { !$0.isEmpty })
                    Button("Apply") { apply(offer) { try week?.apply(option, in: context) } }.buttonStyle(FilledButton())
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            cancel
        case .week(let plan, let next, let missing):
            Card {
                ForEach(changes(offer.request, next), id: \.self) { Text($0).font(.headline) }
                if next.diet != offer.request.diet { Note("This also changes your diet type in your answers. Allergies stay the same.") }
                before("average day", summary(offer.days))
                after("average day", summary(plan.days))
                if !missing.isEmpty {
                    Note("These did not fit: \(missing.compactMap { week?.data.recipe($0)?.name }.formatted(.list(type: .and))).")
                }
                ForEach(plan.misses, id: \.self) { Note($0.text) }
                Divider()
                ForEach(plan.days.indices, id: \.self) { day in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Day.name(Day.adding(day, to: week?.today ?? 0), today: week?.today ?? 0)).font(.subheadline.bold())
                        Note(plan.days[day].meals.map(\.title).joined(separator: ". "))
                    }
                    .accessibilityElement(children: .combine)
                }
                Note("Your swaps will be replaced. Meals you already ate stay.")
                Button("Apply") {
                    apply(offer) {
                        profile.dietType = next.diet
                        profile.dislikes = next.dislikes.sorted()
                        profile.cookMinutes = next.cookMinutes
                        profile.monthlyBudget = next.monthlyBudget
                        try onNewWeek(plan, next)
                    }
                }
                .buttonStyle(FilledButton())
            }
            .fixedSize(horizontal: false, vertical: true)
            cancel
        case .locked, .outsideDiet, .nothingFits, .notUnderstood: EmptyView()
        }
    }

    private var cancel: some View { Button("No thanks") { offer = nil }.buttonStyle(TonalButton()) }

    private func before(_ title: String, _ rows: [String]) -> some View { side("Now", title, rows) }
    private func after(_ title: String, _ rows: [String]) -> some View { side("New", title, rows) }
    private func side(_ label: String, _ title: String, _ rows: [String]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(label): \(title)").font(.headline)
            ForEach(rows, id: \.self) { Text($0).font(.subheadline) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("offer-\(label.lowercased())")
    }

    private func summary(_ days: [PlannedDay]) -> [String] {
        guard let data = week?.data, !days.isEmpty else { return [] }
        let count = Double(days.count)
        func mean(_ value: (PlannedDay) -> Double) -> Double { days.reduce(0) { $0 + value($1) } / count }
        let macros = Macros(cal: mean(\.macros.cal), protein: mean(\.macros.protein), carbs: mean(\.macros.carbs),
                            fiber: mean(\.macros.fiber), fat: mean(\.macros.fat))
        let minutes = days.indices.reduce(0) { $0 + data.cookMinutes($1, in: days) } / days.count
        let bill = data.groceryList(days, people: request.people, stock: [:]).reduce(0) { $0 + $1.costToBuy }
        return [macros.line, "Cooking \(minutes) minutes", "Groceries for the week \(dollars(bill))"]
    }

    private func changes(_ old: PlanRequest, _ new: PlanRequest) -> [String] {
        func list(_ ids: Set<String>) -> String { ids.map(foodName).sorted().formatted(.list(type: .and)) }
        var words: [String] = []
        if new.diet != old.diet { words.append("Change your diet from \(old.diet.title) to \(new.diet.title)") }
        let skipped = new.dislikes.subtracting(old.dislikes), allowed = old.dislikes.subtracting(new.dislikes)
        if !skipped.isEmpty { words.append("Skip \(list(skipped))") }
        if !allowed.isEmpty { words.append("Allow \(list(allowed))") }
        if new.cookMinutes != old.cookMinutes { words.append("Cook up to \(new.cookMinutes) minutes a day") }
        if let budget = new.monthlyBudget, budget != old.monthlyBudget { words.append("Food budget \(dollars(budget)) a month") }
        return words
    }

    // MARK: Actions

    private func cleaned(_ text: String) -> String {
        String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(500))
    }

    private func say(_ text: String) { lines.append(Line(fromUser: false, text: text)) }

    private func send(_ typed: String) {
        let typed = cleaned(typed)
        guard !typed.isEmpty, work == nil else { return }
        text = ""
        // The keyboard would cover the answer
        typing = false
        offer = nil
        showCare = false
        lines.append(Line(fromUser: true, text: typed))
        // Stays on the phone
        if needsCare(typed) {
            showCare = true
            return
        }
        guard let week else { return say("Your plan is not ready yet. Try again in a moment.") }
        // Words that needed care are never sent later either
        let turns = lines.filter { !needsCare($0.text) }.suffix(6).map { AssistantRequest.Turn(fromUser: $0.fromUser, text: String($0.text.prefix(1000))) }
        let question = AssistantRequest(turns: turns, week: week, request: request)
        work = Task {
            defer { work = nil }
            do {
                let reply = try await assistant.send(question)
                try Task.checkCancellation()
                await handle(reply, week: week)
            } catch {
                if !Task.isCancelled { say("The assistant could not answer. Check your internet and try again.") }
            }
        }
    }

    private func handle(_ reply: AssistantReply, week: Week) async {
        guard let action = reply.action else {
            return say(isSafeReply(reply.message) ? reply.message : "I can not help with numbers. Your Targets tab has yours.")
        }
        if action.type == .care {
            showCare = true
            return
        }
        let eaten = week.meals[week.todayIndex].filter(\.eaten).map(\.meal)
        let (data, days, locked, request) = (week.data, week.days, week.locked, request)
        let seed = UInt64.random(in: 1 ... .max)
        let proposal = await Task.detached {
            data.proposal(for: action, days: days, locked: locked, eatenToday: eaten, request: request, seed: seed)
        }.value
        guard !Task.isCancelled else { return }
        switch proposal {
        case .swap, .week:
            say(isSafeReply(reply.message) ? reply.message : "Here is what I found.")
            offer = Offer(proposal: proposal, days: days, locked: locked, request: request)
        case .locked: say("That meal is already eaten or in the past, so it can not change.")
        case .outsideDiet:
            say("Your diet type is \(request.diet.title), so one meal can not be that. You can switch the whole week instead.")
        case .nothingFits where action.type == .week:
            say("There are not enough recipes for that with your cooking time, tools and allergies.")
        case .nothingFits: say("Nothing fits your calories, protein, diet and cooking time for that. Try asking another way.")
        case .notUnderstood: say("I did not understand that. Try naming a meal, a food or a budget.")
        }
    }

    // The plan may have moved on since the offer was made, such as after midnight
    private func apply(_ offer: Offer, _ change: () throws -> Void) {
        self.offer = nil
        guard let week, week.days == offer.days, week.locked == offer.locked, request == offer.request else {
            return say("Your plan changed, so please ask again.")
        }
        do {
            try change()
            say("Done. Your plan and grocery list are updated.")
        } catch {
            context.rollback()
            say("That could not be saved. Try again.")
        }
    }
}
