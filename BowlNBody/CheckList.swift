import DietCore
import SwiftData
import SwiftUI

struct CheckItem {
    let key: String
    let text: String
}

enum Checks {
    // Keys are saved, so they must not change
    static let daily = [
        CheckItem(key: "protein", text: "Hit your protein"),
        CheckItem(key: "fiber", text: "At least 25 g of fiber"),
        CheckItem(key: "calories", text: "Close to your calories"),
        CheckItem(key: "weighed", text: "Weighed dry carbs and raw meat, measured oil"),
        CheckItem(key: "water", text: "Drank enough water. More on hot or sweaty days"),
        CheckItem(key: "veg", text: "2 or more cups of vegetables"),
        CheckItem(key: "vitamin_c", text: "One food with vitamin C"),
        CheckItem(key: "sleep", text: "Slept 7 to 8 hours"),
    ]

    static func weekly(_ profile: Profile) -> [CheckItem] {
        let eatsFish = (profile.dietType == .nonVegetarian) && !profile.allergies.contains("fish")
        var items = [
            CheckItem(key: "week_weight", text: "Logged your weight on 3 or more days"),
            CheckItem(key: "week_omega", text: eatsFish ? "Ate fish or flax twice" : "Ate flax twice"),
            CheckItem(key: "week_batch", text: "Cooked a batch"),
        ]
        if profile.liftDays > 0 {
            items.append(CheckItem(key: "week_lift", text: "Lifted on 3 or more days"))
            items.append(CheckItem(key: "week_strength", text: "Lifts stayed the same or went up"))
        }
        return items
    }
}

// Has no streaks and says nothing about missed days
struct CheckList: View {
    let title: String
    let items: [CheckItem]
    let date: Int

    @Environment(\.modelContext) private var context
    @Query private var entries: [CheckEntry]
    @State private var failed = false

    init(title: String, items: [CheckItem], date: Int) {
        self.title = title
        self.items = items
        self.date = date
        _entries = Query(filter: #Predicate { $0.date == date })
    }

    var body: some View {
        Card {
            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
            ForEach(items, id: \.key) { item in
                let done = entries.filter { $0.itemKey == item.key }
                ChoiceRow(title: item.text, selected: !done.isEmpty, multiple: true) {
                    if done.isEmpty {
                        context.insert(CheckEntry(date: date, itemKey: item.key))
                    } else {
                        done.forEach(context.delete)
                    }
                    do { try context.save() } catch {
                        context.rollback()
                        failed = true
                    }
                }
                .accessibilityIdentifier("check-\(item.key)")
            }
        }
        .alert("That could not be saved. Try again.", isPresented: $failed) {}
    }
}
