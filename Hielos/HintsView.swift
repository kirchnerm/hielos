import HielosKit
import SwiftUI
import UIKit

/// Einstellungen für lokale Hinweise („Außenfläche öffnet in 30 Min.“) und Vorschau.
struct HintsView: View {
    @Environment(ScheduleStore.self) private var store
    @Environment(NotificationManager.self) private var notifications
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            Group {
                if let schedule = store.schedule {
                    form(schedule)
                } else {
                    NoScheduleView()
                }
            }
            .navigationTitle("Hinweise")
            .task { await notifications.refreshAuthorization() }
        }
    }

    private func form(_ schedule: Schedule) -> some View {
        @Bindable var notifications = notifications
        let format = HielosFormat(calendar: schedule.calendar)
        let now = Date.now

        return Form {
            if notifications.isDenied && notifications.settings.isEnabled {
                Section {
                    Label("Mitteilungen sind für Hielos in den iOS-Einstellungen ausgeschaltet.",
                          systemImage: "bell.slash")
                    Button("Einstellungen öffnen") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                }
            }

            Section {
                ForEach(schedule.areas) { area in
                    Toggle(area.name, isOn: binding(for: area))
                }
            } header: {
                Text("Melden, wenn öffnet")
            }

            Section {
                Picker("Zeitpunkt", selection: $notifications.settings.leadMinutes) {
                    ForEach(NotificationSettings.leadOptions, id: \.self) { minutes in
                        Text(leadText(minutes)).tag(minutes)
                    }
                }
            }
            .disabled(!notifications.settings.isEnabled)

            if notifications.settings.isEnabled {
                Section("Als Nächstes") {
                    if notifications.planned.isEmpty {
                        Text("Im aktuellen Plan keine weiteren Öffnungen.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(notifications.planned.prefix(5)) { item in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title)
                                Text("\(format.day(item.fireDate, relativeTo: now).capitalizedFirst) \(format.moment(item.fireDate, relativeTo: item.fireDate)) Uhr")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }

            Section {
                Text("Hinweise beruhen auf dem zuletzt geladenen Plan. Die App lädt ihn beim Öffnen und im Hintergrund neu – wann genau, entscheidet iOS. Kurzfristige Änderungen der Halle können deshalb fehlen.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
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

    private func leadText(_ minutes: Int) -> String {
        switch minutes {
        case 0: "bei Öffnung"
        case 60: "1 Std. vorher"
        default: "\(minutes) Min. vorher"
        }
    }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
