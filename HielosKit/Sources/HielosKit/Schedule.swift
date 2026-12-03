import Foundation

/// Eine Eisfläche, z. B. „Große Halle“.
public struct Area: Identifiable, Hashable, Sendable, Codable {
    public let id: String
    public let name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}

/// Ein Zeitraum, in dem eine Fläche für den öffentlichen Eislauf offen ist: `[start, end)`.
public struct OpenInterval: Hashable, Sendable {
    public let area: Area
    public let start: Date
    public let end: Date

    public func contains(_ date: Date) -> Bool { start <= date && date < end }
}

public enum ScheduleError: Error, Equatable, LocalizedError {
    case unsupportedVersion(Int)
    case invalid(String)
    case http(Int)

    public var errorDescription: String? {
        switch self {
        case .unsupportedVersion(let v):
            "Das Datenformat (Version \(v)) ist neuer als diese App – bitte App aktualisieren."
        case .invalid(let what):
            "Die Plan-Daten sind fehlerhaft (\(what))."
        case .http(let code):
            "Der Plan konnte nicht geladen werden (HTTP \(code))."
        }
    }
}

/// Der veröffentlichte Plan (`schedule.json`, Schema-Version 1), mit Zeiten als `Date`.
public struct Schedule: Sendable {
    public static let supportedVersion = 1

    /// Zeitpunkt, zu dem der Plan zuletzt ausgelesen wurde.
    public let generated: Date
    /// Kalender in der Zeitzone der Halle (Europe/Berlin), für alle Tages- und Uhrzeitberechnungen.
    public let calendar: Calendar
    public let areas: [Area]
    /// Tagesanfänge aller Tage, für die ein Plan vorliegt (sortiert).
    public let days: [Date]
    let intervalsByArea: [String: [OpenInterval]]

    private struct Raw: Decodable {
        let version: Int
        let generated: String
        let timezone: String
        let areas: [Area]
        let days: [String: [String: [[String]]]]
    }

    public init(data: Data) throws {
        let raw: Raw
        do {
            raw = try JSONDecoder().decode(Raw.self, from: data)
        } catch {
            // Version zuerst prüfen: ein neueres Format soll als solches gemeldet werden.
            if let v = try? JSONDecoder().decode(VersionOnly.self, from: data).version,
               v != Self.supportedVersion {
                throw ScheduleError.unsupportedVersion(v)
            }
            throw ScheduleError.invalid("JSON nicht lesbar")
        }
        guard raw.version == Self.supportedVersion else {
            throw ScheduleError.unsupportedVersion(raw.version)
        }
        guard let tz = TimeZone(identifier: raw.timezone) else {
            throw ScheduleError.invalid("Zeitzone \(raw.timezone)")
        }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        cal.locale = Locale(identifier: "de_DE")

        guard let generated = ISO8601DateFormatter().date(from: raw.generated) else {
            throw ScheduleError.invalid("Zeitstempel \(raw.generated)")
        }

        var areasById: [String: Area] = [:]
        for area in raw.areas { areasById[area.id] = area }

        var days: [Date] = []
        var byArea: [String: [OpenInterval]] = [:]
        for (dayString, perArea) in raw.days {
            let ymd = dayString.split(separator: "-").compactMap { Int($0) }
            guard ymd.count == 3,
                  let dayStart = cal.date(from: DateComponents(year: ymd[0], month: ymd[1], day: ymd[2]))
            else { throw ScheduleError.invalid("Datum \(dayString)") }
            days.append(dayStart)

            for (areaId, pairs) in perArea {
                guard let area = areasById[areaId] else { continue } // unbekannte Fläche: ignorieren
                for pair in pairs {
                    guard pair.count == 2,
                          let start = Self.time(pair[0], on: ymd, calendar: cal),
                          let end = Self.time(pair[1], on: ymd, calendar: cal),
                          start < end
                    else { throw ScheduleError.invalid("Zeitraum \(pair) am \(dayString)") }
                    byArea[areaId, default: []].append(OpenInterval(area: area, start: start, end: end))
                }
            }
        }

        self.generated = generated
        self.calendar = cal
        self.areas = raw.areas
        self.days = days.sorted()
        self.intervalsByArea = byArea.mapValues { $0.sorted { $0.start < $1.start } }
    }

    private struct VersionOnly: Decodable { let version: Int }

    private static func time(_ hhmm: String, on ymd: [Int], calendar: Calendar) -> Date? {
        let parts = hhmm.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2, (0...24).contains(parts[0]), (0..<60).contains(parts[1]) else { return nil }
        return calendar.date(from: DateComponents(
            year: ymd[0], month: ymd[1], day: ymd[2], hour: parts[0], minute: parts[1]))
    }
}
