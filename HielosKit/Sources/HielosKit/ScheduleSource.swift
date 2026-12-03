import Foundation

/// Lädt `schedule.json` von GitHub Pages.
public enum ScheduleSource {
    public static let defaultURL = URL(string: "https://kirchnerm.github.io/hielos-data/schedule.json")!

    /// Lädt und prüft den Plan. Gibt auch die Rohdaten zurück, damit sie zwischengespeichert werden können.
    public static func fetch(from url: URL = defaultURL,
                             session: URLSession = .shared) async throws -> (Schedule, Data) {
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        let (data, response) = try await session.data(for: request)
        if let http = response as? HTTPURLResponse, http.statusCode != 200 {
            throw ScheduleError.http(http.statusCode)
        }
        return (try Schedule(data: data), data)
    }
}

/// Zuletzt geladener Plan als Datei, damit die App offline und sofort beim Start etwas anzeigt.
public struct ScheduleCache: Sendable {
    public let fileURL: URL

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    /// App Group, die App und Widget teilen.
    public static let appGroup = "group.de.kirchnerm.hielos"

    /// Gemeinsamer Speicher von App und Widget (App-Group-Container); ohne App Group: Application Support.
    public static var shared: ScheduleCache {
        if let dir = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup) {
            return ScheduleCache(fileURL: dir.appendingPathComponent("schedule.json"))
        }
        return standard
    }

    /// Application Support/schedule.json der jeweiligen App bzw. Erweiterung.
    public static var standard: ScheduleCache {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return ScheduleCache(fileURL: dir.appendingPathComponent("schedule.json"))
    }

    public func load() -> Schedule? {
        guard let data = try? Data(contentsOf: fileURL) else { return nil }
        return try? Schedule(data: data)
    }

    /// Wann der Plan zuletzt erfolgreich geladen wurde.
    public var savedAt: Date? {
        (try? FileManager.default.attributesOfItem(atPath: fileURL.path))?[.modificationDate] as? Date
    }

    public func save(_ data: Data) throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        try data.write(to: fileURL, options: .atomic)
    }
}
