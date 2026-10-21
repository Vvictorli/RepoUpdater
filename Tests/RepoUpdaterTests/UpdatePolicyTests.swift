import Foundation
import Testing
@testable import RepoUpdater

struct UpdatePolicyTests {
    @Test func comparesPrereleaseVersionsWithoutTreatingBetaAsNewerThanStable() {
        #expect(VersionComparator.isNewer("2.0.0-beta.16", than: "2.0.0-beta.9"))
        #expect(VersionComparator.isNewer("2.0.0-rc.1", than: "2.0.0-beta.16"))
        #expect(VersionComparator.isNewer("2.0.0", than: "2.0.0-rc.1"))
        #expect(!VersionComparator.isNewer("2.0.0-beta.16", than: "2.0.0"))
        #expect(VersionComparator.compare("v1.2.0+build.2", "1.2") == .orderedSame)
        #expect(VersionComparator.compare("unknown", "1.0") == nil)
    }

    @Test func fixesRepeatedSparkleBuildAndDistinguishesOlderRemoteVersion() {
        var app = tracked(version: "1.14.11")
        app.installedBuildVersion = "109"
        app.availableRelease = release("1.14.12", build: "109")
        #expect(app.hasUpdate)
        app.installedVersion = "1.14.12"
        #expect(app.updateAvailability == .current)
        app.installedVersion = "2.0.0"
        app.availableRelease = release("1.0.17")
        #expect(app.updateAvailability == .installedNewer)
        #expect(!app.canDownloadRelease)
    }

    @Test func ambiguousPrereleaseRequiresManualDownload() {
        var app = tracked(version: "2.0.0")
        app.availableRelease = release("2.0.0-beta.16", prerelease: true)
        #expect(app.updateAvailability == .unverifiedPrerelease)
        #expect(!app.hasUpdate)
        #expect(app.canDownloadRelease)
        #expect(app.requiresManualDownload)
        app.installedVersion = "2.0.0-beta.15"
        #expect(app.hasUpdate)
        #expect(!app.requiresManualDownload)
    }

    @Test func selectsHighestCompatibleReleaseIncludingBetaAndSkipsDrafts() throws {
        let data = try JSONSerialization.data(withJSONObject: [
            apiRelease("1.0.17"), apiRelease("2.0.0-beta.9", beta: true),
            apiRelease("2.0.0-beta.16", beta: true), apiRelease("3.0.0", draft: true),
            apiRelease("4.0.0", filename: "App-windows.zip")
        ])
        let selected = try GitHubReleaseService().decodeReleases(data)
        #expect(selected.version == "2.0.0-beta.16")
        #expect(selected.isPrerelease == true)
        let stable = try JSONSerialization.data(withJSONObject: [apiRelease("2.0.0-beta.16", beta: true), apiRelease("2.0.0")])
        #expect(try GitHubReleaseService().decodeReleases(stable).version == "2.0.0")
    }

    @Test func usesDisplayVersionAsTieBreakerForSparkleFeedOrder() throws {
        let xml = """
        <rss xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle"><channel>
        <item><enclosure url="https://example.com/Old.zip" sparkle:version="109" sparkle:shortVersionString="1.14.11" /></item>
        <item><enclosure url="https://example.com/New.zip" sparkle:version="109" sparkle:shortVersionString="1.14.12" /></item>
        </channel></rss>
        """
        let result = try SparkleAppcastParser.release(from: Data(xml.utf8), feedURL: URL(string: "https://example.com/feed")!, installedBuild: "109")
        #expect(result.version == "1.14.12")
    }

    private func tracked(version: String) -> TrackedApp {
        TrackedApp(name: "Example", bundleIdentifier: "test.example", installedVersion: version,
            applicationPath: "/Applications/Example.app", repository: GitHubRepository(input: "owner/example")!)
    }

    private func release(_ version: String, build: String? = nil, prerelease: Bool = false) -> ReleaseInfo {
        ReleaseInfo(version: version, title: version, pageURL: URL(string: "https://example.com")!,
            publishedAt: nil, assets: [], sparkleBuildVersion: build, isPrerelease: prerelease)
    }

    private func apiRelease(_ version: String, beta: Bool = false, draft: Bool = false, filename: String = "App.dmg") -> [String: Any] {
        ["tag_name": version, "html_url": "https://github.com/owner/example/releases/tag/\(version)",
         "prerelease": beta, "draft": draft,
         "assets": [["name": filename, "browser_download_url": "https://example.com/\(filename)", "size": 123]]]
    }
}
