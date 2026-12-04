import HielosKit
import SwiftUI

/// Rahmen jedes Tabs: Grund in Eis bzw. Nachtblau, Inhalt scrollt als eine Spalte von Karten.
struct Screen<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                content
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 28)
        }
        .defaultScrollAnchor(Self.startsAtBottom ? .bottom : .top)
        .background(Brand.ground.ignoresSafeArea())
        .foregroundStyle(Brand.ink)
    }

    /// Für Screenshots im Simulator: `-startAtBottom YES` zeigt gleich das Ende der Seite.
    private static var startsAtBottom: Bool {
        #if DEBUG
        UserDefaults.standard.bool(forKey: "startAtBottom")
        #else
        false
        #endif
    }
}

extension View {
    /// Weiße (bzw. dunkelblaue) Karte mit der Rundung einer Bande.
    func card(padding: EdgeInsets = EdgeInsets(top: 14, leading: 14, bottom: 14, trailing: 14)) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Brand.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

/// Überschrift über einer Karte.
struct SectionTitle: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.brand(.footnote, .heavy))
            .textCase(.uppercase)
            .tracking(1.2)
            .foregroundStyle(Brand.inkSoft)
            .padding(.horizontal, 6)
            .padding(.top, 24)
            .padding(.bottom, 8)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Kopfkarte: Datum, Cubitos Gruß, ein Satz zur Lage – und Cubito selbst, der oben herausschaut.
struct HeroCard: View {
    let dateLine: String
    let mood: Mood
    let greeting: String
    let summary: String
    var cubitoSize: CGFloat = 164

    @ScaledMetric(relativeTo: .largeTitle) private var greetingSize: CGFloat = 40
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // Bei sehr großer Schrift steht der Text unter einem kleineren Cubito statt daneben.
        let stacked = typeSize.isAccessibilitySize
        let size = stacked ? min(cubitoSize, 112) : cubitoSize
        VStack(alignment: .leading, spacing: 6) {
            Text(dateLine)
                .font(.brand(.subheadline, .heavy))
                .monospacedDigit()
                .lineLimit(stacked ? 2 : 1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(Brand.onNightSoft)
            // Kurze Grüße („Eis gude!“) bleiben in einer Zeile und werden auf schmalen Geräten
            // lieber etwas kleiner; lange („Gleich geht’s los.“) dürfen umbrechen.
            Text(greeting)
                .font(.system(size: greetingSize, weight: .semibold, design: .rounded))
                .lineLimit(greeting.count > 10 ? 2 : 1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(mood == .open || mood == .lastRound ? Brand.flutlicht : Brand.onNight)
            Text(summary)
                .font(.brand(.body, .bold))
                .foregroundStyle(Brand.onNight)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.trailing, stacked ? 0 : size - 28)
        .padding(.top, stacked ? size * 0.6 : 0)
        .padding(EdgeInsets(top: 22, leading: 22, bottom: 40, trailing: 22))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(Brand.hero)
                .overlay(alignment: .bottom) {
                    SkateTraces()
                        .stroke(Brand.trace, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .frame(height: 34)
                }
                .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        }
        .overlay(alignment: .topTrailing) {
            Cubito(mood: mood)
                .frame(width: size, height: size)
                .offset(x: 4, y: -size * 0.26)
        }
        .padding(.top, size * 0.26)
        .accessibilityElement(children: .combine)
    }
}

/// Zwei Kufenspuren nebeneinander: dünn, rund, nie gerade.
struct SkateTraces: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let swing = rect.height * 0.4
        for shift in [0.0, 9.0] {
            let y = rect.minY + rect.height * 0.42 + shift
            path.move(to: CGPoint(x: rect.minX + 16, y: y))
            path.addCurve(to: CGPoint(x: rect.maxX - 16, y: y - swing * 0.5),
                          control1: CGPoint(x: rect.minX + rect.width * 0.32, y: y - swing),
                          control2: CGPoint(x: rect.minX + rect.width * 0.6, y: y + swing))
        }
        return path
    }
}

/// Eine Fläche als Karte: Zeichen, Name, Erklärung, Statuspille.
struct AreaCard: View {
    let status: AreaStatus
    let now: Date
    let format: HielosFormat

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let mood = status.state.mood(at: now)
        let pill = StatusPill(mood: mood, text: format.pill(mood))
        HStack(spacing: 12) {
            AreaGlyph(areaId: status.area.id, mood: mood)
                .frame(width: 44, height: 33)
            if typeSize.isAccessibilitySize {
                // Sehr große Schrift: die Pille rutscht unter den Text.
                VStack(alignment: .leading, spacing: 8) {
                    texts
                    pill
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                texts.frame(maxWidth: .infinity, alignment: .leading)
                pill
            }
        }
        .card(padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14))
        .accessibilityElement(children: .combine)
    }

    private var texts: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(status.area.name)
                .font(.brand(.headline, .heavy))
            // Passt die Erklärung nicht in eine Zeile, bricht sie am Trennpunkt um.
            let detail = format.detail(status.state, at: now)
            ViewThatFits(in: .horizontal) {
                Text(detail).lineLimit(1)
                Text(detail.replacingOccurrences(of: " · ", with: "\n"))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.brand(.footnote))
            .foregroundStyle(Brand.inkSoft)
        }
    }
}

/// „Offen“, „Letzte Runde“, „Gleich“, „Zu“, „Kein Plan“ – grün ist offen, gelb macht gleich zu.
struct StatusPill: View {
    let mood: Mood
    let text: String

    var body: some View {
        Text(text)
            .font(.brand(.footnote, .heavy))
            .foregroundStyle(foreground)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(background, in: Capsule())
            .overlay {
                if mood == .soon {
                    Capsule().strokeBorder(Brand.segment, lineWidth: 2)
                }
            }
            .fixedSize()
    }

    private var foreground: Color {
        switch mood {
        case .open, .lastRound: Brand.nacht
        case .soon: Brand.segment
        case .closed, .unknown: Brand.inkSoft
        }
    }

    private var background: Color {
        switch mood {
        case .open: Brand.eisgruen
        case .lastRound: Brand.flutlicht
        case .soon: .clear
        case .closed, .unknown: Brand.well
        }
    }
}

/// Zeile für „Nächste 30 Minuten“: Pfeil, was passiert, darunter in wie vielen Minuten.
struct ChangeRow: View {
    let change: Change
    let now: Date
    let format: HielosFormat

    var body: some View {
        let opens = change.kind == .opens
        HStack(spacing: 12) {
            IconBadge(systemName: opens ? "arrow.up" : "arrow.down", lit: opens, color: Brand.eisgruen)
            VStack(alignment: .leading, spacing: 1) {
                Text(format.changeTitle(change))
                    .font(.brand(.callout, .heavy))
                Text(format.changeCountdown(change, at: now))
                    .font(.brand(.footnote))
                    .foregroundStyle(Brand.inkSoft)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 11)
        .accessibilityElement(children: .combine)
    }
}

/// Rundes Zeichen vor einer Zeile; farbig hinterlegt, wenn es leuchten soll (Öffnung: grün).
struct IconBadge: View {
    let systemName: String
    var lit = true
    var color = Brand.flutlicht

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 13, weight: .heavy))
            .foregroundStyle(lit ? Brand.nacht : Brand.inkSoft)
            .frame(width: 30, height: 30)
            .background(lit ? color : Brand.well, in: Circle())
            .accessibilityHidden(true)
    }
}

/// Zeilen einer Karte untereinander, mit Trennlinien dazwischen.
struct Rows<Data: RandomAccessCollection, Row: View>: View where Data.Element: Identifiable {
    let data: Data
    @ViewBuilder var row: (Data.Element) -> Row

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(data.enumerated()), id: \.element.id) { index, element in
                if index > 0 {
                    Rectangle().fill(Brand.line).frame(height: 2)
                }
                row(element)
            }
        }
    }
}

/// Auswahl als Reihe von Knöpfen in einer Mulde.
struct SegmentPicker<Value: Hashable>: View {
    let options: [Value]
    @Binding var selection: Value
    var well = Brand.well
    let label: (Value) -> String

    var body: some View {
        // Nebeneinander, solange alle Beschriftungen ungekürzt passen – sonst untereinander.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 4) { buttons }
            VStack(spacing: 4) { buttons }
        }
        .padding(4)
        .background(well, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var buttons: some View {
        ForEach(options, id: \.self) { option in
            let selected = option == selection
            Button {
                selection = option
            } label: {
                Text(label(option))
                    .font(.brand(.subheadline, .heavy))
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 10)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .foregroundStyle(selected ? Brand.onPick : Brand.ink)
                    .background(selected ? Brand.pick : .clear,
                                in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(selected ? .isSelected : [])
        }
    }
}

/// Stand der Daten, Fehler, Hinweis auf die Quelle.
struct SourceFooter: View {
    @Environment(ScheduleStore.self) private var store
    let schedule: Schedule
    let now: Date

    var body: some View {
        let format = HielosFormat(calendar: schedule.calendar)
        VStack(alignment: .leading, spacing: 4) {
            if let error = store.lastError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(Brand.ink)
            }
            Text("Plan ausgelesen \(format.day(schedule.generated, relativeTo: now)) \(format.moment(schedule.generated, relativeTo: schedule.generated)) Uhr")
            if let first = schedule.firstDay, let last = schedule.lastDay {
                Text("Verfügbar: \(format.date(first)) – \(format.date(last))")
            }
            Text("Inoffiziell, ohne Gewähr. Quelle: [eissporthalle-ffm.de](https://www.eissporthalle-ffm.de/de/eislaufen)")
        }
        .font(.brand(.caption))
        .foregroundStyle(Brand.inkSoft)
        .tint(Brand.segment)
        .padding(.horizontal, 6)
        .padding(.top, 16)
    }
}

/// Anzeige, solange noch gar kein Plan da ist: Cubito hat keinen.
struct NoScheduleView: View {
    @Environment(ScheduleStore.self) private var store

    var body: some View {
        VStack(spacing: 10) {
            Cubito(mood: .unknown)
                .frame(width: 208, height: 208)
            if store.isLoading {
                ProgressView("Lade Plan …")
                    .font(.brand(.body, .bold))
            } else {
                Text("Kein Plan.")
                    .font(.brand(.largeTitle))
                Text(store.lastError ?? "Kein Netz, kein Plan.")
                    .font(.brand(.callout))
                    .foregroundStyle(Brand.inkSoft)
                    .multilineTextAlignment(.center)
                Button("Nochmal schauen") {
                    Task { await store.refresh() }
                }
                .font(.brand(.callout, .heavy))
                .foregroundStyle(Brand.onPick)
                .padding(.horizontal, 26)
                .frame(minHeight: 48)
                .background(Brand.pick, in: Capsule())
                .buttonStyle(.plain)
                .padding(.top, 14)
            }
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Brand.ground.ignoresSafeArea())
        .foregroundStyle(Brand.ink)
    }
}
