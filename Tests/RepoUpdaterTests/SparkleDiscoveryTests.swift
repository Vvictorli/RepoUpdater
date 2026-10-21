import Foundation
import Testing
@testable import RepoUpdater

@Suite(.serialized)
struct SparkleDiscoveryTests {
    @Test func prioritizesSparkleWithoutCallingGitHubAndHonorsExclusions() async throws {
        let root = try fixture(feed: "https://updates.example.test/feed")
        defer { try? FileManager.default.removeItem(at: root) }
        let service = ApplicationDiscoveryService(session: session(), applicationRoots: [root], tokenProvider: { nil })
        SparkleStubProtocol.requests.clear()
        let apps = await service.discover(excluding: []) { _ in }
        #expect(apps.count == 1)
        #expect(apps.first?.sparkleFeedURL?.host == "updates.example.test")
        #expect(apps.first?.match == nil)
        #expect(apps.first?.isSelected == true)
        #expect(SparkleStubProtocol.requests.hosts == ["updates.example.test"])
        #expect(!SparkleStubProtocol.requests.sentFeedAuthorization)
        SparkleStubProtocol.requests.clear()
        let excluded = await service.discover(excluding: ["test.sparkle.demo"]) { _ in }
        #expect(excluded.isEmpty)
        #expect(SparkleStubProtocol.requests.hosts.isEmpty)
    }

    @Test func fallsBackToGitHubWhenSparkleIsUnavailable() async throws {
        let root = try fixture(feed: "https://updates.example.test/missing")
        defer { try? FileManager.default.removeItem(at: root) }
        SparkleStubProtocol.requests.clear()
        let service = ApplicationDiscoveryService(session: session(), applicationRoots: [root], tokenProvider: { nil })
        let apps = await service.discover(excluding: []) { _ in }
        #expect(apps.first?.sparkleFeedURL == nil)
        #expect(apps.first?.match?.repository.slug == "owner/demo")
        #expect(apps.first?.isSelected == true)
        #expect(SparkleStubProtocol.requests.hosts == ["updates.example.test", "api.github.com"])
        #expect(!SparkleStubProtocol.requests.sentFeedAuthorization)
    }

    @Test(arguments: ["demo", "missing"])
    @MainActor func existingAppPersistsActualSourceAfterChecking(path: String) async throws {
        let root = try fixture(feed: "https://updates.example.test/feed")
        defer { try? FileManager.default.removeItem(at: root) }
        let repository = TrackedAppRepository(fileURL: root.appending(path: "tracked.json"))
        let app = TrackedApp(name: "Demo", bundleIdentifier: "test.sparkle.demo",
            installedVersion: "1.0", applicationPath: root.appending(path: "Demo.app").path,
            repository: GitHubRepository(input: "owner/\(path)")!)
        try repository.save([app])
        let network = session()
        let store = AppStore(repository: repository, releaseService: GitHubReleaseService(session: network, tokenProvider: { nil }),
            sparkleService: SparkleReleaseService(session: network))
        await store.check(app.id)
        let expectedSource = path == "demo" ? "GitHub" : "Sparkle"
        #expect(store.apps.first?.sourceLabel == expectedSource)
        #expect(store.apps.first?.hasUpdate == true)
        #expect(store.apps.first?.installedBuildVersion == "10")
        #expect(try repository.load().first?.sourceLabel == expectedSource)
    }

    @Test @MainActor func switchesAndPersistsExplicitSourceWithoutFallback() async throws {
        let root = try fixture(feed: "https://updates.example.test/feed")
        defer { try? FileManager.default.removeItem(at: root) }
        let repository = TrackedAppRepository(fileURL: root.appending(path: "tracked.json"))
        let app = TrackedApp(name: "Demo", bundleIdentifier: "test.sparkle.demo",
            installedVersion: "1.0", applicationPath: root.appending(path: "Demo.app").path,
            repository: GitHubRepository(input: "owner/missing")!)
        try repository.save([app])
        let network = session()
        let store = AppStore(repository: repository,
            releaseService: GitHubReleaseService(session: network, tokenProvider: { nil }),
            sparkleService: SparkleReleaseService(session: network))
        SparkleStubProtocol.requests.clear()
        await store.setUpdateSource(.sparkle, for: app.id)
        #expect(SparkleStubProtocol.requests.hosts == ["updates.example.test"])
        #expect(store.apps.first?.sourceLabel == "Sparkle")
        #expect(try repository.load().first?.updateSource == .sparkle)
        SparkleStubProtocol.requests.clear()
        await store.setUpdateSource(.github, for: app.id)
        #expect(SparkleStubProtocol.requests.hosts == ["api.github.com"])
        #expect(store.apps.first?.availableRelease == nil)
        #expect(store.apps.first?.sourceLabel == "GitHub")
        #expect(try repository.load().first?.updateSource == .github)
        if case .failed = store.activity[app.id] {} else { Issue.record("指定来源失败应提示错误") }
        SparkleStubProtocol.requests.clear()
        await store.setUpdateSource(.automatic, for: app.id)
        #expect(SparkleStubProtocol.requests.hosts == ["api.github.com", "updates.example.test"])
        #expect(store.apps.first?.sourceLabel == "Sparkle")
    }

    @Test func legacyRecordsDefaultToAutomaticSource() throws {
        let app = TrackedApp(name: "Demo", bundleIdentifier: "test.demo", installedVersion: "1",
            applicationPath: "/Applications/Demo.app")
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(app)) as? [String: Any])
        json.removeValue(forKey: "updateSource")
        let restored = try JSONDecoder().decode(TrackedApp.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(restored.updateSource == .automatic)
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["REPOUPDATER_LIVE_SPARKLE"] == "1"))
    func realInstalledSparkleFeeds() async throws {
        for name in ["IINA", "Hammerspoon"] {
            let metadata = try InstalledAppInspector.inspect(URL(fileURLWithPath: "/Applications/\(name).app"))
            let feed = try #require(metadata.sparkleFeedURL)
            let release = try await SparkleReleaseService().latestRelease(feedURL: feed, installedBuild: metadata.buildVersion)
            #expect(release.sparkleBuildVersion != nil)
            #expect(!release.assets.isEmpty)
            print("Sparkle 实测：\(name) → \(release.version)，\(release.assets.count) 个完整安装包")
        }
    }

    private func session() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [SparkleStubProtocol.self]
        return URLSession(configuration: configuration)
    }

    private func fixture(feed: String, repository: String = "owner/demo") throws -> URL {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let contents = root.appending(path: "Demo.app/Contents")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let values = ["CFBundleIdentifier": "test.sparkle.demo", "CFBundleName": "Demo",
            "CFBundleShortVersionString": "1.0", "CFBundleVersion": "10", "SUFeedURL": feed,
            "Homepage": "https://github.com/\(repository)"]
        let data = try PropertyListSerialization.data(fromPropertyList: values, format: .xml, options: 0)
        try data.write(to: contents.appending(path: "Info.plist"))
        return root
    }
}

private final class SparkleStubProtocol: URLProtocol, @unchecked Sendable {
    static let requests = RequestLog()
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        Self.requests.append(request)
        let url = request.url!
        let status = url.path == "/missing" ? 404 : 200
        let content: String
        if url.path.contains("/owner/missing/") {
            content = "[]"
        } else if url.host == "api.github.com" {
            content = """
            [{"tag_name":"v3.0","html_url":"https://github.com/owner/demo/releases/v3.0",
            "assets":[{"name":"Demo.dmg","browser_download_url":"https://example.test/Demo.dmg","size":12}]}]
            """
        } else {
            content = """
            <rss xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle"><channel><item>
            <sparkle:version>20</sparkle:version><sparkle:shortVersionString>2.0</sparkle:shortVersionString>
            <enclosure url="https://example.test/Demo.zip" length="123" /></item></channel></rss>
            """
        }
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(content.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

private final class RequestLog: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [URLRequest] = []
    var hosts: [String] { lock.withLock { values.compactMap { $0.url?.host } } }
    var sentFeedAuthorization: Bool {
        lock.withLock {
            values.contains { $0.url?.host == "updates.example.test" && $0.value(forHTTPHeaderField: "Authorization") != nil }
        }
    }
    func append(_ request: URLRequest) { lock.withLock { values.append(request) } }
    func clear() { lock.withLock { values.removeAll() } }
}
