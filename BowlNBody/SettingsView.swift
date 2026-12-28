import CoreTransferable
import DietCore
import SwiftData
import SwiftUI
import UserNotifications

struct SettingsView: View {
    // False for people who asked for no numbers. Nothing here may show them one
    let showsNumbers: Bool

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.eraseAll) private var eraseAll
    @AppStorage("usesPounds") private var pounds = Units.isUS
    @AppStorage("usesFeet") private var inches = Units.isUS
    @State private var copy: DataCopy?
    @State private var copyFailed = false
    @State private var asking = false

    var body: some View {
        NavigationStack {
            Page {
                Title("Settings")
                if showsNumbers { units }
                yourData
                Card {
                    NavigationLink("Privacy") { PrivacyPage() }.modifier(RowLink())
                    NavigationLink("How this works and sources") { SourcesPage(showsNumbers: showsNumbers) }.modifier(RowLink())
                }
                Note("Bowl n Body gives general food information. It does not replace a doctor. "
                    + "Check with your doctor before you change how you eat.")
                Note("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")")
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
        .task {
            do { copy = try DataCopy(context) } catch { copyFailed = true }
        }
        .confirmationDialog("Delete all your data?", isPresented: $asking, titleVisibility: .visible) {
            Button("Delete everything", role: .destructive) {
                dismiss()
                eraseAll()
            }
        } message: {
            Text("This removes your answers, plans, weights and photos from this phone. It cannot be undone.")
        }
    }

    private var units: some View {
        Card {
            Text("Units").font(.headline).accessibilityAddTraits(.isHeader)
            ChoiceRow(title: "Pounds", selected: pounds) { pounds = true }
            ChoiceRow(title: "Kilograms", selected: !pounds) { pounds = false }
            Divider()
            ChoiceRow(title: "Feet and inches", selected: inches) { inches = true }
            ChoiceRow(title: "Centimeters", selected: !inches) { inches = false }
        }
    }

    private var yourData: some View {
        Card {
            Text("Your data").font(.headline).accessibilityAddTraits(.isHeader)
            if let copy {
                ShareLink("Save a copy", item: copy, preview: SharePreview("Bowl n Body data")).buttonStyle(TonalButton())
            }
            if copyFailed { Text("The copy could not be made.").foregroundStyle(Color.problem) }
            Note("The copy holds your health answers, so only send it to people you trust. "
                + "Photos are not in it. You can share each one from its own page.")
            Button("Delete all data") { asking = true }
                .font(.headline).foregroundStyle(Color.problem).frame(maxWidth: .infinity, minHeight: 44)
        }
    }

}

private struct RowLink: ViewModifier {
    func body(content: Content) -> some View {
        content.font(.headline).foregroundStyle(Color.brand).multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
    }
}

extension Store {
    @MainActor static func deleteAll(_ context: ModelContext) throws {
        for file in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            where file.lastPathComponent.hasPrefix("photo-") {
            try FileManager.default.removeItem(at: file)
        }
        func clear<T: PersistentModel>(_ type: T.Type) throws {
            for item in try context.fetch(FetchDescriptor<T>()) { context.delete(item) }
        }
        try clear(PhotoEntry.self)
        try clear(CheckEntry.self)
        try clear(WaistEntry.self)
        try clear(WeightEntry.self)
        try clear(GroceryItem.self)
        try clear(PriceOverride.self)
        try clear(PlanDay.self)
        try clear(Profile.self)
        try context.save()
        for key in ["usesPounds", "usesFeet"] { UserDefaults.standard.removeObject(forKey: key) }
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
    }
}

// Everything the app stores, as JSON
struct DataCopy: Transferable {
    let json: Data

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { $0.json }.suggestedFileName("bowl-n-body-data.json")
    }

    private struct Person: Encodable {
        let name: String, healthFlags: [HealthFlag], birthDate: Date?, sex: Sex?, heightCm, goalKg: Double?, goal: Goal?
        let waistCm: Double?, activity: Activity?, liftDays, cardioDays: Int, cardioType: String, watchCalories: Double?
        let dietType: DietType?, allergies, dislikes, tools: [String], cookMinutes: Int, monthlyBudget: Double?, people: Int
        let targetKg: Double?, adjustment: Int, usesBuffer: Bool, pace, dietStart, lastChange, breakUntil: Int?

        init(_ p: Profile) {
            name = p.name; healthFlags = p.healthFlags; birthDate = p.birthDate; sex = p.sex; heightCm = p.heightCm
            goalKg = p.goalKg; goal = p.goal; waistCm = p.waistCm; activity = p.activity; liftDays = p.liftDays
            cardioDays = p.cardioDays; cardioType = p.cardioType; watchCalories = p.watchCalories; dietType = p.dietType
            allergies = p.allergies; dislikes = p.dislikes; tools = p.tools; cookMinutes = p.cookMinutes
            monthlyBudget = p.monthlyBudget; people = p.people; targetKg = p.targetKg; adjustment = p.adjustment; pace = p.pace; usesBuffer = p.usesBuffer
            dietStart = p.dietStart; lastChange = p.lastChange; breakUntil = p.breakUntil
        }
    }
    private struct Weight: Encodable { let date: Date, kg: Double }
    private struct Waist: Encodable { let date: Date, cm: Double }
    private struct PlannedDay: Encodable { let date: Int, meals: [SavedMeal] }
    private struct Check: Encodable { let date: Int, item: String }
    private struct Grocery: Encodable { let foodId: String, weekStart: Int, atHome, bought: Double }
    private struct FoodPrice: Encodable { let foodId: String, packG: Int, usd: Double }
    private struct All: Encodable {
        let profile: [Person], weights: [Weight], waists: [Waist], days: [PlannedDay]
        let checks: [Check], groceries: [Grocery], prices: [FoodPrice]
    }

    @MainActor init(_ context: ModelContext) throws {
        func all<T: PersistentModel>(_ type: T.Type) throws -> [T] { try context.fetch(FetchDescriptor<T>()) }
        let everything = All(
            profile: try all(Profile.self).map(Person.init),
            weights: try all(WeightEntry.self).map { Weight(date: $0.date, kg: $0.kg) },
            waists: try all(WaistEntry.self).map { Waist(date: $0.date, cm: $0.cm) },
            days: try all(PlanDay.self).map { PlannedDay(date: $0.date, meals: $0.meals) },
            checks: try all(CheckEntry.self).map { Check(date: $0.date, item: $0.itemKey) },
            groceries: try all(GroceryItem.self).map {
                Grocery(foodId: $0.foodId, weekStart: $0.weekStart, atHome: $0.atHome, bought: $0.bought)
            },
            prices: try all(PriceOverride.self).map { FoodPrice(foodId: $0.foodId, packG: $0.packG, usd: $0.usd) })
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        json = try encoder.encode(everything)
    }
}

private struct PrivacyPage: View {
    // Keep this the same as docs/PRIVACY.md
    private let points = [
        "Your answers, plans, weights and photos stay on this phone. We never get them.",
        "There is no account, no ads and no tracking.",
        "Your data is not in iCloud and not in phone backups. If you delete the app or lose the phone, it is gone.",
        "A copy only leaves the phone when you share it yourself.",
        "The camera and photos are only used when you add a progress photo.",
        "You can delete everything at any time in Settings.",
    ]

    var body: some View {
        Page {
            Title("Privacy")
            Card { ForEach(points, id: \.self) { Text($0).fixedSize(horizontal: false, vertical: true) } }
        }
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct SourcesPage: View {
    let showsNumbers: Bool

    private struct Source { let title, text, link, url: String }

    private let numbers = [
        Source(title: "Calories your body uses",
               text: "We use the Mifflin St Jeor formula with your age, sex, height and weight, then multiply by how active you are. If you enter active calories from a watch, we add 80 in 100 of them instead, plus 10 in 100 for digesting food. "
                + "It is an estimate. Your real number can be higher or lower.",
               link: "Mifflin and others, 1990", url: "https://pubmed.ncbi.nlm.nih.gov/2305711/"),
        Source(title: "Lowest calories we show",
               text: "We stay at or above 1200 calories for women and 1500 for men, unless your body uses less than that.",
               link: "Adult weight guideline, 2013", url: "https://pmc.ncbi.nlm.nih.gov/articles/PMC5819889"),
        Source(title: "Slow weight loss", text: "Losing about 1 to 2 pounds a week is easier to keep off.",
               link: "CDC, steps for losing weight", url: "https://www.cdc.gov/healthy-weight-growth/losing-weight/index.html"),
        Source(title: "Healthy weight range", text: "We do not plan weight loss under a body mass index of 18.5.",
               link: "CDC, adult BMI categories", url: "https://www.cdc.gov/bmi/adult-calculator/bmi-categories.html"),
        Source(title: "Protein", text: "We use 1.4 to 1.8 grams for each kilogram of your goal weight.",
               link: "Sports nutrition society, 2017", url: "https://pubmed.ncbi.nlm.nih.gov/28642676/"),
        Source(title: "Fiber", text: "We aim for 14 grams for every 1000 calories, and at least 25 grams.",
               link: "Dietary Guidelines for Americans", url: "https://www.dietaryguidelines.gov/"),
        Source(title: "Food values", text: "Most values match the USDA food database. Brands differ, so check your labels.",
               link: "USDA FoodData Central", url: "https://fdc.nal.usda.gov/"),
    ]
    private let safety = [
        Source(title: "Cooking meat safely", text: "Cook poultry to 165 F and check it with a thermometer.",
               link: "USDA safe temperature chart",
               url: "https://www.fsis.usda.gov/food-safety/safe-food-handling-and-preparation/food-safety-basics/safe-temperature-chart"),
        Source(title: "Cooking beans safely", text: "Raw or undercooked kidney beans can make you sick.",
               link: "FDA, natural toxins in food",
               url: "https://www.fda.gov/food/chemical-contaminants-pesticides/natural-toxins-food"),
    ]

    var body: some View {
        Page {
            Title("How this works and sources")
            Text("These are general guides, not medical advice. Check with your doctor before you make health choices.")
                .fixedSize(horizontal: false, vertical: true)
            ForEach(showsNumbers ? numbers + safety : safety, id: \.title) { source in
                Card {
                    Text(source.title).font(.headline).accessibilityAddTraits(.isHeader)
                    Text(source.text).fixedSize(horizontal: false, vertical: true)
                    Link(source.link, destination: URL(string: source.url)!)
                        .foregroundStyle(Color.brand).multilineTextAlignment(.leading).frame(minHeight: 44)
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
    }
}
