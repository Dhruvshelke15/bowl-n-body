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
    @State private var showTargets = false
    @State private var timers = StepTimers()

    var body: some View {
        let profile = profiles.first
        let weight = weights.first
        if !editing, let profile, let result = profile.result(weightKg: weight?.kg) {
            Group {
                // Only ok has targets, so nobody behind a gate can reach a plan
                if case .ok(let targets) = result, let request = profile.planRequest(targets) {
                    MainTabs(profile: profile, request: request, startOnTargets: showTargets || planDays.isEmpty) {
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
