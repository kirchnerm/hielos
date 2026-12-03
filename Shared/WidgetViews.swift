import HielosKit
import SwiftUI
import WidgetKit

/// Inhalt eines Widget-Eintrags. Liegt in `Shared/`, damit die App (DEBUG) Vorschaubilder rendern kann.
struct HielosEntry: TimelineEntry, Sendable {
    let date: Date
    let schedule: Schedule?
}

struct HielosWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: HielosEntry
    /// Nur für Vorschaubilder; im Widget gilt die Größe aus der Umgebung.
    var familyOverride: WidgetFamily?

    var body: some View {
        Group {
            if let schedule = entry.schedule, schedule.covers(entry.date) {
                switch familyOverride ?? family {
                case .accessoryRectangular:
                    LockScreenView(schedule: schedule, now: entry.date)
                case .systemMedium:
                    MediumView(schedule: schedule, now: entry.date)
                default:
                    SmallView(schedule: schedule, now: entry.date)
                }
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Label("Hielos", systemImage: "snowflake").font(.headline)
                    Text(entry.schedule == nil ? "Noch kein Plan geladen – App öffnen."
                                               : "Für heute ist noch kein Plan online.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .containerBackground(.background, for: .widget)
    }
}

private func dotColor(_ state: AreaState) -> Color {
    switch state {
    case .open: .green
    case .closed: .gray.opacity(0.5)
    case .unknown: .orange
    }
}

private struct Header: View {
    let format: HielosFormat
    let now: Date

    var body: some View {
        HStack {
            Label("Eis", systemImage: "snowflake")
                .font(.caption.weight(.bold))
                .foregroundStyle(Color.accentColor)
            Spacer()
            Text(format.time(now))
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }
}

/// Klein: alle Flächen mit „bis 22:00“ / „ab 17:45“.
private struct SmallView: View {
    let schedule: Schedule
    let now: Date

    var body: some View {
        let format = HielosFormat(calendar: schedule.calendar)
        VStack(alignment: .leading, spacing: 5) {
            Header(format: format, now: now)
            ForEach(schedule.status(at: now, openFirst: true)) { status in
                HStack(spacing: 5) {
                    Circle().fill(dotColor(status.state)).frame(width: 7, height: 7)
                    Text(status.area.name)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: 2)
                    Text(format.short(status.state, at: now))
                        .foregroundStyle(status.state.isOpen ? .primary : .secondary)
                        .monospacedDigit()
                }
                .font(.caption2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

/// Mittel: Restzeit bzw. nächste Öffnung, darunter die nächste Änderung.
private struct MediumView: View {
    let schedule: Schedule
    let now: Date

    var body: some View {
        let format = HielosFormat(calendar: schedule.calendar)
        let next = schedule.changes(after: now, within: 12 * 3600).first
        VStack(alignment: .leading, spacing: 4) {
            Header(format: format, now: now)
            ForEach(schedule.status(at: now, openFirst: true)) { status in
                HStack(spacing: 6) {
                    Circle().fill(dotColor(status.state)).frame(width: 7, height: 7)
                    Text(status.area.name)
                        .frame(width: 92, alignment: .leading)
                    Text(format.detail(status.state, at: now))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .font(.caption)
            }
            if let next {
                Text(format.change(next, at: now))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

/// Sperrbildschirm: was offen ist, und was als Nächstes öffnet.
private struct LockScreenView: View {
    let schedule: Schedule
    let now: Date

    var body: some View {
        let format = HielosFormat(calendar: schedule.calendar)
        let status = schedule.status(at: now)
        let open = status.filter { $0.state.isOpen }
        let nextOpening = schedule.changes(after: now, within: 24 * 3600).first { $0.kind == .opens }
        VStack(alignment: .leading, spacing: 1) {
            Label(open.isEmpty ? "Alles zu" : "\(open.count) von \(status.count) offen",
                  systemImage: "snowflake")
                .font(.headline)
            if !open.isEmpty {
                Text(open.map { shortName($0.area) }.joined(separator: ", "))
                    .lineLimit(1)
            }
            if let nextOpening {
                Text("\(shortName(nextOpening.area)) \(format.moment(nextOpening.date, relativeTo: now).replacingOccurrences(of: "um ", with: "ab "))")
                    .lineLimit(1)
            }
        }
        .font(.caption)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func shortName(_ area: Area) -> String {
        switch area.id {
        case "grosse-halle": "Gr. Halle"
        case "kleine-halle": "Kl. Halle"
        case "aussenring": "Ring"
        case "aussenflaeche": "Außenfl."
        default: area.name
        }
    }
}
