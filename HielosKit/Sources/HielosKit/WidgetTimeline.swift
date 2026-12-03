import Foundation

/// Zeitpunkte für Widget-Einträge: jetzt, alle `step` Sekunden (auf volle Schritte gerundet)
/// und genau zu jeder Öffnung/Schließung im Zeitraum `horizon`.
public enum WidgetTimeline {
    public static func dates(for schedule: Schedule?, from now: Date,
                             horizon: TimeInterval = 4 * 3600,
                             step: TimeInterval = 5 * 60) -> [Date] {
        let end = now.addingTimeInterval(horizon)
        var dates: Set<Date> = [now]
        var t = (now.timeIntervalSinceReferenceDate / step).rounded(.down) * step + step
        while t <= end.timeIntervalSinceReferenceDate {
            dates.insert(Date(timeIntervalSinceReferenceDate: t))
            t += step
        }
        if let schedule {
            for change in schedule.changes(after: now, within: horizon) {
                dates.insert(change.date)
            }
        }
        return dates.sorted()
    }
}
