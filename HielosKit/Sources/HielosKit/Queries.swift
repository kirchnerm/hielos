import Foundation

/// Zustand einer Fläche zu einem Zeitpunkt.
public enum AreaState: Hashable, Sendable {
    /// Offen bis `until`.
    case open(until: Date)
    /// Geschlossen; nächste Öffnung laut Plan (nil = keine mehr im Plan).
    case closed(opensAt: Date?)
    /// Für diesen Tag liegt kein Plan vor.
    case unknown

    public var isOpen: Bool {
        if case .open = self { return true }
        return false
    }
}

public struct AreaStatus: Identifiable, Hashable, Sendable {
    public let area: Area
    public let state: AreaState
    public var id: String { area.id }
}

/// Eine Fläche öffnet oder schließt.
public struct Change: Identifiable, Hashable, Sendable {
    public enum Kind: Hashable, Sendable { case opens, closes }

    public let area: Area
    public let kind: Kind
    public let date: Date
    public var id: String { "\(area.id)-\(kind)-\(date.timeIntervalSinceReferenceDate)" }
}

extension Schedule {
    public var firstDay: Date? { days.first }
    public var lastDay: Date? { days.last }

    /// Liegt für den Tag von `date` ein Plan vor?
    public func covers(_ date: Date) -> Bool {
        days.contains { calendar.isDate($0, inSameDayAs: date) }
    }

    public func intervals(for area: Area) -> [OpenInterval] {
        intervalsByArea[area.id] ?? []
    }

    public func intervals(for area: Area, onDayOf date: Date) -> [OpenInterval] {
        intervals(for: area).filter { calendar.isDate($0.start, inSameDayAs: date) }
    }

    public func state(of area: Area, at date: Date) -> AreaState {
        guard covers(date) else { return .unknown }
        let all = intervals(for: area)
        if let current = all.first(where: { $0.contains(date) }) {
            return .open(until: current.end)
        }
        return .closed(opensAt: all.first(where: { $0.start > date })?.start)
    }

    /// Zustand aller Flächen zu einem Zeitpunkt („Was ist jetzt / um 19 Uhr offen?“).
    /// Mit `openFirst` stehen offene Flächen oben, die als nächste schließende zuerst;
    /// danach die geschlossenen, die als nächste öffnende zuerst. Bei Gleichstand gilt die Reihenfolge des Plans.
    public func status(at date: Date, openFirst: Bool = false) -> [AreaStatus] {
        let all = areas.map { AreaStatus(area: $0, state: state(of: $0, at: date)) }
        guard openFirst else { return all }
        func key(_ state: AreaState) -> (Int, Date) {
            switch state {
            case .open(let until): (0, until)
            case .closed(let opensAt?): (1, opensAt)
            case .closed(nil): (2, .distantFuture)
            case .unknown: (3, .distantFuture)
            }
        }
        // Stabil sortieren: Index als letzte Stufe.
        return all.enumerated()
            .sorted { (key($0.element.state).0, key($0.element.state).1, $0.offset)
                    < (key($1.element.state).0, key($1.element.state).1, $1.offset) }
            .map(\.element)
    }

    /// Öffnungen und Schließungen im Zeitraum `(date, date + duration]`, zeitlich sortiert.
    public func changes(after date: Date, within duration: TimeInterval) -> [Change] {
        let end = date.addingTimeInterval(duration)
        let order = Dictionary(uniqueKeysWithValues: areas.enumerated().map { ($1.id, $0) })
        var result: [Change] = []
        for area in areas {
            for iv in intervals(for: area) {
                if iv.start > date && iv.start <= end {
                    result.append(Change(area: area, kind: .opens, date: iv.start))
                }
                if iv.end > date && iv.end <= end {
                    result.append(Change(area: area, kind: .closes, date: iv.end))
                }
            }
        }
        return result.sorted {
            ($0.date, order[$0.area.id] ?? 0) < ($1.date, order[$1.area.id] ?? 0)
        }
    }
}
