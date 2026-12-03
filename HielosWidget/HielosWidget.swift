import HielosKit
import SwiftUI
import WidgetKit

@main
struct HielosWidgetBundle: WidgetBundle {
    var body: some Widget {
        HielosWidget()
    }
}

struct HielosWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "HielosNow", provider: Provider()) { entry in
            HielosWidgetView(entry: entry)
        }
        .configurationDisplayName("Jetzt offen")
        .description("Welche Eisflächen gerade für den öffentlichen Lauf offen sind.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

struct Provider: TimelineProvider {
    /// Älter als das: das Widget lädt den Plan selbst nach.
    private static let maxCacheAge: TimeInterval = 6 * 3600

    func placeholder(in context: Context) -> HielosEntry {
        HielosEntry(date: .now, schedule: ScheduleCache.shared.load())
    }

    func getSnapshot(in context: Context, completion: @escaping (HielosEntry) -> Void) {
        completion(HielosEntry(date: .now, schedule: ScheduleCache.shared.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<HielosEntry>) -> Void) {
        let done = UncheckedSendable(completion)
        Task {
            let schedule = await Self.loadSchedule()
            let now = Date.now
            let entries = WidgetTimeline.dates(for: schedule, from: now)
                .map { HielosEntry(date: $0, schedule: schedule) }
            let reload = schedule == nil ? now.addingTimeInterval(15 * 60) : entries.last?.date ?? now
            done.value(Timeline(entries: entries, policy: .after(reload)))
        }
    }

    /// Plan aus dem gemeinsamen Speicher; ist er alt oder fehlt, selbst aus dem Netz laden.
    private static func loadSchedule() async -> Schedule? {
        let cache = ScheduleCache.shared
        let cached = cache.load()
        if let cached, let savedAt = cache.savedAt, Date.now.timeIntervalSince(savedAt) < maxCacheAge {
            return cached
        }
        guard let (fresh, data) = try? await ScheduleSource.fetch() else { return cached }
        try? cache.save(data)
        return fresh
    }
}

/// WidgetKit liefert nicht-`Sendable` Completion-Handler; sie dürfen von jedem Thread aufgerufen werden.
private struct UncheckedSendable<T>: @unchecked Sendable {
    let value: T
    init(_ value: T) { self.value = value }
}
