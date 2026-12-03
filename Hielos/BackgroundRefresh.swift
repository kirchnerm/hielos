import BackgroundTasks
import Foundation

/// Hintergrund-Aktualisierung: Plan neu laden und Hinweise neu einplanen.
/// iOS entscheidet selbst, wann (und ob) die App geweckt wird – `earliestBeginDate` ist nur ein Wunsch.
enum BackgroundRefresh {
    /// Muss in Info.plist unter BGTaskSchedulerPermittedIdentifiers stehen.
    static let identifier = "de.kirchnerm.hielos.refresh"
    static let interval: TimeInterval = 3 * 3600

    static func scheduleNext() {
        let request = BGAppRefreshTaskRequest(identifier: identifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: interval)
        try? BGTaskScheduler.shared.submit(request)
    }

    @MainActor
    static func run() async {
        scheduleNext()
        await ScheduleStore.shared.refresh()
        await NotificationManager.shared.reschedule()
    }
}
