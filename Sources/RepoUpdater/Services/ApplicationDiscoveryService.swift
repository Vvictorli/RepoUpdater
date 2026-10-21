import Foundation

actor ApplicationDiscoveryService {
    private let session: URLSession
    private let releaseService: GitHubReleaseService
    private let sparkleService: SparkleReleaseService
    private let applicationRoots: [URL]
    private let tokenProvider: @Sendable () -> String?
    private let anonymousSearchLimit = 10
    private var attemptedIdentifiers = Set<String>()
    private var matchCache: [String: RepositoryMatch] = [:]
    private var searchBlockedUntil: Date?

    init(session: URLSession = .shared, applicationRoots: [URL] = [
        URL(fileURLWithPath: "/Applications", isDirectory: true),
        FileManager.default.homeDirectoryForCurrentUser.appending(path: "Applications")
    ], tokenProvider: @escaping @Sendable () -> String? = { GitHubTokenStore.token }) {
        self.session = session
        self.tokenProvider = tokenProvider
        releaseService = GitHubReleaseService(session: session, tokenProvider: tokenProvider)
        sparkleService = SparkleReleaseService(session: session)
        self.applicationRoots = applicationRoots
    }

    func discover(
        excluding bundleIdentifiers: Set<String>,
        progress: @escaping @MainActor @Sendable (DiscoveryProgress) -> Void
    ) async -> [DiscoveredApplication] {
        var applications = scanApplications(excluding: bundleIdentifiers)
        var remainingSearches: Int? = tokenProvider() != nil ? nil : anonymousSearchLimit
        var matchedCount = 0
        await progress(DiscoveryProgress(completed: 0, total: applications.count, matched: 0, currentApplication: nil))
        for index in applications.indices {
            if Task.isCancelled { break }
            await progress(DiscoveryProgress(
                completed: index,
                total: applications.count,
                matched: matchedCount,
                currentApplication: applications[index].name
            ))
            let identifier = applications[index].bundleIdentifier
            applications[index].sparkleFeedURL = await validatedSparkleFeed(for: applications[index])
            if applications[index].sparkleFeedURL != nil {
                // 内置源可用时，不采纳同名仓库搜索结果或旧缓存。
                applications[index].match = nil
            } else if attemptedIdentifiers.contains(identifier) {
                applications[index].match = matchCache[identifier]
                applications[index].isSelected = applications[index].match?.confidence == .high
                    && applications[index].match?.hasCompatibleRelease == true
            } else if let repository = embeddedRepository(in: applications[index].applicationURL) {
                attemptedIdentifiers.insert(identifier)
                let hasArchive = await supportsInstallableRelease(repository)
                applications[index].match = RepositoryMatch(
                    repository: repository,
                    confidence: .high,
                    score: 100,
                    source: .embeddedMetadata,
                    hasCompatibleRelease: hasArchive
                )
                matchCache[identifier] = applications[index].match
                applications[index].isSelected = hasArchive
            } else if remainingSearches.map({ $0 > 0 }) ?? true {
                attemptedIdentifiers.insert(identifier)
                if let remaining = remainingSearches { remainingSearches = remaining - 1 }
                applications[index].match = await searchRepository(for: applications[index])
                matchCache[identifier] = applications[index].match
                applications[index].isSelected = applications[index].match?.confidence == .high
                    && applications[index].match?.hasCompatibleRelease == true
            }
            applications[index].isSelected = applications[index].isRecommended
            if applications[index].hasSource { matchedCount += 1 }
            await progress(DiscoveryProgress(
                completed: index + 1,
                total: applications.count,
                matched: matchedCount,
                currentApplication: index + 1 == applications.count ? nil : applications[index + 1].name
            ))
        }
        return applications.sorted(by: discoveryOrder)
    }

    private func validatedSparkleFeed(for application: DiscoveredApplication) async -> URL? {
        guard let feed = application.sparkleFeedURL else { return nil }
        let release = try? await sparkleService.latestRelease(feedURL: feed, installedBuild: application.buildVersion)
        return release == nil ? nil : feed
    }

    func findMatch(for app: DiscoveredApplication) async -> RepositoryMatch? {
        let match: RepositoryMatch?
        if let repository = embeddedRepository(in: app.applicationURL) {
            match = RepositoryMatch(
                repository: repository,
                confidence: .high,
                score: 100,
                source: .embeddedMetadata,
                hasCompatibleRelease: await supportsInstallableRelease(repository)
            )
        } else {
            match = await searchRepository(for: app)
        }
        attemptedIdentifiers.insert(app.bundleIdentifier)
        matchCache[app.bundleIdentifier] = match
        return match
    }

    func match(_ repository: GitHubRepository, for app: DiscoveredApplication) async -> RepositoryMatch {
        let match = RepositoryMatch(
            repository: repository,
            confidence: .high,
            score: 100,
            source: .manual,
            hasCompatibleRelease: await supportsInstallableRelease(repository)
        )
        attemptedIdentifiers.insert(app.bundleIdentifier)
        matchCache[app.bundleIdentifier] = match
        return match
    }

    private func scanApplications(excluding identifiers: Set<String>) -> [DiscoveredApplication] {
        var seen = Set<String>()
        return applicationRoots.flatMap(applicationURLs)
            .compactMap { url in
                guard !hasAppStoreReceipt(url),
                      let metadata = try? InstalledAppInspector.inspect(url),
                      !metadata.bundleIdentifier.hasPrefix("com.apple."),
                      !identifiers.contains(metadata.bundleIdentifier),
                      seen.insert(metadata.bundleIdentifier).inserted else { return nil }
                return DiscoveredApplication(metadata: metadata, url: url)
            }
            .sorted {
                return $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
    }

    private func applicationURLs(in root: URL) -> [URL] {
        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: [.isApplicationKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }
        var results: [URL] = []
        for case let url as URL in enumerator where url.pathExtension.lowercased() == "app" {
            results.append(url)
            enumerator.skipDescendants()
        }
        return results
    }

    private func embeddedRepository(in application: URL) -> GitHubRepository? {
        let infoURL = application.appending(path: "Contents/Info.plist")
        guard let data = try? Data(contentsOf: infoURL),
              let values = try? PropertyListSerialization.propertyList(from: data, format: nil),
              let dictionary = values as? [String: Any] else { return nil }
        let preferredKeys = ["SUFeedURL", "SUReleaseNotesURL", "Homepage", "ProjectURL"]
        let preferred = preferredKeys.compactMap { dictionary[$0] as? String }
        let other = dictionary.values.compactMap { $0 as? String }
        return (preferred + other).lazy.compactMap(GitHubRepository.extract).first
    }

    private func searchRepository(for app: DiscoveredApplication) async -> RepositoryMatch? {
        guard let candidates = try? await search(name: app.name) else { return nil }
        let ranked = candidates
            .map { ($0, RepositoryMatcher.score(candidate: $0, app: app)) }
            .filter { $0.1 >= 45 }
            .sorted { $0.1 > $1.1 }
        var fallback: RepositoryMatch?
        for (candidate, score) in ranked.prefix(3) {
            guard let repository = GitHubRepository(input: candidate.fullName) else { continue }
            let hasArchive = await supportsInstallableRelease(repository)
            let finalScore = min(score + (hasArchive ? 15 : 0), 100)
            let match = RepositoryMatch(
                repository: repository,
                confidence: RepositoryMatcher.confidence(for: finalScore),
                score: finalScore,
                source: .githubSearch,
                hasCompatibleRelease: hasArchive
            )
            if hasArchive { return match }
            if fallback == nil { fallback = match }
        }
        return fallback
    }

    private func search(name: String, mayRetry: Bool = true) async throws -> [RepositorySearchItem] {
        try await waitForSearchQuota()
        var components = URLComponents(string: "https://api.github.com/search/repositories")
        components?.queryItems = [
            URLQueryItem(name: "q", value: "\(RepositoryMatcher.searchTerm(name)) in:name fork:false archived:false"),
            URLQueryItem(name: "per_page", value: "10")
        ]
        guard let url = components?.url else { throw AppError.invalidResponse }
        var request = URLRequest(url: url)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("RepoUpdater/1.0", forHTTPHeaderField: "User-Agent")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        if let token = tokenProvider() { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw AppError.invalidResponse }
        updateSearchQuota(from: http)
        if mayRetry, http.statusCode == 403 || http.statusCode == 429 {
            try await waitForSearchQuota()
            return try await search(name: name, mayRetry: false)
        }
        guard http.statusCode == 200 else {
            if http.statusCode == 403 || http.statusCode == 429 { throw AppError.rateLimited }
            throw AppError.githubStatus(http.statusCode)
        }
        return try JSONDecoder().decode(RepositorySearchResponse.self, from: data).items
    }

    private func updateSearchQuota(from response: HTTPURLResponse) {
        if let retry = response.value(forHTTPHeaderField: "Retry-After").flatMap(TimeInterval.init) {
            searchBlockedUntil = Date().addingTimeInterval(retry + 1)
            return
        }
        guard response.value(forHTTPHeaderField: "X-RateLimit-Remaining") == "0",
              let value = response.value(forHTTPHeaderField: "X-RateLimit-Reset"),
              let timestamp = TimeInterval(value) else {
            if response.statusCode == 403 || response.statusCode == 429 {
                searchBlockedUntil = Date().addingTimeInterval(60)
            }
            return
        }
        searchBlockedUntil = Date(timeIntervalSince1970: timestamp + 1)
    }

    private func waitForSearchQuota() async throws {
        guard let deadline = searchBlockedUntil else { return }
        let delay = deadline.timeIntervalSinceNow
        guard delay > 0 else {
            searchBlockedUntil = nil
            return
        }
        try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
        searchBlockedUntil = nil
    }

    private func supportsInstallableRelease(_ repository: GitHubRepository) async -> Bool {
        (try? await releaseService.latestRelease(for: repository)) != nil
    }

    private func hasAppStoreReceipt(_ application: URL) -> Bool {
        FileManager.default.fileExists(atPath: application.appending(path: "Contents/_MASReceipt/receipt").path)
    }

    private func discoveryOrder(_ lhs: DiscoveredApplication, _ rhs: DiscoveredApplication) -> Bool {
        let left = lhs.sparkleFeedURL != nil ? 2 : (lhs.match?.confidence.rawValue ?? -1)
        let right = rhs.sparkleFeedURL != nil ? 2 : (rhs.match?.confidence.rawValue ?? -1)
        if left != right { return left > right }
        return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
    }
}

struct RepositorySearchItem: Decodable, Sendable {
    let name: String
    let fullName: String
    let owner: Owner
    let description: String?
    let stargazersCount: Int

    struct Owner: Decodable, Sendable { let login: String }

    enum CodingKeys: String, CodingKey {
        case name, owner, description
        case fullName = "full_name"
        case stargazersCount = "stargazers_count"
    }
}

private struct RepositorySearchResponse: Decodable { let items: [RepositorySearchItem] }

enum RepositoryMatcher {
    static func score(candidate: RepositorySearchItem, app: DiscoveredApplication) -> Int {
        let appName = normalized(app.name)
        let repositoryName = normalized(candidate.name)
        var score = repositoryName == appName ? 60 : (repositoryName.contains(appName) ? 30 : 0)
        let identifierParts = app.bundleIdentifier.split(separator: ".").map { normalized(String($0)) }
        if identifierParts.contains(normalized(candidate.owner.login)) { score += 20 }
        let description = candidate.description?.lowercased() ?? ""
        if description.contains("macos") || description.contains("mac app") { score += 10 }
        if candidate.stargazersCount >= 100 { score += 5 }
        return min(score, 100)
    }

    static func confidence(for score: Int) -> RepositoryMatch.Confidence {
        if score >= 75 { return .high }
        if score >= 55 { return .medium }
        return .low
    }

    static func searchTerm(_ appName: String) -> String {
        appName
            .lowercased()
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .joined(separator: "-")
    }

    private static func normalized(_ value: String) -> String {
        String(value.lowercased().filter { $0.isLetter || $0.isNumber })
    }
}
