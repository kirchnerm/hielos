import Foundation

/// Die Uhrzeit, nach der die Ansichten rechnen.
/// Im DEBUG-Build für Screenshots verschiebbar: `-debugNow 2026-12-03T22:40:00+01:00`.
/// Hinweise und Widgets rechnen immer mit der echten Zeit.
enum AppClock {
    static func now(_ real: Date = .now) -> Date {
        real.addingTimeInterval(offset)
    }

    private static let offset: TimeInterval = {
        #if DEBUG
        if let text = UserDefaults.standard.string(forKey: "debugNow"),
           let date = ISO8601DateFormatter().date(from: text) {
            // Auf die volle Minute bezogen – die Ansichten ticken im Minutentakt.
            let minute = (Date.now.timeIntervalSinceReferenceDate / 60).rounded(.down) * 60
            return date.timeIntervalSinceReferenceDate - minute
        }
        #endif
        return 0
    }()
}
