import HielosKit
import SwiftUI

/// Tagesplan aller Flächen als Balken von 7 bis 23 Uhr, wie auf dem Wochenplan der Halle.
struct DayPlan: View {
    let schedule: Schedule
    let day: Date
    /// Rote Markierung (jetzt bzw. die gewählte Uhrzeit); nil = keine.
    var marker: Date?
    /// Zeiten als Text neben dem Namen.
    var showsTimes = false

    var body: some View {
        let format = HielosFormat(calendar: schedule.calendar)
        VStack(alignment: .leading, spacing: 12) {
            ForEach(schedule.areas) { area in
                let intervals = schedule.intervals(for: area, onDayOf: day)
                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(area.name)
                            .font(.brand(.footnote, .heavy))
                        if showsTimes {
                            Spacer(minLength: 0)
                            Text(intervals.isEmpty ? "geschlossen"
                                 : intervals.map { "\(format.time($0.start))–\(format.time($0.end))" }
                                    .joined(separator: ", "))
                                .font(.brand(.caption, .bold))
                                .monospacedDigit()
                                .foregroundStyle(Brand.inkSoft)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                    }
                    DayBar(intervals: intervals, day: day, calendar: schedule.calendar, marker: marker)
                }
                .accessibilityElement(children: .combine)
            }
            HourScale()
                .padding(.top, -4)
        }
    }
}

/// Ein Tagesbalken; offene Zeiten in Planblau, optional mit roter Markierung.
struct DayBar: View {
    let intervals: [OpenInterval]
    let day: Date
    let calendar: Calendar
    var marker: Date?

    static let firstHour = 7.0, lastHour = 23.0

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(Brand.track)
                ForEach(intervals, id: \.start) { iv in
                    let x0 = fraction(iv.start) * w, x1 = fraction(iv.end) * w
                    Capsule()
                        .fill(Brand.segment)
                        .frame(width: max(4, x1 - x0))
                        .offset(x: x0)
                }
                if let marker, calendar.isDate(marker, inSameDayAs: day) {
                    Capsule()
                        .fill(Brand.schalrot)
                        .frame(width: 3, height: geo.size.height + 8)
                        .offset(x: fraction(marker) * w - 1.5)
                }
            }
        }
        .frame(height: 14)
        .accessibilityHidden(true)
    }

    private func fraction(_ date: Date) -> CGFloat {
        let hours = date.timeIntervalSince(calendar.startOfDay(for: day)) / 3600
        return CGFloat(min(max((hours - Self.firstHour) / (Self.lastHour - Self.firstHour), 0), 1))
    }
}

/// Beschriftung unter den Tagesbalken.
struct HourScale: View {
    var body: some View {
        HStack {
            ForEach([7, 11, 15, 19, 23], id: \.self) { h in
                Text("\(h)")
                if h != 23 { Spacer() }
            }
        }
        .font(.brand(.caption2, .bold))
        .monospacedDigit()
        .foregroundStyle(Brand.inkSoft)
        .accessibilityHidden(true)
    }
}
