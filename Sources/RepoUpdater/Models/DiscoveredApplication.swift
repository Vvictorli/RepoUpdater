import Foundation

struct DiscoveredApplication: Identifiable, Sendable {
    let id: String
    let name: String
    let bundleIdentifier: String
    let version: String
    let applicationURL: URL
    var match: RepositoryMatch?
    var isSelected: Bool
    var sparkleFeedURL: URL?
    let buildVersion: String?

    var hasSource: Bool { sparkleFeedURL != nil || match != nil }
    var isRecommended: Bool {
        sparkleFeedURL != nil || (match?.confidence == .high && match?.hasCompatibleRelease == true)
    }

    init(metadata: InstalledAppInspector.AppMetadata, url: URL) {
        id = url.path
        name = metadata.name
        bundleIdentifier = metadata.bundleIdentifier
        version = metadata.version
        applicationURL = url
        match = nil
        isSelected = false
        sparkleFeedURL = metadata.sparkleFeedURL
        buildVersion = metadata.buildVersion
    }

    mutating func applyManualMatch(_ value: RepositoryMatch) {
        match = value
        sparkleFeedURL = nil
        isSelected = true
    }
}

struct DiscoveryProgress: Equatable, Sendable {
    let completed: Int
    let total: Int
    let matched: Int
    let currentApplication: String?

    var fraction: Double {
        guard total > 0 else { return 0 }
        return min(max(Double(completed) / Double(total), 0), 1)
    }

    var percentage: Int { Int((fraction * 100).rounded()) }
}

struct ExcludedApplication: Codable, Hashable, Identifiable, Sendable {
    let bundleIdentifier: String
    let name: String

    var id: String { bundleIdentifier }
}

struct RepositoryMatch: Sendable {
    enum Confidence: Int, Sendable {
        case low = 0
        case medium = 1
        case high = 2

        var label: String {
            switch self {
            case .low: "低可信"
            case .medium: "可能匹配"
            case .high: "高度可信"
            }
        }
    }

    enum Source: Sendable {
        case embeddedMetadata
        case githubSearch
        case manual
    }

    let repository: GitHubRepository
    let confidence: Confidence
    let score: Int
    let source: Source
    let hasCompatibleRelease: Bool
}
