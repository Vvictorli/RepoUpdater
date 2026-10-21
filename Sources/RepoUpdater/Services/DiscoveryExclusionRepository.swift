import Foundation

struct DiscoveryExclusionRepository: Sendable {
    private let fileURL: URL

    init(fileURL: URL? = nil) {
        if let fileURL {
            self.fileURL = fileURL
        } else {
            let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            self.fileURL = base.appending(path: "RepoUpdater/discovery-exclusions.json")
        }
    }

    func load() throws -> [ExcludedApplication] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return [] }
        let data = try Data(contentsOf: fileURL)
        return try JSONDecoder().decode([ExcludedApplication].self, from: data)
    }

    func add(_ application: DiscoveredApplication) throws {
        try add(ExcludedApplication(
            bundleIdentifier: application.bundleIdentifier,
            name: application.name
        ))
    }

    func add(_ applications: [DiscoveredApplication]) throws {
        try add(applications.map {
            ExcludedApplication(bundleIdentifier: $0.bundleIdentifier, name: $0.name)
        })
    }

    func add(_ application: ExcludedApplication) throws {
        try add([application])
    }

    func add(_ applications: [ExcludedApplication]) throws {
        var exclusions = try load()
        let identifiers = Set(applications.map(\.bundleIdentifier))
        exclusions.removeAll { identifiers.contains($0.bundleIdentifier) }
        exclusions.append(contentsOf: applications)
        try save(exclusions)
    }

    func remove(_ bundleIdentifier: String) throws {
        var exclusions = try load()
        exclusions.removeAll { $0.bundleIdentifier == bundleIdentifier }
        try save(exclusions)
    }

    func removeAll() throws {
        try save([])
    }

    func removeMissing(using index: ExclusionInstallationIndex) throws {
        let exclusions = try load()
        try save(exclusions.filter { !index.isMissing($0.bundleIdentifier) })
    }

    private func save(_ exclusions: [ExcludedApplication]) throws {
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let data = try JSONEncoder().encode(exclusions.sorted { $0.name < $1.name })
        try data.write(to: fileURL, options: .atomic)
    }
}
