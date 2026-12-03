import Foundation

/// Stimmung einer Fläche oder der ganzen Halle – steuert Cubito, Kopfzeile und Statuspille.
public enum Mood: Hashable, Sendable {
    /// Offen, und das noch eine Weile.
    case open
    /// Offen, schließt aber innerhalb von `window`.
    case lastRound
    /// Geschlossen, öffnet aber innerhalb von `window`.
    case soon
    case closed
    /// Für diesen Tag liegt kein Plan vor.
    case unknown

    /// So nah an Schluss bzw. Öffnung gilt „letzte Runde“ bzw. „gleich“.
    public static let window: TimeInterval = 30 * 60

    /// Stimmung der ganzen Halle: Sobald irgendwo länger offen ist, zählt das;
    /// sonst gewinnt, was dem Eislaufen am nächsten ist.
    public static func overall(_ moods: [Mood]) -> Mood {
        for mood in [Mood.open, .lastRound, .soon, .closed] where moods.contains(mood) {
            return mood
        }
        return .unknown
    }

    public static func overall(_ status: [AreaStatus], at now: Date) -> Mood {
        overall(status.map { $0.state.mood(at: now) })
    }
}

extension AreaState {
    public func mood(at now: Date, window: TimeInterval = Mood.window) -> Mood {
        switch self {
        case .open(let until):
            until.timeIntervalSince(now) <= window ? .lastRound : .open
        case .closed(let opensAt?) where opensAt.timeIntervalSince(now) <= window:
            .soon
        case .closed:
            .closed
        case .unknown:
            .unknown
        }
    }
}

extension Schedule {
    public func mood(at now: Date) -> Mood {
        Mood.overall(status(at: now), at: now)
    }

    /// Tag, dessen Plan „Jetzt“ zeigt: heute, solange heute noch etwas offen ist oder öffnet –
    /// danach der nächste Tag, sofern für ihn ein Plan vorliegt.
    public func planDay(at now: Date) -> Date {
        let today = calendar.startOfDay(for: now)
        let stillToday = areas.contains { area in
            intervals(for: area, onDayOf: now).contains { $0.end > now }
        }
        guard !stillToday,
              let next = calendar.date(byAdding: .day, value: 1, to: today),
              covers(next)
        else { return today }
        return next
    }
}
