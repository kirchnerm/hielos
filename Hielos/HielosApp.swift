import SwiftUI
import UserNotifications

@main
struct HielosApp: App {
    @State private var store = ScheduleStore.shared
    @State private var notifications = NotificationManager.shared
    @State private var tab = Self.initialTab
    @Environment(\.scenePhase) private var scenePhase

    init() {
        UNUserNotificationCenter.current().delegate = NotificationDelegate.shared
    }

    var body: some Scene {
        WindowGroup {
            TabView(selection: $tab) {
                NowView()
                    .tabItem { Label("Jetzt", systemImage: "clock") }
                    .tag(0)
                QueryView()
                    .tabItem { Label("Abfrage", systemImage: "calendar") }
                    .tag(1)
                HintsView()
                    .tabItem { Label("Hinweise", systemImage: "bell") }
                    .tag(2)
            }
            .fontDesign(.rounded)
            .environment(store)
            .environment(notifications)
            .task {
                await store.refreshIfNeeded()
                await notifications.reschedule()
            }
            .onChange(of: scenePhase) { _, phase in
                switch phase {
                case .active:
                    Task {
                        await store.refreshIfNeeded()
                        await notifications.reschedule()
                    }
                case .background:
                    BackgroundRefresh.scheduleNext()
                default:
                    break
                }
            }
            .onChange(of: store.schedule?.generated, initial: true) {
                Task { await notifications.reschedule() }
                #if DEBUG
                WidgetSnapshots.renderIfRequested(schedule: store.schedule)
                #endif
            }
        }
        .backgroundTask(.appRefresh(BackgroundRefresh.identifier)) {
            await BackgroundRefresh.run()
        }
    }

    /// Für Screenshots im Simulator: `-startTab 1` öffnet direkt die Abfrage, `2` die Hinweise.
    private static var initialTab: Int {
        #if DEBUG
        UserDefaults.standard.integer(forKey: "startTab")
        #else
        0
        #endif
    }
}
