import Foundation

struct TrackedApp: Codable, Identifiable, Hashable, Sendable {
    let id: UUID
    var name: String
    var bundleIdentifier: String
    var installedVersion: String
    var applicationPath: String
    var repository: GitHubRepository
    var lastCheckedAt: Date?
    var availableRelease: ReleaseInfo?

    init(
        id: UUID = UUID(),
        name: String,
        bundleIdentifier: String,
        installedVersion: String,
        applicationPath: String,
        repository: GitHubRepository
    ) {
        self.id = id
        self.name = name
        self.bundleIdentifier = bundleIdentifier
        self.installedVersion = installedVersion
        self.applicationPath = applicationPath
        self.repository = repository
    }

    var applicationURL: URL { URL(fileURLWithPath: applicationPath) }
    var hasUpdate: Bool {
        guard let availableRelease else { return false }
        if repository.preferredReleaseTag != nil { return true }
        return VersionComparator.isNewer(availableRelease.version, than: installedVersion)
    }
}

struct GitHubRepository: Codable, Hashable, Sendable {
    let owner: String
    let name: String

    var slug: String { "\(owner)/\(name)" }
    var webURL: URL {
        URL(string: "https://github.com")!
            .appending(path: owner)
            .appending(path: name)
    }
    var preferredReleaseTag: String? {
        slug.lowercased() == "ghostty-org/ghostty" ? "tip" : nil
    }
    var releaseAPIPath: String {
        let base = "/repos/\(owner)/\(name)/releases"
        guard let preferredReleaseTag else { return "\(base)/latest" }
        return "\(base)/tags/\(preferredReleaseTag)"
    }

    init?(input: String) {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let path: String
        if let url = URL(string: trimmed), url.host?.lowercased() == "github.com" {
            path = url.path
        } else {
            path = trimmed
        }
        let parts = path.split(separator: "/").map(String.init)
        guard parts.count == 2,
              parts.allSatisfy({ !$0.isEmpty && !$0.contains("..") }) else { return nil }
        owner = parts[0]
        name = parts[1].hasSuffix(".git") ? String(parts[1].dropLast(4)) : parts[1]
    }

    static func extract(fromGitHubURL input: String) -> GitHubRepository? {
        guard let url = URL(string: input),
              ["github.com", "www.github.com"].contains(url.host?.lowercased() ?? "") else {
            return nil
        }
        let parts = url.path.split(separator: "/")
        guard parts.count >= 2 else { return nil }
        return GitHubRepository(input: "\(parts[0])/\(parts[1])")
    }
}
