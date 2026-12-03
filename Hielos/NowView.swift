import HielosKit
import SwiftUI

/// „Was ist jetzt offen, wie lange noch, was passiert in der nächsten halben Stunde?“
struct NowView: View {
    @Environment(ScheduleStore.self) private var store

    var body: some View {
        NavigationStack {
            Group {
                if let schedule = store.schedule {
                    TimelineView(.everyMinute) { context in
                        content(schedule, now: context.date)
                    }
                } else {
                    NoScheduleView()
                }
            }
            .navigationTitle("Jetzt")
        }
    }

    private func content(_ schedule: Schedule, now: Date) -> some View {
        let format = HielosFormat(calendar: schedule.calendar)
        let changes = schedule.changes(after: now, within: 30 * 60)
        return List {
            Section {
                ForEach(schedule.status(at: now, openFirst: true)) { status in
                    AreaRow(status: status, now: now, format: format)
                }
            } header: {
                Text("\(format.date(now)), \(format.time(now)) Uhr")
            }

            Section("Nächste 30 Minuten") {
                if changes.isEmpty {
                    Text("Keine Änderungen")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(changes) { change in
                        Label(format.change(change, at: now),
                              systemImage: change.kind == .opens ? "arrow.up.circle.fill" : "arrow.down.circle")
                            .foregroundStyle(change.kind == .opens ? Color.green : Color.primary)
                    }
                }
            }

            Section("Heute") {
                ForEach(schedule.areas) { area in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(area.name).font(.subheadline)
                        DayBar(intervals: schedule.intervals(for: area, onDayOf: now),
                               day: now, calendar: schedule.calendar, marker: now)
                    }
                }
                HourScale()
            }

            Section {
                SourceFooter(schedule: schedule, now: now)
            }
        }
        .refreshable { await store.refresh() }
    }
}
