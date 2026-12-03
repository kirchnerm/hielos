import Foundation

/// Deutsche Texte für Zeiten, Dauern und Zustände – immer in der Zeitzone der Halle.
public struct HielosFormat: Sendable {
    public let calendar: Calendar

    public init(calendar: Calendar) {
        self.calendar = calendar
    }

    private static let weekdays = ["So.", "Mo.", "Di.", "Mi.", "Do.", "Fr.", "Sa."]

    /// „17:15“
    public func time(_ date: Date) -> String {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }

    /// „Fr., 04.12.“
    public func date(_ date: Date) -> String {
        let c = calendar.dateComponents([.weekday, .day, .month], from: date)
        return String(format: "%@ %02d.%02d.", Self.weekdays[(c.weekday ?? 1) - 1], c.day ?? 0, c.month ?? 0)
    }

    /// „heute“, „morgen“ oder „Fr., 04.12.“
    public func day(_ date: Date, relativeTo now: Date) -> String {
        let d0 = calendar.startOfDay(for: now)
        let d1 = calendar.startOfDay(for: date)
        switch calendar.dateComponents([.day], from: d0, to: d1).day {
        case 0: return "heute"
        case 1: return "morgen"
        default: return self.date(date)
        }
    }

    /// „um 17:15“ (gleicher Tag) bzw. „morgen um 09:00“ / „Fr., 04.12. um 09:00“
    public func moment(_ date: Date, relativeTo now: Date) -> String {
        if calendar.isDate(date, inSameDayAs: now) { return "um \(time(date))" }
        return "\(day(date, relativeTo: now)) um \(time(date))"
    }

    /// „2 Std. 15 Min.“, „45 Min.“, „1 Std.“ – angefangene Minuten zählen voll.
    /// Mit geschützten Leerzeichen, damit die Angabe nicht umbricht.
    public func duration(from start: Date, to end: Date) -> String {
        let minutes = max(0, Int((end.timeIntervalSince(start) / 60).rounded(.up)))
        let h = minutes / 60, m = minutes % 60
        switch (h, m) {
        case (0, _): return "\(m)\u{00A0}Min."
        case (_, 0): return "\(h)\u{00A0}Std."
        default: return "\(h)\u{00A0}Std.\u{00A0}\(m)\u{00A0}Min."
        }
    }

    /// „Heute“, „Morgen · Fr. 04.12.“ oder „Mo. 07.12.“ – Überschrift über einem Tagesplan.
    public func dayTitle(_ date: Date, relativeTo now: Date) -> String {
        switch day(date, relativeTo: now) {
        case "heute": "Heute"
        case "morgen": "Morgen · \(self.date(date))"
        case let other: other
        }
    }

    /// Kurzwort für die Statuspille.
    public func pill(_ mood: Mood) -> String {
        switch mood {
        case .open: "Offen"
        case .lastRound: "Letzte Runde"
        case .soon: "Gleich"
        case .closed: "Zu"
        case .unknown: "Kein Plan"
        }
    }

    /// Cubitos Gruß in der Kopfzeile.
    public func greeting(_ mood: Mood) -> String {
        switch mood {
        case .open: "Eis gude!"
        case .lastRound: "Letzte Runde!"
        case .soon: "Gleich geht’s los."
        case .closed: "Alles zu."
        case .unknown: "Kein Plan."
        }
    }

    /// Ein Satz zur Lage: „2 von 4 Flächen sind offen.“ bzw. wann es weitergeht.
    public func summary(_ status: [AreaStatus], at now: Date) -> String {
        let open = status.filter { $0.state.isOpen }.count
        switch open {
        case status.count where open > 1:
            return "Alle \(open) Flächen sind offen."
        case 1 where status.count == 1:
            return "Die Fläche ist offen."
        case 1:
            return "1 von \(status.count) Flächen ist offen."
        case 2...:
            return "\(open) von \(status.count) Flächen sind offen."
        default:
            break
        }
        guard status.contains(where: { $0.state != .unknown }) else {
            return "Die Halle hat für diesen Tag noch nichts veröffentlicht."
        }
        let next = status.compactMap { status -> Date? in
            if case .closed(let opensAt?) = status.state { return opensAt }
            return nil
        }.min()
        guard let next else { return "Keine weitere Öffnung im Plan." }
        if calendar.isDate(next, inSameDayAs: now) { return "Ab \(time(next)) geht’s weiter." }
        let day = self.day(next, relativeTo: now)
        return "\(day.prefix(1).uppercased())\(day.dropFirst()) ab \(time(next)) geht’s weiter."
    }

    /// Erklärung zum Zustand, z. B. „noch 2 Std. 15 Min. · bis 17:00“.
    public func detail(_ state: AreaState, at now: Date) -> String {
        switch state {
        case .open(let until):
            return "noch \(duration(from: now, to: until)) · bis \(time(until))"
        case .closed(let opensAt?) where calendar.isDate(opensAt, inSameDayAs: now):
            return "öffnet um \(time(opensAt)) · in \(duration(from: now, to: opensAt))"
        case .closed(let opensAt?):
            return "öffnet \(moment(opensAt, relativeTo: now))"
        case .closed(nil):
            return "keine weitere Öffnung im Plan"
        case .unknown:
            return "für diesen Tag ist noch kein Plan online"
        }
    }

    /// Kurzform für Widgets: „bis 22:00“, „ab 17:45“, „morgen“, „Fr.“, „zu“, „–“.
    public func short(_ state: AreaState, at now: Date) -> String {
        switch state {
        case .open(let until):
            return "bis \(time(until))"
        case .closed(let opensAt?) where calendar.isDate(opensAt, inSameDayAs: now):
            return "ab \(time(opensAt))"
        case .closed(let opensAt?):
            let d = day(opensAt, relativeTo: now)
            return d == "morgen" ? d : String(d.prefix(3))
        case .closed(nil):
            return "zu"
        case .unknown:
            return "–"
        }
    }

    /// „Außenfläche öffnet um 17:15“
    public func changeTitle(_ change: Change) -> String {
        let verb = change.kind == .opens ? "öffnet" : "schließt"
        return "\(change.area.name) \(verb) um \(time(change.date))"
    }

    /// „in 20 Min.“
    public func changeCountdown(_ change: Change, at now: Date) -> String {
        "in \(duration(from: now, to: change.date))"
    }

    /// „Außenfläche öffnet um 17:15 (in 20 Min.)“
    public func change(_ change: Change, at now: Date) -> String {
        "\(changeTitle(change)) (\(changeCountdown(change, at: now)))"
    }
}
