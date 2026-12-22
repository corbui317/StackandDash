import StackKit
import SwiftUI
import UserNotifications

enum Notifier {
    /// Returns at once: asking for permission waits for the user's answer, and polling must not.
    static func post(_ alerts: [StackAlert]) {
        guard !alerts.isEmpty else { return }
        Task {
            let center = UNUserNotificationCenter.current()
            guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return }
            for alert in alerts {
                let content = UNMutableNotificationContent()
                content.title = alert.title
                content.body = alert.body
                content.sound = .default
                try? await center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
            }
        }
    }
}

/// Per-instance notification switches. "Down" and "back up" share one switch.
struct NotificationToggles: View {
    @Binding var instance: Instance

    var body: some View {
        Section("Notify me when") {
            toggle("It goes down or comes back", [.down, .recovered])
            if instance.kind == .seerr {
                toggle("Someone makes a new request", [.newRequest])
            }
            if instance.kind == .radarr || instance.kind == .sonarr {
                toggle("A download fails", [.failedDownload])
            }
        }
    }

    private func toggle(_ title: String, _ kinds: Set<AlertKind>) -> some View {
        Toggle(title, isOn: Binding(
            get: { instance.mutedAlerts.isDisjoint(with: kinds) },
            set: { if $0 { instance.mutedAlerts.subtract(kinds) } else { instance.mutedAlerts.formUnion(kinds) } }))
    }
}
