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
                .appendingPathComponent("MacZones", isDirectory: true)
                .appendingPathComponent("config.json")
        }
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
