import HielosKit
import SwiftUI

extension Color {
    /// Blau aus den Wochenplänen der Halle (#10509A).
    static let ice = Color(red: 0x10 / 255, green: 0x50 / 255, blue: 0x9A / 255)
}

/// Eine Fläche mit Zustand: Punkt, Name, Erklärung, „Offen“/„Geschlossen“.
struct AreaRow: View {
    let status: AreaStatus
    let now: Date
    let format: HielosFormat

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Circle()
                .fill(color)
                .frame(width: 10, height: 10)
                .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
            VStack(alignment: .leading, spacing: 2) {
                Text(status.area.name).font(.headline)
                Text(format.detail(status.state, at: now))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(format.headline(status.state))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(color)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private var color: Color {
        switch status.state {
        case .open: .green
        case .closed: .secondary
        case .unknown: .orange
        }
    }
}

/// Tagesbalken 7–23 Uhr wie auf dem Wochenplan, optional mit Markierung der gewählten Uhrzeit.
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
                RoundedRectangle(cornerRadius: 3).fill(Color.secondary.opacity(0.15))
                ForEach(intervals, id: \.start) { iv in
                    let x0 = fraction(iv.start) * w, x1 = fraction(iv.end) * w
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color.ice)
                        .frame(width: max(2, x1 - x0))
                        .offset(x: x0)
                }
                if let marker {
                    Rectangle()
                        .fill(Color.red)
                        .frame(width: 2)
                        .offset(x: fraction(marker) * w - 1)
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
        .font(.caption2)
        .foregroundStyle(.secondary)
    }
}

/// Stand der Daten, Fehler, Hinweis auf die Quelle.
struct SourceFooter: View {
    @Environment(ScheduleStore.self) private var store
    let schedule: Schedule
    let now: Date

    var body: some View {
        let format = HielosFormat(calendar: schedule.calendar)
        VStack(alignment: .leading, spacing: 6) {
            if let error = store.lastError {
                Label(error, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
            }
            Text("Plan ausgelesen \(format.day(schedule.generated, relativeTo: now)) \(format.moment(schedule.generated, relativeTo: schedule.generated)) Uhr")
            if let first = schedule.firstDay, let last = schedule.lastDay {
                Text("Verfügbar: \(format.date(first)) – \(format.date(last))")
            }
            Text("Inoffiziell, ohne Gewähr. Quelle: [eissporthalle-ffm.de](https://www.eissporthalle-ffm.de/de/eislaufen)")
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
    }
}

/// Anzeige, solange noch kein Plan da ist.
struct NoScheduleView: View {
    @Environment(ScheduleStore.self) private var store

    var body: some View {
        if store.isLoading {
            ProgressView("Lade Plan …")
        } else {
            ContentUnavailableView {
                Label("Kein Plan", systemImage: "wifi.slash")
            } description: {
                Text(store.lastError ?? "Noch kein Plan geladen.")
            } actions: {
                Button("Erneut versuchen") { Task { await store.refresh() } }
                    .buttonStyle(.borderedProminent)
            }
        }
    }
}
