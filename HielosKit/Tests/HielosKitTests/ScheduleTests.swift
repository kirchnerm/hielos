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

    @Test func openFirst() {
        // Fr 04.12., 16:50: offen Große Halle (bis 17:00) und Außenring (bis 22:30);
        // zu Außenfläche (ab 17:00) und Kleine Halle (ab 18:15)
        let s = schedule.status(at: t("2026-12-04 16:50"), openFirst: true)
        #expect(s.map(\.area.id) == ["grosse-halle", "aussenring", "aussenflaeche", "kleine-halle"])
        // 19:00: Kleine Halle, Außenring, Außenfläche offen; Große Halle (Spiel) zu
        let e = schedule.status(at: t("2026-12-04 19:00"), openFirst: true)
        #expect(e.map(\.area.id) == ["kleine-halle", "aussenring", "aussenflaeche", "grosse-halle"])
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
        #expect(fmt.changeTitle(c) == "Außenfläche öffnet um 17:00")
        #expect(plain(fmt.changeCountdown(c, at: now)) == "in 10 Min.")
    }
}

@Suite struct Widget {
    let now = t("2026-12-04 16:52")

    @Test func shortTexts() {
        #expect(schedule.status(at: now).map { fmt.short($0.state, at: now) }
                == ["bis 17:00", "ab 18:15", "bis 22:30", "ab 17:00"])
        #expect(fmt.short(.closed(opensAt: t("2026-12-05 09:00")), at: now) == "morgen")
        #expect(fmt.short(.closed(opensAt: t("2026-12-07 09:00")), at: now) == "Mo.")
        #expect(fmt.short(.closed(opensAt: nil), at: now) == "zu")
        #expect(fmt.short(.unknown, at: now) == "–")
    }

    @Test func timelineDates() {
        let d = WidgetTimeline.dates(for: schedule, from: now, horizon: 30 * 60, step: 5 * 60)
        #expect(d.map(fmt.time) == ["16:52", "16:55", "17:00", "17:05", "17:10", "17:15", "17:20"])
        // 18:15 (Kleine Halle) liegt außerhalb von 30 Min. -> nicht enthalten; 17:00 nur einmal
        let long = WidgetTimeline.dates(for: schedule, from: t("2026-12-04 18:12"), horizon: 600, step: 3600)
        #expect(long.map(fmt.time) == ["18:12", "18:15"])
    }
}

@Suite struct Moods {
    @Test func perArea() {
        let now = t("2026-12-04 16:30")
        #expect(AreaState.open(until: t("2026-12-04 17:00")).mood(at: now) == .lastRound)
        #expect(AreaState.open(until: t("2026-12-04 17:01")).mood(at: now) == .open)
        #expect(AreaState.closed(opensAt: t("2026-12-04 17:00")).mood(at: now) == .soon)
        #expect(AreaState.closed(opensAt: t("2026-12-04 17:01")).mood(at: now) == .closed)
        #expect(AreaState.closed(opensAt: nil).mood(at: now) == .closed)
        #expect(AreaState.unknown.mood(at: now) == .unknown)
    }

    @Test func wholeRink() {
        // Do 03.12.: Große Halle 17:45–22:00, Kleine Halle 21:45–22:30, Außenring 09:00–22:00, Außenfläche 11:00–17:45
        #expect(schedule.mood(at: t("2026-12-03 17:15")) == .open)       // Außenring noch lange offen
        #expect(schedule.mood(at: t("2026-12-03 21:40")) == .lastRound)  // alles Offene schließt um 22:00
        #expect(schedule.mood(at: t("2026-12-03 22:40")) == .closed)
        #expect(schedule.mood(at: t("2026-12-04 08:40")) == .soon)       // um 09:00 geht es los
        #expect(schedule.mood(at: t("2027-01-05 12:00")) == .unknown)
    }

    @Test func greetingsAndPills() {
        #expect(fmt.greeting(.open) == "Eis gude!")
        #expect(fmt.greeting(.soon) == "Gleich geht’s los.")
        #expect(fmt.greeting(.closed) == "Alles zu.")
        #expect(fmt.pill(.lastRound) == "Letzte Runde")
        #expect(fmt.pill(.closed) == "Zu")
    }

    @Test func summaries() {
        func summary(_ s: String) -> String { fmt.summary(schedule.status(at: t(s)), at: t(s)) }
        #expect(summary("2026-12-03 17:15") == "2 von 4 Flächen sind offen.")
        #expect(summary("2026-12-03 22:10") == "1 von 4 Flächen ist offen.")
        #expect(summary("2026-12-04 11:30") == "Alle 4 Flächen sind offen.")
        #expect(summary("2026-12-04 08:40") == "Ab 09:00 geht’s weiter.")
        #expect(summary("2026-12-03 22:40") == "Morgen ab 09:00 geht’s weiter.")
        // Mi 09.12. ist ganz zu: am Dienstagabend geht es erst übermorgen weiter
        #expect(summary("2026-12-08 23:00") == "Do. 10.12. ab 09:00 geht’s weiter.")
        #expect(summary("2026-12-27 23:30") == "Keine weitere Öffnung im Plan.")
        #expect(summary("2027-01-05 12:00") == "Die Halle hat für diesen Tag noch nichts veröffentlicht.")
    }

    @Test func planDaySwitchesToTomorrowOnceTodayIsOver() {
        #expect(schedule.planDay(at: t("2026-12-03 17:15")) == t("2026-12-03 00:00"))
        #expect(schedule.planDay(at: t("2026-12-03 22:40")) == t("2026-12-04 00:00"))
        #expect(schedule.planDay(at: t("2026-12-04 06:00")) == t("2026-12-04 00:00"))
        // ganz geschlossener Tag: der Plan von morgen hilft mehr
        #expect(schedule.planDay(at: t("2026-12-09 12:00")) == t("2026-12-10 00:00"))
        // letzter Tag im Plan: es gibt kein Morgen
        #expect(schedule.planDay(at: t("2026-12-27 23:30")) == t("2026-12-27 00:00"))
    }

    @Test func dayTitles() {
        let now = t("2026-12-03 22:40")
        #expect(fmt.dayTitle(now, relativeTo: now) == "Heute")
        #expect(fmt.dayTitle(t("2026-12-04 00:00"), relativeTo: now) == "Morgen · Fr. 04.12.")
        #expect(fmt.dayTitle(t("2026-12-07 00:00"), relativeTo: now) == "Mo. 07.12.")
    }
}
