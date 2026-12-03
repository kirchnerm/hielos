import Foundation
import Testing
@testable import HielosKit

/// Fixture: veröffentlichter Plan vom 03.12.2026 (Wochen 30.11.–27.12.2026).
private let schedule: Schedule = {
    let url = Bundle.module.url(forResource: "schedule", withExtension: "json")!
    return try! Schedule(data: Data(contentsOf: url))
}()

private let fmt = HielosFormat(calendar: schedule.calendar)

/// Texte mit geschützten Leerzeichen lesbar vergleichen.
private func plain(_ s: String) -> String { s.replacingOccurrences(of: "\u{00A0}", with: " ") }

/// "2026-12-04 16:50" in Berliner Zeit.
private func t(_ s: String) -> Date {
    let p = s.split(whereSeparator: { "- :".contains($0) }).map { Int($0)! }
    return schedule.calendar.date(from: DateComponents(
        year: p[0], month: p[1], day: p[2], hour: p[3], minute: p[4]))!
}

private func area(_ id: String) -> Area { schedule.areas.first { $0.id == id }! }

@Suite struct Parsing {
    @Test func basics() {
        #expect(schedule.areas.map(\.id) == ["grosse-halle", "kleine-halle", "aussenring", "aussenflaeche"])
        #expect(schedule.days.count == 28)
        #expect(fmt.date(schedule.firstDay!) == "Mo. 30.11.")
        #expect(fmt.date(schedule.lastDay!) == "So. 27.12.")
        #expect(schedule.calendar.timeZone.identifier == "Europe/Berlin")
    }

    @Test func newerVersionIsReported() {
        let json = #"{"version": 2, "something": "else"}"#
        #expect(throws: ScheduleError.unsupportedVersion(2)) { try Schedule(data: Data(json.utf8)) }
    }

    @Test func brokenIntervalIsRejected() {
        let json = #"""
        {"version": 1, "generated": "2026-12-03T17:00:00+01:00", "timezone": "Europe/Berlin",
         "areas": [{"id": "a", "name": "A"}], "days": {"2026-12-04": {"a": [["17:00", "09:00"]]}}}
        """#
        #expect(throws: ScheduleError.self) { try Schedule(data: Data(json.utf8)) }
    }
}

@Suite struct Queries {
    @Test func nowOnGameDay() {
        // Fr 04.12., 16:50
        let s = schedule.status(at: t("2026-12-04 16:50"))
        #expect(s.map(\.state) == [
            .open(until: t("2026-12-04 17:00")),
            .closed(opensAt: t("2026-12-04 18:15")),
            .open(until: t("2026-12-04 22:30")),
            .closed(opensAt: t("2026-12-04 17:00")),
        ])
    }

    @Test func nextThirtyMinutes() {
        let c = schedule.changes(after: t("2026-12-04 16:50"), within: 30 * 60)
        #expect(c.map { "\($0.area.id) \($0.kind) \(fmt.time($0.date))" } == [
            "grosse-halle closes 17:00",
            "aussenflaeche opens 17:00",
        ])
    }

    @Test func endIsExclusive() {
        #expect(schedule.state(of: area("aussenring"), at: t("2026-12-04 22:30"))
                == .closed(opensAt: t("2026-12-05 10:00")))
    }

    @Test func closedDayPointsToNextDay() {
        #expect(schedule.state(of: area("grosse-halle"), at: t("2026-12-09 12:00"))
                == .closed(opensAt: t("2026-12-10 09:00")))
    }

    @Test func outsideCoverageIsUnknown() {
        #expect(schedule.state(of: area("grosse-halle"), at: t("2027-01-05 12:00")) == .unknown)
        #expect(schedule.state(of: area("grosse-halle"), at: t("2026-11-29 12:00")) == .unknown)
    }

    @Test func dayPlan() {
        let iv = schedule.intervals(for: area("kleine-halle"), onDayOf: t("2026-12-04 00:00"))
        #expect(iv.map { "\(fmt.time($0.start))-\(fmt.time($0.end))" } == ["09:00-15:45", "18:15-22:30"])
    }
}

@Suite struct Texts {
    let now = t("2026-12-04 16:50")

    @Test func details() {
        #expect(plain(fmt.detail(.open(until: t("2026-12-04 17:00")), at: now)) == "noch 10 Min. · bis 17:00")
        #expect(plain(fmt.detail(.closed(opensAt: t("2026-12-04 18:15")), at: now)) == "öffnet um 18:15 · in 1 Std. 25 Min.")
        #expect(plain(fmt.detail(.closed(opensAt: t("2026-12-05 09:00")), at: now)) == "öffnet morgen um 09:00")
        #expect(plain(fmt.detail(.closed(opensAt: t("2026-12-07 09:00")), at: now)) == "öffnet Mo. 07.12. um 09:00")
        #expect(plain(fmt.detail(.closed(opensAt: nil), at: now)) == "keine weitere Öffnung im Plan")
    }

    @Test func durations() {
        #expect(plain(fmt.duration(from: now, to: now.addingTimeInterval(59))) == "1 Min.")
        #expect(plain(fmt.duration(from: now, to: now.addingTimeInterval(3600))) == "1 Std.")
        #expect(plain(fmt.duration(from: now, to: now.addingTimeInterval(2 * 3600 + 15 * 60))) == "2 Std. 15 Min.")
    }

    @Test func changeText() {
        let c = schedule.changes(after: now, within: 1800)[1]
        #expect(plain(fmt.change(c, at: now)) == "Außenfläche öffnet um 17:00 (in 10 Min.)")
    }
}
