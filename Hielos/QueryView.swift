import HielosKit
import SwiftUI

/// „Was ist heute/morgen/am … um … Uhr offen?“
struct QueryView: View {
    @Environment(ScheduleStore.self) private var store

    enum DayChoice: Hashable { case today, tomorrow, other }

    @State private var dayChoice = DayChoice.today
    @State private var otherDay = AppClock.now()
    @State private var time = AppClock.now()
    @ScaledMetric(relativeTo: .largeTitle) private var titleSize: CGFloat = 34

    var body: some View {
        if let schedule = store.schedule {
            content(schedule)
        } else {
            NoScheduleView()
        }
    }

    private func content(_ schedule: Schedule) -> some View {
        let cal = schedule.calendar
        let format = HielosFormat(calendar: cal)
        let now = AppClock.now()
        let moment = combine(day: selectedDay(now: now, calendar: cal), time: time, calendar: cal)
        let status = schedule.status(at: moment, openFirst: true)
        let mood = Mood.overall(status, at: moment)

        return Screen {
            // Eine Zeile, solange sie passt – dafür darf die Schrift etwas kleiner werden
            // (34 → 32 → 30 pt, je nach Breite). Bei sehr großer Schrift zwei Zeilen.
            ViewThatFits(in: .horizontal) {
                title("Wann willst du aufs Eis?", scale: 1)
                title("Wann willst du aufs Eis?", scale: 0.94)
                title("Wann willst du aufs Eis?", scale: 0.88)
                title("Wann willst du\naufs Eis?", scale: 1)
            }
            .padding(.horizontal, 6)
            .padding(.top, 12)
            .accessibilityAddTraits(.isHeader)

            VStack(spacing: 6) {
                SegmentPicker(options: [DayChoice.today, .tomorrow, .other], selection: $dayChoice) { choice in
                    switch choice {
                    case .today: "Heute"
                    case .tomorrow: "Morgen"
                    case .other: "Datum"
                    }
                }
                Group {
                    if dayChoice == .other {
                        DatePicker("Datum", selection: $otherDay,
                                   in: dateRange(schedule, now: now), displayedComponents: .date)
                    }
                    DatePicker("Uhrzeit", selection: $time, displayedComponents: .hourAndMinute)
                }
                .font(.brand(.callout, .bold))
                .frame(minHeight: 44)
                .padding(.leading, 10)
                .padding(.trailing, 4)
            }
            .environment(\.timeZone, cal.timeZone)
            .card(padding: EdgeInsets(top: 10, leading: 10, bottom: 8, trailing: 10))
            .padding(.top, 16)

            HeroCard(dateLine: "\(format.date(moment)) · \(format.time(moment)) Uhr",
                     mood: mood,
                     greeting: format.greeting(mood),
                     summary: format.summary(status, at: moment),
                     cubitoSize: 136)
                .padding(.top, 4)

            // Für einen Tag ohne Plan sagt die Kopfkarte alles.
            if schedule.covers(moment) {
                VStack(spacing: 10) {
                    ForEach(status) { status in
                        AreaCard(status: status, now: moment, format: format)
                    }
                }
                .padding(.top, 14)

                SectionTitle("Tagesplan")
                DayPlan(schedule: schedule, day: moment, marker: moment, showsTimes: true)
                    .card(padding: EdgeInsets(top: 16, leading: 16, bottom: 14, trailing: 16))
            }

            SourceFooter(schedule: schedule, now: now)
        }
        .refreshable { await store.refresh() }
    }

    private func title(_ text: String, scale: CGFloat) -> some View {
        Text(text)
            .font(.system(size: titleSize * scale, weight: .semibold, design: .rounded))
            .lineLimit(text.contains("\n") ? 2 : 1)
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

    private func dateRange(_ schedule: Schedule, now: Date) -> ClosedRange<Date> {
        guard let first = schedule.firstDay, let last = schedule.lastDay else { return now...now }
        let end = schedule.calendar.date(byAdding: DateComponents(day: 1, second: -1), to: last) ?? last
        return min(first, now)...max(end, now)
    }
}
