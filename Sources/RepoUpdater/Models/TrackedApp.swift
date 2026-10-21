import Foundation

struct TrackedApp: Codable, Identifiable, Hashable, Sendable {
    let id: UUID
    var name: String
    var bundleIdentifier: String
    var installedVersion: String
    var applicationPath: String
    var repository: GitHubRepository?
    var sparkleFeedURL: URL?
    var installedBuildVersion: String?
    var lastCheckedAt: Date?
    var availableRelease: ReleaseInfo?
    var isPinned: Bool
    var updateSource: UpdateSourcePreference = .automatic

    init(
        id: UUID = UUID(),
        name: String,
        bundleIdentifier: String,
        installedVersion: String,
        applicationPath: String,
        repository: GitHubRepository? = nil,
        isPinned: Bool = false,
        sparkleFeedURL: URL? = nil,
        installedBuildVersion: String? = nil
    ) {
        self.id = id
        self.name = name
        self.bundleIdentifier = bundleIdentifier
        self.installedVersion = installedVersion
        self.applicationPath = applicationPath
        self.repository = repository
        self.isPinned = isPinned
        self.sparkleFeedURL = sparkleFeedURL
        self.installedBuildVersion = installedBuildVersion
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, bundleIdentifier, installedVersion, applicationPath
        case repository, lastCheckedAt, availableRelease, isPinned
        case sparkleFeedURL, installedBuildVersion
        case updateSource
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        bundleIdentifier = try values.decode(String.self, forKey: .bundleIdentifier)
        installedVersion = try values.decode(String.self, forKey: .installedVersion)
        applicationPath = try values.decode(String.self, forKey: .applicationPath)
        repository = try values.decodeIfPresent(GitHubRepository.self, forKey: .repository)
        sparkleFeedURL = try values.decodeIfPresent(URL.self, forKey: .sparkleFeedURL)
        installedBuildVersion = try values.decodeIfPresent(String.self, forKey: .installedBuildVersion)
        lastCheckedAt = try values.decodeIfPresent(Date.self, forKey: .lastCheckedAt)
        availableRelease = try values.decodeIfPresent(ReleaseInfo.self, forKey: .availableRelease)
        isPinned = try values.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
        updateSource = try values.decodeIfPresent(UpdateSourcePreference.self, forKey: .updateSource) ?? .automatic
    }

    var applicationURL: URL { URL(fileURLWithPath: applicationPath) }
    var usesSparkle: Bool {
        if updateSource != .automatic { return updateSource == .sparkle }
        if let availableRelease { return availableRelease.sparkleBuildVersion != nil }
        return repository == nil && sparkleFeedURL != nil
    }
    var sourceLabel: String { usesSparkle ? "Sparkle" : "GitHub" }
    var sourceDescription: String {
        usesSparkle ? (sparkleFeedURL?.host ?? "应用内置更新源") : (repository?.slug ?? "未配置")
    }
    var hasUpdate: Bool {
        updateAvailability == .updateAvailable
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
