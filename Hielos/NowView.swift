import HielosKit
import SwiftUI

/// „Was ist jetzt offen, wie lange noch, was passiert in der nächsten halben Stunde?“
struct NowView: View {
    @Environment(ScheduleStore.self) private var store

    var body: some View {
        if let schedule = store.schedule {
            TimelineView(.everyMinute) { context in
                content(schedule, now: AppClock.now(context.date))
            }
        } else {
            NoScheduleView()
        }
    }

    private func content(_ schedule: Schedule, now: Date) -> some View {
        let format = HielosFormat(calendar: schedule.calendar)
        let status = schedule.status(at: now, openFirst: true)
        let mood = Mood.overall(status, at: now)
        let changes = schedule.changes(after: now, within: Mood.window)
        // Ist heute nichts mehr offen, hilft der Plan von morgen mehr.
        let day = schedule.planDay(at: now)

        return Screen {
            HeroCard(dateLine: "\(format.date(now)) · \(format.time(now)) Uhr",
                     mood: mood,
                     greeting: format.greeting(mood),
                     summary: format.summary(status, at: now))
                .padding(.top, 8)

            // Tag ohne Plan: Die Kopfkarte sagt alles – vier gleiche Karten darunter wären nur Lärm.
            if mood != .unknown {
                VStack(spacing: 10) {
                    ForEach(status) { status in
                        AreaCard(status: status, now: now, format: format)
                    }
                }
                .padding(.top, 14)

                SectionTitle("Nächste 30 Minuten")
                Group {
                    if changes.isEmpty {
                        Text("Bleibt alles, wie es ist.")
                            .font(.brand(.callout, .bold))
                            .foregroundStyle(Brand.inkSoft)
                            .padding(.vertical, 1)
                    } else {
                        Rows(data: changes) { change in
                            ChangeRow(change: change, now: now, format: format)
                        }
                        .padding(.vertical, -10)
                    }
                }
                .card()
            }

            if schedule.covers(day) {
                SectionTitle(format.dayTitle(day, relativeTo: now))
                DayPlan(schedule: schedule, day: day, marker: now)
                    .card(padding: EdgeInsets(top: 18, leading: 16, bottom: 14, trailing: 16))
            }

            SourceFooter(schedule: schedule, now: now)
        }
        .refreshable { await store.refresh() }
    }
}
