import Foundation
import HielosKit
import Observation
import WidgetKit

/// Hält den aktuellen Plan: sofort aus dem Zwischenspeicher, dann frisch aus dem Netz.
@MainActor @Observable
final class ScheduleStore {
    static let shared = ScheduleStore()

    private(set) var schedule: Schedule?
    private(set) var lastFetch: Date?
    private(set) var lastError: String?
    private(set) var isLoading = false

    /// Nach dieser Zeit wird beim Öffnen der App neu geladen.
    private let maxAge: TimeInterval = 30 * 60
    private let cache = ScheduleCache.shared

    init() {
        schedule = cache.load()
        lastFetch = schedule == nil ? nil : cache.savedAt
    }

    func refreshIfNeeded() async {
        if let lastFetch, Date.now.timeIntervalSince(lastFetch) < maxAge { return }
        await refresh()
    }

    func refresh() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let (schedule, data) = try await ScheduleSource.fetch()
            self.schedule = schedule
            lastFetch = .now
            lastError = nil
            try? cache.save(data)
            WidgetCenter.shared.reloadAllTimelines()
        } catch let error as ScheduleError {
            lastError = error.localizedDescription
        } catch {
            lastError = "Der Plan konnte nicht geladen werden. Bist du online?"
        }
    }
}
