import Foundation
import HielosKit
import Observation
import UserNotifications

/// Verwaltet Einstellungen, Berechtigung und die bei iOS eingeplanten lokalen Hinweise.
@MainActor @Observable
final class NotificationManager {
    static let shared = NotificationManager(store: .shared)

    var settings: NotificationSettings {
        didSet {
            guard settings != oldValue else { return }
            save()
            Task { await reschedule() }
        }
    }
    private(set) var authorization: UNAuthorizationStatus = .notDetermined
    /// Was zuletzt eingeplant wurde (für die Vorschau).
    private(set) var planned: [PlannedNotification] = []

    private let store: ScheduleStore
    private let center = UNUserNotificationCenter.current()
    private static let defaultsKey = "notificationSettings"

    init(store: ScheduleStore) {
        self.store = store
        if let data = UserDefaults.standard.data(forKey: Self.defaultsKey),
           let saved = try? JSONDecoder().decode(NotificationSettings.self, from: data) {
            settings = saved
        } else {
            settings = NotificationSettings()
        }
    }

    var isDenied: Bool { authorization == .denied }

    func refreshAuthorization() async {
        authorization = await center.notificationSettings().authorizationStatus
    }

    /// Fragt beim ersten Einschalten nach der Erlaubnis.
    func requestAuthorizationIfNeeded() async {
        await refreshAuthorization()
        guard authorization == .notDetermined else { return }
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
        await refreshAuthorization()
        await reschedule()
    }

    /// Ersetzt alle eingeplanten Hinweise anhand des aktuellen Plans und der Einstellungen.
    func reschedule() async {
        guard let schedule = store.schedule else { return }
        let next = NotificationPlanner.plan(schedule, settings: settings, now: .now)
        planned = next
        center.removeAllPendingNotificationRequests()

        await refreshAuthorization()
        guard authorization == .authorized || authorization == .provisional else { return }

        let cal = schedule.calendar
        for item in next {
            let content = UNMutableNotificationContent()
            content.title = item.title
            content.body = item.body
            content.sound = .default
            content.threadIdentifier = item.area.id
            var when = cal.dateComponents([.year, .month, .day, .hour, .minute], from: item.fireDate)
            when.timeZone = cal.timeZone
            let trigger = UNCalendarNotificationTrigger(dateMatching: when, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: item.id, content: content, trigger: trigger))
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(settings) {
            UserDefaults.standard.set(data, forKey: Self.defaultsKey)
        }
    }
}

/// Zeigt Hinweise auch an, während die App im Vordergrund ist.
final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate, Sendable {
    static let shared = NotificationDelegate()

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}
