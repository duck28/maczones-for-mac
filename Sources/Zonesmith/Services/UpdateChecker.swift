import AppKit
import Foundation
import ZonesmithCore

struct AvailableUpdate: Equatable, Sendable {
    let version: SemanticVersion
    let tagName: String
    let releasePageURL: URL
    let downloadURL: URL
    let releaseNotes: String
}

enum UpdateCheckState: Equatable, Sendable {
    case idle
    case checking
    case upToDate(checkedAt: Date)
    case updateAvailable(AvailableUpdate)
    case failed(String)
}

/// Checks GitHub Releases (`duck28/zonesmith-for-mac`) for newer stable versions.
@Observable
@MainActor
final class UpdateChecker {
    private static let latestReleaseAPI = URL(string: "https://api.github.com/repos/duck28/zonesmith-for-mac/releases/latest")!
    private static let autoCheckIntervalSeconds: TimeInterval = 12 * 60 * 60

    private(set) var state: UpdateCheckState = .idle
    private(set) var lastCheckedAt: Date?

    private var scheduledTask: Task<Void, Never>?

    var currentVersionString: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "1.0.0"
    }

    var currentVersion: SemanticVersion {
        SemanticVersion(parsing: currentVersionString) ?? SemanticVersion(major: 1, minor: 0, patch: 0)
    }

    var availableUpdate: AvailableUpdate? {
        if case .updateAvailable(let update) = state {
            return update
        }
        return nil
    }

    func startAutomaticChecks(enabled: Bool) {
        stopAutomaticChecks()
        guard enabled else { return }

        scheduledTask = Task { @MainActor [weak self] in
            // Wait a few seconds after launch so startup stays instantaneous.
            try? await Task.sleep(for: .seconds(5))
            while let self, !Task.isCancelled {
                await self.checkForUpdates(userInitiated: false)
                try? await Task.sleep(for: .seconds(Self.autoCheckIntervalSeconds))
            }
        }
    }

    func stopAutomaticChecks() {
        scheduledTask?.cancel()
        scheduledTask = nil
    }

    func checkForUpdates(userInitiated: Bool) async {
        if case .checking = state { return }
        if userInitiated {
            state = .checking
        }

        var request = URLRequest(url: Self.latestReleaseAPI)
        request.timeoutInterval = 10
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Zonesmith/\(currentVersionString)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                if userInitiated {
                    state = .failed("Could not reach GitHub Releases.")
                }
                return
            }

            let release = try JSONDecoder().decode(GitHubReleaseDTO.self, from: data)
            guard !release.draft, !release.prerelease,
                  let remoteVersion = SemanticVersion(parsing: release.tagName),
                  let releaseURL = URL(string: release.htmlURL) else {
                if userInitiated {
                    state = .upToDate(checkedAt: Date())
                }
                return
            }

            lastCheckedAt = Date()

            if remoteVersion > currentVersion {
                let dmgAsset = release.assets.first(where: { $0.name.lowercased().hasSuffix(".dmg") })
                let downloadURL = dmgAsset.flatMap { URL(string: $0.browserDownloadURL) } ?? releaseURL
                let update = AvailableUpdate(
                    version: remoteVersion,
                    tagName: release.tagName,
                    releasePageURL: releaseURL,
                    downloadURL: downloadURL,
                    releaseNotes: release.body ?? ""
                )
                state = .updateAvailable(update)
            } else {
                state = .upToDate(checkedAt: Date())
            }
        } catch {
            if userInitiated {
                state = .failed("Update check failed: \(error.localizedDescription)")
            }
        }
    }

    func openDownload(_ update: AvailableUpdate) {
        NSWorkspace.shared.open(update.downloadURL)
    }

    func openReleaseNotes(_ update: AvailableUpdate) {
        NSWorkspace.shared.open(update.releasePageURL)
    }
}

private struct GitHubReleaseDTO: Decodable {
    let tagName: String
    let htmlURL: String
    let draft: Bool
    let prerelease: Bool
    let body: String?
    let assets: [Asset]

    struct Asset: Decodable {
        let name: String
        let browserDownloadURL: String

        enum CodingKeys: String, CodingKey {
            case name
            case browserDownloadURL = "browser_download_url"
        }
    }

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case htmlURL = "html_url"
        case draft
        case prerelease
        case body
        case assets
    }
}
