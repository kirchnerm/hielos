import SwiftUI

@main
struct HielosApp: App {
    @State private var store = ScheduleStore()
    @State private var tab = Self.initialTab
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            TabView(selection: $tab) {
                NowView()
                    .tabItem { Label("Jetzt", systemImage: "clock") }
                    .tag(0)
                QueryView()
                    .tabItem { Label("Abfrage", systemImage: "calendar") }
                    .tag(1)
            }
            .environment(store)
            .task { await store.refreshIfNeeded() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { Task { await store.refreshIfNeeded() } }
            }
        }
    }

    /// Für Screenshots im Simulator: `-startTab 1` öffnet direkt die Abfrage.
    private static var initialTab: Int {
        #if DEBUG
        UserDefaults.standard.integer(forKey: "startTab")
        #else
        0
        #endif
    }
}
