import DietCore
import SwiftData
import SwiftUI

struct HealthQuestion {
    let flag: HealthFlag
    let text: String
    let why: String
}

let healthQuestions = [
    HealthQuestion(flag: .eatingDisorderHistory, text: "Have you ever had an eating disorder, or do you have one now?",
                   why: "Numbers can make this harder. If yes, we hide all of them."),
    HealthQuestion(flag: .pregnant, text: "Are you pregnant?",
                   why: "Pregnancy changes what your body needs."),
    HealthQuestion(flag: .breastfeeding, text: "Are you breastfeeding?",
                   why: "Making milk takes extra energy."),
    HealthQuestion(flag: .diabetesMedication, text: "Do you take insulin or diabetes medicine?",
                   why: "Eating differently can change your blood sugar."),
    HealthQuestion(flag: .kidneyDisease, text: "Do you have kidney disease?",
                   why: "The right amount of protein may be different for you."),
    HealthQuestion(flag: .heartDisease, text: "Do you have heart disease?",
                   why: "Your doctor may want you to limit some foods."),
    HealthQuestion(flag: .bloodThinner, text: "Do you take blood thinners?",
                   why: "Some foods, like leafy greens, can affect them."),
]

struct OnboardingView: View {
    let profile: Profile?
    let weight: WeightEntry?
    let canCancel: Bool
    let onDone: () -> Void

    @Environment(\.modelContext) private var context
    @State private var draft: Draft
    @State private var index = 0
    @State private var problem: String?

    init(profile: Profile?, weight: WeightEntry?, canCancel: Bool, onDone: @escaping () -> Void) {
        self.profile = profile
        self.weight = weight
        self.canCancel = canCancel
        self.onDone = onDone
        _draft = State(initialValue: Draft(profile: profile, weight: weight))
    }

    private var step: Step { draft.steps[index] }
    private var isLast: Bool { index == draft.steps.count - 1 }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            page.id(step)
            bottomBar
        }
        .background(Color.page.ignoresSafeArea())
    }

    private var topBar: some View {
        VStack(spacing: 8) {
            HStack {
                if index > 0 {
                    Button { problem = nil; index -= 1 } label: {
                        Image(systemName: "arrow.left").font(.title3).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Back")
                } else if canCancel {
                    Button("Cancel", action: onDone).frame(minHeight: 44)
                }
                Spacer()
                Text("Step \(index + 1) of \(draft.steps.count)")
                    .font(.subheadline).foregroundStyle(Color.inkSoft).frame(minHeight: 44)
            }
            ProgressView(value: Double(index + 1), total: Double(draft.steps.count))
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    private var bottomBar: some View {
        VStack(spacing: 8) {
            if let problem {
                Label(problem, systemImage: "exclamationmark.circle").font(.subheadline)
                    .foregroundStyle(Color.problem).accessibilityIdentifier("problem")
            }
            Button(isLast ? "Finish" : "Next", action: next).buttonStyle(FilledButton())
        }
        .padding(16)
    }

    private func next() {
        problem = draft.problem(on: step)
        if let problem {
            AccessibilityNotification.Announcement(problem).post()
        } else if !isLast {
            index += 1
        } else {
            do {
                try draft.save(to: profile, latest: weight, in: context)
                onDone()
            } catch {
                context.rollback()
                problem = "Your answers could not be saved. Try again."
            }
        }
    }

    @ViewBuilder private var page: some View {
        switch step {
        case .welcome: WelcomePage(draft: $draft)
        case .health: HealthPage(draft: $draft)
        case .birthDate: BirthDatePage(draft: $draft)
        case .body: BodyPage(draft: $draft)
        case .activity: ActivityPage(draft: $draft)
        case .food: FoodPage(draft: $draft)
        }
    }
}

private struct WelcomePage: View {
    @Binding var draft: Draft

    var body: some View {
        Page {
            Text("Bowl n Body").font(.largeTitle.bold()).foregroundStyle(Color.brand)
                .accessibilityAddTraits(.isHeader)
            Text("Meals that fit you.").font(.title3)
            Card {
                Field(label: "Your name (optional)", text: $draft.name, keyboard: .default)
                    .textContentType(.givenName)
            }
            Card {
                Label("Your answers stay on this phone.", systemImage: "lock")
                Label("This app does not replace a doctor.", systemImage: "stethoscope")
            }
        }
    }
}

private struct HealthPage: View {
    @Binding var draft: Draft

    var body: some View {
        Page {
            Title("A few private questions")
            Note("These keep the plan safe for you. Your answers stay on this phone.")
            ForEach(healthQuestions, id: \.flag) { question in
                Card {
                    Text(question.text).font(.headline).fixedSize(horizontal: false, vertical: true)
                    Note(question.why)
                    YesNo(id: question.flag.rawValue, question: question.text, answer: $draft.answers[question.flag])
                }
            }
        }
    }
}

private struct BirthDatePage: View {
    @Binding var draft: Draft

    var body: some View {
        Page {
            Title("When were you born?")
            Note("Age changes how much energy your body uses. The plan is for adults only.")
            Card {
                Field(label: "Day", text: $draft.day, keyboard: .numberPad)
                Text("Month").font(.subheadline.weight(.medium)).foregroundStyle(Color.inkSoft)
                    .accessibilityHidden(true)
                Menu {
                    ForEach(1...12, id: \.self) { month in
                        Button(Calendar.current.monthSymbols[month - 1]) { draft.month = month }
                    }
                } label: {
                    HStack {
                        Text(draft.month.map { Calendar.current.monthSymbols[$0 - 1] } ?? "Choose")
                        Spacer()
                        Image(systemName: "chevron.down")
                    }
                    .foregroundStyle(Color.ink)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 52)
                    .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(Color.line) }
                }
                .accessibilityLabel("Month")
                .accessibilityValue(draft.month.map { Calendar.current.monthSymbols[$0 - 1] } ?? "Not chosen")
                .accessibilityIdentifier("month")
                Field(label: "Year", text: $draft.year, keyboard: .numberPad)
            }
        }
    }
}

private struct BodyPage: View {
    @Binding var draft: Draft

    var body: some View {
        Page {
            Title("Your body and goal")
            Card {
                Text("Sex for the formula").font(.headline)
                Note("The calorie formula has two versions. Pick the one that fits your body best.")
                ChoiceRow(title: "Male", selected: draft.sex == .male) { draft.sex = .male }
                ChoiceRow(title: "Female", selected: draft.sex == .female) { draft.sex = .female }
            }
            Card {
                Picker("Height unit", selection: Binding { draft.usesFeet } set: { draft.useFeet($0) }) {
                    Text("cm").tag(false)
                    Text("ft and in").tag(true)
                }
                .pickerStyle(.segmented)
                if draft.usesFeet {
                    Field(label: "Height", unit: "feet", text: $draft.height)
                    Field(label: "Height", unit: "inches", text: $draft.inches)
                } else {
                    Field(label: "Height", unit: "cm", text: $draft.height)
                }
                Field(label: "Waist (optional)", unit: draft.usesFeet ? "inches" : "cm", text: $draft.waist)
            }
            Card {
                Picker("Weight unit", selection: Binding { draft.usesPounds } set: { draft.usePounds($0) }) {
                    Text("kg").tag(false)
                    Text("lb").tag(true)
                }
                .pickerStyle(.segmented)
                Field(label: "Weight now", unit: draft.usesPounds ? "lb" : "kg", text: $draft.weight)
            }
            Card {
                Text("Your goal").font(.headline)
                ChoiceRow(title: "Lose weight", selected: draft.goal == .lose) { draft.goal = .lose }
                ChoiceRow(title: "Stay the same", selected: draft.goal == .maintain) { draft.goal = .maintain }
                ChoiceRow(title: "Gain weight", selected: draft.goal == .gain) { draft.goal = .gain }
                if let goal = draft.goal, goal != .maintain {
                    Field(label: "Goal weight", unit: draft.usesPounds ? "lb" : "kg", text: $draft.goalWeight)
                }
            }
        }
    }
}

private struct ActivityPage: View {
    @Binding var draft: Draft

    private let levels: [(Activity, String, String)] = [
        (.sedentary, "Mostly sitting", "Desk job, little exercise"),
        (.light, "Lightly active", "Exercise 1 to 3 days a week"),
        (.moderate, "Active", "Exercise 4 to 5 days a week"),
        (.hard, "Very active", "Hard exercise 6 to 7 days, or on your feet all day"),
    ]

    var body: some View {
        Page {
            Title("How active are you?")
            Note("Not sure? Pick the lower one. A level that is too high gives you too many calories.")
            Card {
                ForEach(levels, id: \.0) { level in
                    ChoiceRow(title: level.1, detail: level.2, selected: draft.activity == level.0) {
                        draft.activity = level.0
                    }
                }
            }
            Card {
                Stepper("Lifting days a week: \(draft.liftDays)", value: $draft.liftDays, in: 0...7)
                Stepper("Cardio days a week: \(draft.cardioDays)", value: $draft.cardioDays, in: 0...7)
                if draft.cardioDays > 0 {
                    Field(label: "Type of cardio (optional)", text: $draft.cardioType, keyboard: .default)
                }
            }
            Card {
                Field(label: "Active calories from a watch (optional)", unit: "a day", text: $draft.watchCalories)
                Note("If you fill this in, we use it in place of your activity level. Use your usual day, and the active number, not the total. Watches often read high, so we count 80 in 100 of it.")
            }
        }
    }
}

let dietNames: [(DietType, String, String)] = [
    (.nonVegetarian, "Non vegetarian", "Everything"),
    (.eggetarian, "Eggetarian", "No meat or fish"),
    (.vegetarian, "Vegetarian", "No meat, fish or eggs"),
    (.vegan, "Vegan", "No meat, fish, eggs, dairy or honey"),
    (.jain, "Jain", "No meat, fish, eggs, honey, roots, onion or garlic"),
]

extension DietType {
    var title: String { dietNames.first { $0.0 == self }!.1 }
}

private struct FoodPage: View {
    @Binding var draft: Draft
    @State private var showDislikes = false

    private let allergies = [("dairy", "Dairy"), ("egg", "Egg"), ("fish", "Fish"), ("gluten", "Gluten"),
                             ("peanut", "Peanut"), ("tree_nut", "Tree nuts"), ("soy", "Soy"), ("coconut", "Coconut")]
    private let tools = [("stove", "Stove"), ("oven", "Oven"), ("microwave", "Microwave"), ("air_fryer", "Air fryer"),
                         ("pressure_cooker", "Pressure cooker"), ("blender", "Blender"), ("fridge", "Fridge")]

    var body: some View {
        Page {
            Title("How do you eat?")
            Card {
                Text("Diet type").font(.headline)
                ForEach(dietNames, id: \.0) { diet in
                    ChoiceRow(title: diet.1, detail: diet.2, selected: draft.diet == diet.0) { draft.diet = diet.0 }
                }
            }
            Card {
                Text("Allergies").font(.headline)
                Note("We leave out foods with these. If yours is not listed, check every ingredient yourself.")
                checks(allergies, $draft.allergies)
            }
            Card {
                Text("Foods you do not like").font(.headline)
                Button(draft.dislikes.isEmpty ? "Choose foods" : "\(draft.dislikes.count) chosen") {
                    showDislikes = true
                }
                .buttonStyle(TonalButton())
            }
            Card {
                Text("Your kitchen").font(.headline)
                checks(tools, $draft.tools)
                Stepper("Cooking time: \(draft.cookMinutes) minutes a day", value: $draft.cookMinutes,
                        in: FormLimits.cookMinutes, step: 10)
            }
            Card {
                Field(label: "Food budget (optional)", unit: "USD a month", text: $draft.budget)
                Stepper("People eating: \(draft.people)", value: $draft.people, in: 1...12)
            }
        }
        .sheet(isPresented: $showDislikes) { DislikesSheet(chosen: $draft.dislikes) }
    }

    private func checks(_ items: [(String, String)], _ chosen: Binding<Set<String>>) -> some View {
        ForEach(items, id: \.0) { item in
            ChoiceRow(title: item.1, selected: chosen.wrappedValue.contains(item.0), multiple: true) {
                chosen.wrappedValue.formSymmetricDifference([item.0])
            }
        }
    }
}

private struct DislikesSheet: View {
    @Binding var chosen: Set<String>
    @State private var search = ""
    @Environment(\.dismiss) private var dismiss

    private var foods: [Food] {
        FoodData.bundled.foods.values
            .filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) }
            .sorted { $0.name < $1.name }
    }

    var body: some View {
        NavigationStack {
            List(foods) { food in
                ChoiceRow(title: food.name, selected: chosen.contains(food.id), multiple: true) {
                    chosen.formSymmetricDifference([food.id])
                }
            }
            .searchable(text: $search)
            .navigationTitle("Foods to skip")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
    }
}
