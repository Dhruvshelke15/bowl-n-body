import SwiftUI
import UserNotifications

// Cooking timers. A local notification rings even when the phone is locked
@Observable @MainActor
final class StepTimers {
    private(set) var ends: [String: Date] = [:]
    private(set) var alertsOff = false
    private let presenter = Presenter()

    init() { UNUserNotificationCenter.current().delegate = presenter }

    func start(_ id: String, dish: String, seconds: Int) async {
        let end = Date.now.addingTimeInterval(Double(seconds))
        ends[id] = end
        let center = UNUserNotificationCenter.current()
        // iOS only asks the first time
        let allowed = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        alertsOff = !allowed
        // The timer may have been stopped, or may have ended, while the question was open
        let left = end.timeIntervalSinceNow
        guard allowed, ends[id] == end, left > 0 else { return }
        let content = UNMutableNotificationContent()
        content.title = "Timer done"
        content.body = dish
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: left, repeats: false)
        do { try await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger)) } catch {
            alertsOff = true
        }
        // Stopped while the alert was being added
        if ends[id] != end { center.removePendingNotificationRequests(withIdentifiers: [id]) }
    }

    func stop(_ id: String) {
        ends[id] = nil
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
    }
}

// Shows the alert while the app is open too
private final class Presenter: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification)
        async -> UNNotificationPresentationOptions { [.banner, .sound] }
}

struct TimerButton: View {
    let id: String
    let dish: String
    let seconds: Int
    @Environment(StepTimers.self) private var timers

    private var length: String {
        seconds % 60 == 0 ? "\(seconds / 60) minute" : "\(seconds) second"
    }

    var body: some View {
        if let end = timers.ends[id] {
            TimelineView(.explicit([end])) { _ in
                let done = end <= .now
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        if done {
                            Label("Time is up", systemImage: "checkmark.circle").font(.headline)
                        } else {
                            Text(timerInterval: Date.now...end, countsDown: true)
                                .font(.title3.bold().monospacedDigit())
                        }
                        Spacer()
                        Button(done ? "Clear" : "Stop timer") { timers.stop(id) }
                            .foregroundStyle(Color.brand).frame(minHeight: 44)
                    }
                    if timers.alertsOff, !done { Note("Alerts are off, so keep the app open to see the timer.") }
                }
            }
        } else {
            Button { Task { await timers.start(id, dish: dish, seconds: seconds) } } label: {
                Label("Start \(length) timer", systemImage: "timer")
                    .foregroundStyle(Color.brand).frame(minHeight: 44)
            }
        }
    }
}
