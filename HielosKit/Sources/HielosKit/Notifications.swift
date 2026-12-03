import Foundation

/// Worüber der Nutzer informiert werden möchte.
public struct NotificationSettings: Codable, Hashable, Sendable {
    /// Flächen, deren Öffnung gemeldet wird. Leer = Hinweise aus.
    public var areaIds: Set<String>
    /// Wie viele Minuten vor der Öffnung (0 = bei Öffnung).
    public var leadMinutes: Int

    public static let leadOptions = [0, 15, 30, 60]

    public init(areaIds: Set<String> = [], leadMinutes: Int = 30) {
        self.areaIds = areaIds
        self.leadMinutes = leadMinutes
    }

    public var isEnabled: Bool { !areaIds.isEmpty }
}

/// Ein einzuplanender lokaler Hinweis.
public struct PlannedNotification: Identifiable, Hashable, Sendable {
    /// Stabil pro Fläche und Öffnung, damit Neuplanen dieselben IDs erzeugt.
    public let id: String
    public let opening: OpenInterval
    public let fireDate: Date
    public let title: String
    public let body: String

    public var area: Area { opening.area }
}

public enum NotificationPlanner {
    /// iOS behält höchstens 64 geplante Hinweise pro App; etwas Reserve lassen.
    public static let maxPending = 60

    /// Hinweise für alle künftigen Öffnungen der gewählten Flächen, frühester zuerst.
    /// Öffnungen, deren Hinweiszeitpunkt schon vorbei ist, werden übersprungen (kein verspäteter Hinweis).
    public static func plan(_ schedule: Schedule, settings: NotificationSettings,
                            now: Date, limit: Int = maxPending) -> [PlannedNotification] {
        guard settings.isEnabled else { return [] }
        let format = HielosFormat(calendar: schedule.calendar)
        let lead = TimeInterval(max(0, settings.leadMinutes) * 60)

        var result: [PlannedNotification] = []
        for area in schedule.areas where settings.areaIds.contains(area.id) {
            for opening in schedule.intervals(for: area) {
                let fireDate = opening.start.addingTimeInterval(-lead)
                guard fireDate > now else { continue }
                let title: String
                let body: String
                // Uhrzeit zuerst; Cubito bekommt höchstens einen Nachsatz.
                if lead == 0 {
                    title = "Eis gude! \(area.name) ist offen."
                    body = "Eislauf bis \(format.time(opening.end)) Uhr."
                } else {
                    title = "\(area.name) öffnet in \(format.duration(from: fireDate, to: opening.start))"
                    body = "Eislauf von \(format.time(opening.start)) bis \(format.time(opening.end)) Uhr. Kufen schnüren!"
                }
                result.append(PlannedNotification(
                    id: "open-\(area.id)-\(Int(opening.start.timeIntervalSince1970))",
                    opening: opening, fireDate: fireDate, title: title, body: body))
            }
        }
        result.sort { ($0.fireDate, $0.id) < ($1.fireDate, $1.id) }
        return Array(result.prefix(limit))
    }
}
