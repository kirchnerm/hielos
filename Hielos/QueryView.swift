import HielosKit
import SwiftUI

/// „Was ist heute/morgen/am … um … Uhr offen?“
struct QueryView: View {
    @Environment(ScheduleStore.self) private var store

    enum DayChoice: Hashable { case today, tomorrow, other }

    @State private var dayChoice = DayChoice.today
    @State private var otherDay = Date.now
    @State private var time = Date.now

    var body: some View {
        NavigationStack {
            Group {
                if let schedule = store.schedule {
                    content(schedule)
                } else {
                    NoScheduleView()
                }
            }
            .navigationTitle("Abfrage")
        }
    }

    private func content(_ schedule: Schedule) -> some View {
        let cal = schedule.calendar
        let format = HielosFormat(calendar: cal)
        let now = Date.now
        let moment = combine(day: selectedDay(now: now, calendar: cal), time: time, calendar: cal)

        return List {
            Section {
                Picker("Tag", selection: $dayChoice) {
                    Text("Heute").tag(DayChoice.today)
                    Text("Morgen").tag(DayChoice.tomorrow)
                    Text("Datum").tag(DayChoice.other)
                }
                .pickerStyle(.segmented)

                if dayChoice == .other {
                    DatePicker("Datum", selection: $otherDay,
                               in: dateRange(schedule), displayedComponents: .date)
                }
                DatePicker("Uhrzeit", selection: $time, displayedComponents: .hourAndMinute)
            }
            .environment(\.timeZone, cal.timeZone)

            Section {
                ForEach(schedule.status(at: moment, openFirst: true)) { status in
                    AreaRow(status: status, now: moment, format: format)
                }
            } header: {
                Text("\(format.date(moment)), \(format.time(moment)) Uhr")
            }

            if schedule.covers(moment) {
                Section("Tagesplan") {
                    ForEach(schedule.areas) { area in
                        let intervals = schedule.intervals(for: area, onDayOf: moment)
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(area.name).font(.subheadline)
                                Spacer()
                                Text(intervals.isEmpty ? "geschlossen"
                                     : intervals.map { "\(format.time($0.start))–\(format.time($0.end))" }
                                        .joined(separator: ", "))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            DayBar(intervals: intervals, day: moment, calendar: cal, marker: moment)
                        }
                    }
                    HourScale()
                }
            }

            Section {
                SourceFooter(schedule: schedule, now: now)
            }
        }
        .refreshable { await store.refresh() }
    }

    private func selectedDay(now: Date, calendar: Calendar) -> Date {
        switch dayChoice {
        case .today: now
        case .tomorrow: calendar.date(byAdding: .day, value: 1, to: now) ?? now
        case .other: otherDay
        }
    }

    /// Datum von `day` + Uhrzeit von `time`, in der Zeitzone der Halle.
    private func combine(day: Date, time: Date, calendar: Calendar) -> Date {
        let t = calendar.dateComponents([.hour, .minute], from: time)
        return calendar.date(bySettingHour: t.hour ?? 0, minute: t.minute ?? 0, second: 0, of: day) ?? day
    }

    private func dateRange(_ schedule: Schedule) -> ClosedRange<Date> {
        guard let first = schedule.firstDay, let last = schedule.lastDay else { return Date.now...Date.now }
        let end = schedule.calendar.date(byAdding: DateComponents(day: 1, second: -1), to: last) ?? last
        return min(first, Date.now)...max(end, Date.now)
    }
}
