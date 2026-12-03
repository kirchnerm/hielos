import Foundation
import Testing
@testable import HielosKit

private let schedule: Schedule = {
    let url = Bundle.module.url(forResource: "schedule", withExtension: "json")!
    return try! Schedule(data: Data(contentsOf: url))
}()

private let fmt = HielosFormat(calendar: schedule.calendar)

private func t(_ s: String) -> Date {
    let p = s.split(whereSeparator: { "- :".contains($0) }).map { Int($0)! }
    return schedule.calendar.date(from: DateComponents(
        year: p[0], month: p[1], day: p[2], hour: p[3], minute: p[4]))!
}

private func plain(_ s: String) -> String { s.replacingOccurrences(of: "\u{00A0}", with: " ") }

@Suite struct Planner {
    @Test func disabledPlansNothing() {
        #expect(NotificationPlanner.plan(schedule, settings: .init(), now: t("2026-12-04 08:00")).isEmpty)
    }

    @Test func thirtyMinutesBefore() {
        // Fr 04.12.: Außenfläche 09:00–12:45 und 17:00–22:30
        let p = NotificationPlanner.plan(
            schedule, settings: .init(areaIds: ["aussenflaeche"], leadMinutes: 30),
            now: t("2026-12-04 08:00"))
        #expect(p.prefix(2).map { fmt.time($0.fireDate) } == ["08:30", "16:30"])
        #expect(plain(p[1].title) == "Außenfläche öffnet in 30 Min.")
        #expect(p[1].body == "Öffentlicher Eislauf von 17:00 bis 22:30 Uhr.")
        #expect(p.allSatisfy { $0.area.id == "aussenflaeche" })
    }

    @Test func atOpening() {
        let p = NotificationPlanner.plan(
            schedule, settings: .init(areaIds: ["kleine-halle"], leadMinutes: 0),
            now: t("2026-12-04 12:00"))
        #expect(fmt.time(p[0].fireDate) == "18:15")
        #expect(p[0].title == "Kleine Halle ist jetzt offen")
        #expect(p[0].body == "Öffentlicher Eislauf bis 22:30 Uhr.")
    }

    @Test func passedReminderIsSkipped() {
        // 16:45: Hinweis für 17:00 (30 Min. vorher = 16:30) ist vorbei -> nächster ist am Samstag
        let p = NotificationPlanner.plan(
            schedule, settings: .init(areaIds: ["aussenflaeche"], leadMinutes: 30),
            now: t("2026-12-04 16:45"))
        #expect(p[0].opening.start == t("2026-12-05 10:00"))
    }

    @Test func sortedAcrossAreasAndLimited() {
        let all = Set(schedule.areas.map(\.id))
        let p = NotificationPlanner.plan(
            schedule, settings: .init(areaIds: all, leadMinutes: 15), now: t("2026-11-30 00:00"))
        #expect(p.count == NotificationPlanner.maxPending)
        #expect(p.map(\.fireDate) == p.map(\.fireDate).sorted())
        #expect(Set(p.map(\.id)).count == p.count)
    }

    @Test func idsAreStable() {
        let s = NotificationSettings(areaIds: ["grosse-halle"], leadMinutes: 30)
        let a = NotificationPlanner.plan(schedule, settings: s, now: t("2026-12-04 08:00"))
        let b = NotificationPlanner.plan(schedule, settings: s, now: t("2026-12-04 08:05"))
        #expect(a.map(\.id) == b.map(\.id))
    }

    @Test func settingsRoundTrip() throws {
        let s = NotificationSettings(areaIds: ["aussenring"], leadMinutes: 60)
        let decoded = try JSONDecoder().decode(NotificationSettings.self, from: JSONEncoder().encode(s))
        #expect(decoded == s)
    }
}
