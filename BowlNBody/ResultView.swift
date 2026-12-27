import DietCore
import SwiftData
import SwiftUI

// Shows whatever DietCore returned. There is no gate logic here
struct ResultScreen: View {
    let profile: Profile
    let weightKg: Double?
    let result: TargetResult
    let onEdit: () -> Void

    @Environment(\.modelContext) private var context
    @State private var saveFailed = false

    var body: some View {
        content.modifier(ProfileToolbar(profile: profile, canReport: result != .noNumbers, onEdit: onEdit))
            .alert("That could not be saved. Try again.", isPresented: $saveFailed) {}
    }

    @ViewBuilder private var content: some View {
        switch result {
        case .ok(let targets):
            TargetsView(targets: targets, profile: profile)
        case .noNumbers:
            NoNumbersView(profile: profile, onEdit: onEdit)
        case .blocked(.under18):
            GateView(icon: "person.2", title: "This plan is for adults",
                     text: "Your body is still growing, so it needs a different kind of advice. "
                        + "Talk to a parent and a doctor about food and your goals.")
        case .blocked(.pregnantOrBreastfeeding):
            GateView(icon: "heart", title: "Talk to your doctor about food",
                     text: "Your body needs more right now. Your doctor can tell you what is right for you and your baby.")
        case .blocked(.bmiTooLowForLoss):
            GateView(icon: "leaf", title: "Losing weight is not a safe goal here",
                     text: "Your weight now or your goal weight is under the healthy range for your height. "
                        + "You can stay at your weight now, or change your goal in your answers.") {
                Button("Stay at my weight") {
                    change {
                        profile.goal = .maintain
                        profile.goalKg = weightKg
                        profile.targetKg = weightKg
                        profile.adjustment = 0
                        profile.dietStart = nil
                    }
                }
                .buttonStyle(FilledButton())
            }
        case .needsClinician:
            GateView(icon: "stethoscope", title: "Check with your doctor first",
                     text: "You told us about \(conditions). Changing how you eat can affect this. "
                        + "Ask your doctor or dietitian if a diet change is okay for you.") {
                Button("My doctor agreed to a diet change") {
                    change { profile.healthFlags.append(.clinicianOk) }
                }
                .buttonStyle(FilledButton())
                Note("Only tap this if you have talked to them about everything listed here.")
            }
        }
    }

    private var conditions: String {
        let names: [HealthFlag: String] = [
            .diabetesMedication: "insulin or diabetes medicine", .kidneyDisease: "kidney disease",
            .heartDisease: "heart disease", .bloodThinner: "blood thinners",
        ]
        return HealthFlag.clinical.filter(profile.healthFlags.contains).compactMap { names[$0] }
            .formatted(.list(type: .and))
    }

    private func change(_ edit: () -> Void) {
        edit()
        do { try context.save() } catch {
            context.rollback()
            saveFailed = true
        }
    }
}

// Edit and Help sit on every main screen
struct ProfileToolbar: ViewModifier {
    let profile: Profile
    let canReport: Bool
    let onEdit: () -> Void

    @Environment(\.modelContext) private var context
    @State private var showHelp = false
    @State private var showSettings = false
    @State private var saveFailed = false

    func body(content: Content) -> some View {
        content
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Edit answers", action: onEdit) }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button("Settings", systemImage: "gearshape") { showSettings = true }
                    Button("Help") { showHelp = true }
                }
            }
            .sheet(isPresented: $showSettings) { SettingsView(showsNumbers: canReport) }
            .sheet(isPresented: $showHelp) {
                HelpSheet(canReport: canReport) {
                    profile.healthFlags.append(.eatingDisorderHistory)
                    do { try context.save() } catch {
                        context.rollback()
                        saveFailed = true
                    }
                }
            }
            .alert("That could not be saved. Try again.", isPresented: $saveFailed) {}
    }
}

private struct TargetsView: View {
    let targets: Targets
    let profile: Profile

    var body: some View {
        Page {
            Title(profile.name.isEmpty ? "Your daily targets" : "\(profile.name), your daily targets")
            VStack(alignment: .leading, spacing: 4) {
                Text("Calories").font(.headline)
                Text(targets.calories.formatted()).font(.largeTitle.bold())
            }
            .foregroundStyle(Color.onBrandSoft)
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.brandSoft, in: .rect(cornerRadius: 16))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("calories")
            Card {
                MacroRow(name: "Protein", grams: targets.proteinG)
                Divider()
                MacroRow(name: "Carbs", grams: targets.carbsG)
                Divider()
                MacroRow(name: "Fiber", grams: targets.fiberG)
            }
            if let weeks = targets.weeksToGoal {
                Card {
                    Text("About \(weeks) \(weeks == 1 ? "week" : "weeks") to your goal").font(.headline)
                    Note("This is a rough guess. Weight loss slows down over time.")
                }
            }
            Card {
                Text("Why these numbers").font(.headline)
                Text(calorieReason).fixedSize(horizontal: false, vertical: true)
                Text(proteinReason).fixedSize(horizontal: false, vertical: true)
            }
            NavigationLink("Details and sources") { DetailView(targets: targets) }
                .buttonStyle(TonalButton())
            Note("These are estimates, not medical advice. Check with your doctor before a big change.")
        }
    }

    private var calorieReason: String {
        let use = "Your body uses about \(targets.tdee.formatted()) calories a day at your activity level."
        let cut = targets.tdee - targets.calories
        if profile.isOnBreak(Day.today) {
            return use + " This is your week at that level, so nothing is taken off."
        }
        switch profile.goal {
        case .gain: return use + " We added about \((-cut).formatted()) so you gain slowly."
        case .lose where cut < 10: return use + " That is already low, so we did not take any off."
        case .lose where targets.floorApplied:
            return use + " We took off about \(cut.formatted()) and stopped there, so you do not eat too little."
        case .lose: return use + " We took off about \(cut.formatted()) so you lose weight slowly."
        default: return use + " Eating about that much keeps your weight steady."
        }
    }

    private var proteinReason: String {
        profile.liftDays >= 2 ? "Protein is set for your goal weight, with extra because you lift."
            : "Protein is set for your goal weight. It helps you keep muscle."
    }
}

private struct MacroRow: View {
    let name: String
    let grams: Int

    var body: some View {
        HStack {
            Text(name)
            Spacer()
            Text("\(grams) g").font(.title3.bold())
        }
        .frame(minHeight: 32)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(name.lowercased())
    }
}

private struct DetailView: View {
    let targets: Targets

    private let sources = [
        ("Calorie formula: Mifflin and others, 1990", "https://pubmed.ncbi.nlm.nih.gov/2305711/"),
        ("Protein: International Society of Sports Nutrition, 2017", "https://pubmed.ncbi.nlm.nih.gov/28642676/"),
        ("Fiber: Dietary Guidelines for Americans", "https://www.dietaryguidelines.gov/"),
    ]

    var body: some View {
        Page {
            Title("All daily numbers")
            Card {
                HStack {
                    Text("Calories")
                    Spacer()
                    Text(targets.calories.formatted()).font(.title3.bold())
                }
                .accessibilityElement(children: .combine)
                MacroRow(name: "Protein", grams: targets.proteinG)
                MacroRow(name: "Carbs", grams: targets.carbsG)
                MacroRow(name: "Fiber", grams: targets.fiberG)
                MacroRow(name: "Fat", grams: targets.fatG)
            }
            Card {
                Text("Energy your body uses").font(.headline)
                Text("At rest: about \(targets.bmr.formatted()) calories a day")
                Text("With your activity: about \(targets.tdee.formatted()) calories a day")
            }
            Card {
                Text("Sources").font(.headline)
                ForEach(sources, id: \.1) { source in
                    Link(destination: URL(string: source.1)!) {
                        Text(source.0).underline().multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    }
                }
            }
            Note("Check with your doctor before you change how you eat.")
        }
        .navigationTitle("Details")
        .navigationBarTitleDisplayMode(.inline)
    }
}
