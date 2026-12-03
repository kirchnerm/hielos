import HielosKit
import SwiftUI
import UIKit

/// Einstellungen für lokale Hinweise („Außenfläche öffnet in 30 Min.“) und Vorschau.
struct HintsView: View {
    @Environment(ScheduleStore.self) private var store
    @Environment(NotificationManager.self) private var notifications
    @Environment(\.openURL) private var openURL

    var body: some View {
        Group {
            if let schedule = store.schedule {
                form(schedule)
            } else {
                NoScheduleView()
            }
        }
        .task { await notifications.refreshAuthorization() }
    }

    private func form(_ schedule: Schedule) -> some View {
        @Bindable var notifications = notifications
        let format = HielosFormat(calendar: schedule.calendar)
        let now = Date.now
        let isEnabled = notifications.settings.isEnabled

        return Screen {
            HStack(alignment: .center, spacing: 4) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Cubito sagt\nBescheid.")
                        .font(.brand(.largeTitle))
                        .accessibilityAddTraits(.isHeader)
                    Text("Eine Mitteilung, bevor eine Fläche aufmacht.")
                        .font(.brand(.callout))
                        .foregroundStyle(Brand.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Cubito(mood: .soon)
                    .frame(width: 156, height: 156)
                    .padding(.trailing, -10)
            }
            .padding(.leading, 6)
            .padding(.top, 4)

            if notifications.isDenied && isEnabled {
                VStack(alignment: .leading, spacing: 10) {
                    Label("Mitteilungen sind für „Eis gude!“ in den iOS-Einstellungen ausgeschaltet.",
                          systemImage: "bell.slash.fill")
                        .font(.brand(.callout, .bold))
                    Button("Einstellungen öffnen") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                    .font(.brand(.callout, .heavy))
                    .foregroundStyle(Brand.onPick)
                    .padding(.horizontal, 20)
                    .frame(minHeight: 44)
                    .background(Brand.pick, in: Capsule())
                    .buttonStyle(.plain)
                }
                .card()
                .padding(.top, 14)
            }

            SectionTitle("Melden, wenn öffnet")
            Rows(data: schedule.areas) { area in
                Toggle(isOn: binding(for: area)) {
                    HStack(spacing: 12) {
                        AreaGlyph(areaId: area.id)
                            .frame(width: 40, height: 30)
                        Text(area.name)
                            .font(.brand(.headline, .heavy))
                    }
                }
                .tint(Brand.flutlicht)
                .frame(minHeight: 56)
            }
            .card(padding: EdgeInsets(top: 0, leading: 14, bottom: 0, trailing: 14))

            SectionTitle("Wie lange vorher?")
            SegmentPicker(options: NotificationSettings.leadOptions,
                          selection: $notifications.settings.leadMinutes,
                          well: Brand.card, label: leadText)
                .disabled(!isEnabled)
                .opacity(isEnabled ? 1 : 0.5)

            if isEnabled {
                SectionTitle("Als Nächstes")
                Group {
                    if notifications.planned.isEmpty {
                        Text("Im aktuellen Plan keine weiteren Öffnungen.")
                            .font(.brand(.callout, .bold))
                            .foregroundStyle(Brand.inkSoft)
                            .padding(.vertical, 1)
                    } else {
                        Rows(data: notifications.planned.prefix(5)) { item in
                            HStack(spacing: 12) {
                                IconBadge(systemName: "bell.fill")
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(item.title)
                                        .font(.brand(.callout, .heavy))
                                    Text("\(format.day(item.fireDate, relativeTo: now).capitalizedFirst) \(format.moment(item.fireDate, relativeTo: item.fireDate)) Uhr")
                                        .font(.brand(.footnote))
                                        .monospacedDigit()
                                        .foregroundStyle(Brand.inkSoft)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 11)
                            .accessibilityElement(children: .combine)
                        }
                        .padding(.vertical, -10)
                    }
                }
                .card()
            }

            Text("Hinweise beruhen auf dem zuletzt geladenen Plan. Die App lädt ihn beim Öffnen und im Hintergrund neu – wann genau, entscheidet iOS. Kurzfristige Änderungen der Halle können deshalb fehlen.")
                .font(.brand(.caption))
                .foregroundStyle(Brand.inkSoft)
                .padding(.horizontal, 6)
                .padding(.top, 16)
        }
    }

    private func binding(for area: Area) -> Binding<Bool> {
        Binding {
            notifications.settings.areaIds.contains(area.id)
        } set: { on in
            if on {
                notifications.settings.areaIds.insert(area.id)
                Task { await notifications.requestAuthorizationIfNeeded() }
            } else {
                notifications.settings.areaIds.remove(area.id)
            }
        }
    }

    /// Die Überschrift fragt „Wie lange vorher?“ – die Knöpfe antworten kurz.
    private func leadText(_ minutes: Int) -> String {
        switch minutes {
        case 0: "bei Öffnung"
        case 60: "1 Std."
        default: "\(minutes) Min."
        }
    }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
