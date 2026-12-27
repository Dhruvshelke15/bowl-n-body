import DietCore
import SwiftData
import SwiftUI

@main
struct BowlNBodyApp: App {
    private let store = Result { try Store.open() }

    // Nil follows the phone setting
    private var testColorScheme: ColorScheme? {
        #if DEBUG
        if ProcessInfo.processInfo.environment["UITEST_DARK"] != nil { return .dark }
        #endif
        return nil
    }

    var body: some Scene {
        WindowGroup {
            switch store {
            case .success(let container):
                RootView().modelContainer(container).tint(Color.brand)
                    .preferredColorScheme(testColorScheme)
            case .failure:
                Page {
                    Title("Your data could not be opened")
                    Text("Close the app and open it again. Your data has not been deleted.")
                }
            }
        }
    }
}

struct RootView: View {
    @Query private var profiles: [Profile]
    @Query(sort: \WeightEntry.date, order: .reverse) private var weights: [WeightEntry]
    @Query private var planDays: [PlanDay]
    @State private var editing = false
    @State private var today = Day.today
    @Environment(\.scenePhase) private var scenePhase
    @State private var showTargets = false
    @State private var timers = StepTimers()
    @State private var erasing = false
    @State private var eraseFailed = false
    @Environment(\.modelContext) private var context

    var body: some View {
        screen
            .environment(\.eraseAll) { erasing = true }
            .alert("Some data could not be deleted. Try again in Settings.", isPresented: $eraseFailed) {}
            .onChange(of: scenePhase) { if scenePhase == .active { today = Day.today } }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
                today = Day.today
            }
            #if DEBUG
            .modifier(TestHistory())
            #endif
    }

    // Runs only after every screen that reads the data is gone. Reading a deleted profile crashes the app
    private func erase() {
        do { try Store.deleteAll(context) } catch {
            context.rollback()
            eraseFailed = true
        }
        timers = StepTimers()
        showTargets = false
        erasing = false
    }

    @ViewBuilder private var screen: some View {
        let profile = profiles.first
        let weight = weights.first
        if erasing {
            ProgressView("Deleting").task { erase() }
        } else if !editing, let profile, let result = profile.result(weights: weights, today: today) {
            Group {
                // Only ok has targets, so nobody behind a gate can reach a plan
                if case .ok(let targets) = result, let request = profile.planRequest(targets) {
                    MainTabs(profile: profile, request: request, today: today, startOnTargets: showTargets || planDays.isEmpty) {
                        editing = true
                    }
                } else {
                    NavigationStack {
                        ResultScreen(profile: profile, weightKg: weight?.kg, result: result) { editing = true }
                    }
                }
            }
            .environment(timers)
        } else {
            OnboardingView(profile: profile, weight: weight, canCancel: editing) {
                showTargets = true
                editing = false
            }
        }
    }
}

extension EnvironmentValues {
    @Entry var eraseAll: () -> Void = {}
}

#if DEBUG
// UI tests pass past weights in kg, oldest first, with the last one for today
private struct TestHistory: ViewModifier {
    @Environment(\.modelContext) private var context

    func body(content: Content) -> some View {
        content.task {
            let env = ProcessInfo.processInfo.environment
            guard env["UITEST_STORE"] != nil, let list = env["UITEST_WEIGHTS"] else { return }
            try? context.delete(model: WeightEntry.self)
            let weights = list.split(separator: ",").compactMap { Double($0) }
            for (i, kg) in weights.enumerated() {
                context.insert(WeightEntry(date: Day.date(Day.adding(i + 1 - weights.count, to: Day.today)), kg: kg))
            }
            try? context.save()
        }
    }
}
#endif
