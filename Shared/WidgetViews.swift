import HielosKit
import SwiftUI
import WidgetKit

/// Inhalt eines Widget-Eintrags. Liegt in `Shared/`, damit die App (DEBUG) Vorschaubilder rendern kann.
struct HielosEntry: TimelineEntry, Sendable {
    let date: Date
    let schedule: Schedule?
}

struct HielosWidgetView: View {
    @Environment(\.widgetFamily) private var environmentFamily
    let entry: HielosEntry
    /// Nur für Vorschaubilder; im Widget gilt die Größe aus der Umgebung.
    var familyOverride: WidgetFamily?

    private var family: WidgetFamily { familyOverride ?? environmentFamily }

    var body: some View {
        Group {
            if let schedule = entry.schedule, schedule.covers(entry.date) {
                switch family {
                case .accessoryRectangular:
                    LockScreenView(schedule: schedule, now: entry.date)
                case .systemMedium:
                    MediumView(schedule: schedule, now: entry.date)
                default:
                    SmallView(schedule: schedule, now: entry.date)
                }
            } else {
                NoPlanView(family: family, hasSchedule: entry.schedule != nil)
            }
        }
        .fontDesign(.rounded)
        .containerBackground(for: .widget) { Self.background(for: family) }
    }

    /// Klein: Karte wie in der App. Mittel: Nachtblau, die Bühne für Cubito. Sperrbildschirm: nichts.
    static func background(for family: WidgetFamily) -> Color {
        switch family {
        case .systemMedium: Brand.nacht
        case .accessoryRectangular: .clear
        default: Brand.card
        }
    }
}

/// Klein: alle Flächen mit „bis 22:00“ / „ab 17:45“.
private struct SmallView: View {
    let schedule: Schedule
    let now: Date

    var body: some View {
        let format = HielosFormat(calendar: schedule.calendar)
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .center) {
                Image("Wordmark")
                    .resizable()
                    .scaledToFit()
                    .frame(height: 18)
                    .accessibilityLabel("Eis gude!")
                Spacer()
                Text(format.time(now))
                    .font(.brand(.caption2, .bold))
                    .foregroundStyle(Brand.inkSoft)
            }
            VStack(spacing: 7) {
                ForEach(schedule.status(at: now, openFirst: true)) { status in
                    let mood = status.state.mood(at: now)
                    HStack(spacing: 5) {
                        StatusDot(mood: mood, size: 7)
                        Text(status.area.name)
                            .fontWeight(.heavy)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Spacer(minLength: 0)
                        Text(format.short(status.state, at: now))
                            .fontWeight(.bold)
                            .foregroundStyle(mood == .open ? Brand.openText : mood == .lastRound ? Brand.closingText : Brand.inkSoft)
                            .lineLimit(1)
                            .fixedSize()
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .font(.brand(.caption2))
            .monospacedDigit()
        }
        .foregroundStyle(Brand.ink)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

/// Mittel: Cubito, sein Gruß, alle Flächen und die nächste Änderung.
private struct MediumView: View {
    let schedule: Schedule
    let now: Date

    var body: some View {
        let format = HielosFormat(calendar: schedule.calendar)
        let status = schedule.status(at: now, openFirst: true)
        let mood = Mood.overall(status, at: now)
        let next = schedule.changes(after: now, within: 12 * 3600).first
        HStack(alignment: .center, spacing: 8) {
            Cubito(mood: mood)
                .frame(width: 112, height: 112)
                .padding(.leading, -8)
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text(format.greeting(mood))
                        .font(.brand(.title3))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundStyle(mood == .open || mood == .lastRound ? Brand.flutlicht : Brand.onNight)
                    Spacer(minLength: 4)
                    Text(format.time(now))
                        .font(.brand(.caption2, .bold))
                        .foregroundStyle(Brand.onNightSoft)
                }
                VStack(spacing: 4) {
                    ForEach(status) { status in
                        let mood = status.state.mood(at: now)
                        HStack(spacing: 6) {
                            StatusDot(mood: mood)
                            Text(status.area.name)
                                .fontWeight(.heavy)
                                .lineLimit(1)
                            Spacer(minLength: 2)
                            Text(format.short(status.state, at: now))
                                .fontWeight(status.state.isOpen ? .heavy : .bold)
                                .foregroundStyle(mood == .open ? Brand.eisgruen : mood == .lastRound ? Brand.flutlicht : Brand.onNightSoft)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .font(.brand(.caption))
                .monospacedDigit()
                if let next {
                    Text(format.change(next, at: now))
                        .font(.brand(.caption2, .bold))
                        .foregroundStyle(Brand.onNightSoft)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
        }
        .foregroundStyle(Brand.onNight)
        .environment(\.colorScheme, .dark)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Sperrbildschirm: was offen ist, und was als Nächstes öffnet. Einfarbig, ohne Cubito.
private struct LockScreenView: View {
    let schedule: Schedule
    let now: Date

    var body: some View {
        let format = HielosFormat(calendar: schedule.calendar)
        let status = schedule.status(at: now)
        let open = status.filter { $0.state.isOpen }
        let nextOpening = schedule.changes(after: now, within: 24 * 3600).first { $0.kind == .opens }
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 6) {
                // Der gekippte Würfel aus der Wortmarke.
                RoundedRectangle(cornerRadius: 2.5)
                    .frame(width: 9, height: 9)
                    .rotationEffect(.degrees(-12))
                    .accessibilityHidden(true)
                Text(open.isEmpty ? "Alles zu" : "\(open.count) von \(status.count) offen")
            }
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

/// Kein Plan geladen oder für heute keiner online.
private struct NoPlanView: View {
    let family: WidgetFamily
    let hasSchedule: Bool

    var body: some View {
        let text = hasSchedule ? "Für heute ist noch kein Plan online." : "Noch kein Plan geladen – App öffnen."
        switch family {
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Text("Kein Plan").font(.headline)
                Text(text).font(.caption)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .systemMedium:
            HStack(spacing: 8) {
                Cubito(mood: .unknown)
                    .frame(width: 112, height: 112)
                    .padding(.leading, -8)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Kein Plan.")
                        .font(.brand(.title3))
                    Text(text)
                        .font(.brand(.caption, .bold))
                        .foregroundStyle(Brand.onNightSoft)
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(Brand.onNight)
        default:
            VStack(alignment: .leading, spacing: 6) {
                Image("Wordmark")
                    .resizable()
                    .scaledToFit()
                    .frame(height: 18)
                    .accessibilityLabel("Eis gude!")
                Text("Kein Plan.")
                    .font(.brand(.headline, .heavy))
                Text(text)
                    .font(.brand(.caption))
                    .foregroundStyle(Brand.inkSoft)
            }
            .foregroundStyle(Brand.ink)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}
