import Foundation

/// Persists `AppConfiguration` as JSON in Application Support (or a custom test path).
public final class ConfigStore: Sendable {
    public let fileURL: URL

    public init(fileURL: URL? = nil) {
        if let fileURL {
            self.fileURL = fileURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
            self.fileURL = appSupport
                .appendingPathComponent("Zonesmith", isDirectory: true)
                .appendingPathComponent("config.json")
            Self.migrateLegacyConfig(
                from: appSupport.appendingPathComponent("MacZones", isDirectory: true).appendingPathComponent("config.json"),
                to: self.fileURL
            )
        }
    }

    /// The app was called MacZones before it was renamed. Copies its configuration to the new location
    /// once, when no Zonesmith configuration exists yet. The old file is left in place.
    static func migrateLegacyConfig(from legacyURL: URL, to newURL: URL) {
        let fm = FileManager.default
        guard !fm.fileExists(atPath: newURL.path), fm.fileExists(atPath: legacyURL.path) else { return }
        try? fm.createDirectory(at: newURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? fm.copyItem(at: legacyURL, to: newURL)
    }

    public func load() -> AppConfiguration {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return AppConfiguration()
        }
        do {
            let data = try Data(contentsOf: fileURL)
            let decoder = JSONDecoder()
            var config = try decoder.decode(AppConfiguration.self, from: data)
            if config.layouts.isEmpty {
                config.layouts = BuiltInLayouts.all
            }
            return config
        } catch {
            return AppConfiguration()
        }
    }

    public func save(_ config: AppConfiguration) throws {
        let dir = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(config)
        try data.write(to: fileURL, options: .atomic)
    }
}
