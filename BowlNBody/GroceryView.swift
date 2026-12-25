import DietCore
import SwiftData
import SwiftUI

func dollars(_ value: Double) -> String { value.formatted(.currency(code: "USD")) }

struct GroceryView: View {
    let week: Week
    let request: PlanRequest
    let prices: [PriceOverride]
    let items: [GroceryItem]

    @Environment(\.modelContext) private var context
    @State private var editing: GroceryLine?
    @State private var failed = false

    private static let aisles = ["Produce", "Meat", "Dairy, eggs and tofu", "Bakery", "Frozen", "Pantry"]

    private var spices: [String] {
        Set(week.days.flatMap(\.meals).compactMap(\.recipe).flatMap(\.spices)).sorted()
    }

    var body: some View {
        let stock = Dictionary(items.map { ($0.foodId, $0.stock) }, uniquingKeysWith: { a, _ in a })
        let list = week.data.groceryList(week.days, people: request.people, stock: stock)
        // Food nobody has to buy goes last, so the list stays about shopping
        let atHome = list.filter { $0.isDone && $0.bought == 0 }
        let shopping = list.filter { !$0.isDone || $0.bought > 0 }
        Page {
            Title("Grocery list")
            Note(request.people == 1 ? "For your week, for 1 person."
                 : "For your week, for \(request.people) people who eat the same amounts.")
            totals(list)
            ForEach(Self.aisles, id: \.self) { aisle in
                section(aisle, shopping.filter { $0.food.aisle == aisle })
            }
            section("Already at home", atHome)
            if !spices.isEmpty {
                Card {
                    Text("Spices to check at home").font(.headline).accessibilityAddTraits(.isHeader)
                    Text(spices.formatted(.list(type: .and))).fixedSize(horizontal: false, vertical: true)
                    Note("Spices are not in the total.")
                }
            }
            Note("Prices are rough and change by store. Tap the pencil to enter yours.")
        }
        .sheet(item: $editing) { line in
            PriceSheet(line: line, original: FoodData.bundled.foods[line.id]?.price,
                       saved: prices.first { $0.foodId == line.id }, item: items.first { $0.foodId == line.id },
                       weekStart: week.saved[0].weekStart)
        }
        .alert("That could not be saved. Try again.", isPresented: $failed) {}
    }

    // MARK: Money

    @ViewBuilder private func totals(_ list: [GroceryLine]) -> some View {
        let people = Double(request.people)
        let used = week.days.reduce(0) { $0 + $1.cost } * people
        let store = list.reduce(0) { $0 + $1.costToBuy + $1.costBought }
        Card {
            row("At the store", store, id: "total-store")
            row("Still to buy", list.reduce(0) { $0 + $1.costToBuy }, id: "total-left")
            Divider()
            row("Food you use this week", used, id: "total-used")
            if let budget = request.weeklyBudget { row("Your budget for a week", budget * people, id: "total-budget") }
            Note("The store total is higher because you buy whole packs. Dry and frozen food that is left goes into your next list.")
        }
        if let budget = request.weeklyBudget, used > budget * people {
            let tips = week.data.savingTips(week.data.groceryNeeds(week.days, people: 1), request: request)
            Card {
                Text("This week is over your budget").font(.headline)
                if tips.isEmpty {
                    Text("Try a new week in the Plan tab, or change your budget.")
                } else {
                    Text("These swaps usually cost less:")
                    ForEach(tips, id: \.from) { tip in
                        Text("\(foodName(tip.from)) to \(foodName(tip.to))")
                    }
                    Note("Skip foods in Edit answers, or make a new week in the Plan tab.")
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func row(_ name: String, _ value: Double, id: String) -> some View {
        HStack {
            Text(name)
            Spacer()
            Text(dollars(value)).font(.headline)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
    }

    // MARK: Lines

    @ViewBuilder private func section(_ title: String, _ lines: [GroceryLine]) -> some View {
        if !lines.isEmpty {
            Card {
                Text(title).font(.headline).accessibilityAddTraits(.isHeader)
                ForEach(lines) { line in
                    HStack(alignment: .top, spacing: 8) {
                        if line.isDone && line.bought == 0 {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(line.food.name)
                                Note("You have enough. Needs \(grams(line.needed.rounded())).")
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        } else {
                            ChoiceRow(title: line.food.name, detail: detail(line), selected: line.isDone, multiple: true) {
                                toggle(line)
                            }
                            .accessibilityIdentifier("buy-\(line.id)")
                        }
                        Button { editing = line } label: {
                            Image(systemName: "pencil").foregroundStyle(Color.brand).frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("Edit \(line.food.name)")
                        .accessibilityIdentifier("edit-\(line.id)")
                    }
                }
            }
        }
    }

    private func detail(_ line: GroceryLine) -> String {
        if line.isDone { return "Bought. \(dollars(line.costBought))" }
        let more = line.bought > 0 ? " more" : ""
        let packs = line.packs == 1 ? "1\(more) pack of" : "\(line.packs)\(more) packs of"
        return "\(packs) \(line.price.packG.formatted()) g. \(dollars(line.costToBuy)). Needs \(grams(line.needed.rounded()))."
    }

    private func toggle(_ line: GroceryLine) {
        let item = items.first { $0.foodId == line.id }
            ?? GroceryItem(foodId: line.id, weekStart: week.saved[0].weekStart)
        if item.modelContext == nil { context.insert(item) }
        item.bought = line.isDone ? 0 : item.bought + Double(line.packs * line.price.packG)
        do { try context.save() } catch {
            context.rollback()
            failed = true
        }
    }
}

// Edit the price, the pack size and what is already at home
private struct PriceSheet: View {
    let line: GroceryLine
    let original: Price?
    let saved: PriceOverride?
    let item: GroceryItem?
    let weekStart: Int

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var usd: String
    @State private var pack: String
    @State private var atHome: String
    @State private var problem: String?

    init(line: GroceryLine, original: Price?, saved: PriceOverride?, item: GroceryItem?, weekStart: Int) {
        self.line = line
        self.original = original
        self.saved = saved
        self.item = item
        self.weekStart = weekStart
        _usd = State(initialValue: line.price.usd.formatted(.number.precision(.fractionLength(2)).grouping(.never)))
        _pack = State(initialValue: line.price.packG.formatted(.number.grouping(.never)))
        _atHome = State(initialValue: line.atHome > 0
                        ? line.atHome.formatted(.number.precision(.fractionLength(0)).grouping(.never)) : "")
    }

    private var source: String {
        switch line.price.source {
        case "yours": "This is your price."
        case "walmart_listing": "From a Walmart listing in late 2026."
        case "user_seen": "Seen in a store in late 2026."
        case "sale_price": "This was a sale price."
        default: "This price is a guess."
        }
    }

    var body: some View {
        NavigationStack {
            Page {
                Title(line.food.name)
                Note(source)
                Card {
                    Field(label: "Price for one pack", unit: "USD", text: $usd)
                    Field(label: "Pack size", unit: "grams", text: $pack, keyboard: .numberPad)
                    Note("The weight in grams is on the label.")
                }
                Card {
                    Field(label: "Already at home", unit: "grams", text: $atHome)
                    Note("This week needs \(grams(line.needed.rounded())).")
                }
                if let problem { Text(problem).foregroundStyle(Color.problem) }
                Button("Save", action: save).buttonStyle(FilledButton())
                if let saved {
                    Button("Use the original price") {
                        context.delete(saved)
                        finish()
                    }
                    .buttonStyle(TonalButton())
                }
            }
            .navigationTitle("Edit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Cancel") { dismiss() } }
        }
    }

    private func save() {
        guard let price = try? Double(usd, format: .number), (0.01...1000).contains(price) else {
            problem = "Check the price."
            return
        }
        guard let size = Int(pack), (1...50_000).contains(size) else {
            problem = "Check the pack size."
            return
        }
        let home = atHome.isEmpty ? 0 : try? Double(atHome, format: .number)
        guard let home, (0...100_000).contains(home) else {
            problem = "Check what you have at home."
            return
        }
        if price != line.price.usd || size != line.price.packG {
            if let saved {
                saved.usd = price
                saved.packG = size
            } else {
                context.insert(PriceOverride(foodId: line.id, packG: size, usd: price))
            }
        }
        // The field shows whole grams, so only a real change counts
        if abs(home - line.atHome) >= 1 {
            if let item { item.atHome = home } else {
                context.insert(GroceryItem(foodId: line.id, weekStart: weekStart, atHome: home))
            }
        }
        finish()
    }

    private func finish() {
        do {
            try context.save()
            dismiss()
        } catch {
            context.rollback()
            problem = "That could not be saved. Try again."
        }
    }
}
