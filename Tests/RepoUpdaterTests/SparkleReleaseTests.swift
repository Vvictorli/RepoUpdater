import Foundation
import Testing
@testable import RepoUpdater

struct SparkleReleaseTests {
    private let feed = URL(string: "https://example.com/appcast.xml")!

    @Test func parsesModernAndLegacyVersionsAndChoosesHighestBuild() throws {
        let release = try parse("""
        <item><title>New</title><sparkle:version>200</sparkle:version>
        <sparkle:shortVersionString>2.0</sparkle:shortVersionString>
        <enclosure url="https://example.com/App.zip" length="123" /></item>
        <item><enclosure url="https://example.com/Old.dmg" sparkle:version="100"
        sparkle:shortVersionString="1.0" /></item>
        """)
        #expect(release.version == "2.0")
        #expect(release.sparkleBuildVersion == "200")
        #expect(release.assets.first?.byteCount == 123)
        #expect(release.assets.first?.isDownloadOnly == true)
    }

    @Test func ignoresDeltasBetaAndIncompatibleSystems() throws {
        let release = try parse("""
        <item><sparkle:version>999</sparkle:version><sparkle:channel>beta</sparkle:channel>
        <enclosure url="https://example.com/Beta.zip" /></item>
        <item><sparkle:version>800</sparkle:version><sparkle:minimumSystemVersion>99.0</sparkle:minimumSystemVersion>
        <enclosure url="https://example.com/Future.zip" /></item>
        <item><sparkle:version>10</sparkle:version>
        <sparkle:deltas><enclosure url="https://example.com/Delta.zip" sparkle:deltaFrom="1" /></sparkle:deltas>
        <enclosure url="https://example.com/Full.dmg" /></item>
        """)
        #expect(release.version == "10")
        #expect(release.assets.map(\.name) == ["Full.dmg"])
    }

    @Test func rejectsUnsafeURLsAndMalformedXML() {
        for value in ["http://example.com/feed", "file:///etc/passwd", "https://user:pass@example.com/feed"] {
            #expect(SparkleReleaseService.secureURL(value) == nil)
        }
        #expect(throws: (any Error).self) { try parse("<item>") }
        #expect(throws: (any Error).self) {
            try parse("<item><sparkle:version>2</sparkle:version><enclosure url=\"file:///tmp/App.zip\" /></item>")
        }
    }

    @Test func comparesBuildNumbersAndPersistsSparkleOnlyApps() throws {
        var app = TrackedApp(name: "Example", bundleIdentifier: "com.example.app",
            installedVersion: "2.0", applicationPath: "/Applications/Example.app",
            sparkleFeedURL: feed, installedBuildVersion: "199")
        app.availableRelease = try parse("""
        <item><sparkle:version>200</sparkle:version><sparkle:shortVersionString>2.0</sparkle:shortVersionString>
        <enclosure url="https://example.com/App.zip" /></item>
        """)
        #expect(app.hasUpdate)
        #expect(app.sourceLabel == "Sparkle")
        let restored = try JSONDecoder().decode(TrackedApp.self, from: JSONEncoder().encode(app))
        #expect(restored == app)
        #expect(restored.repository == nil)
        app.installedBuildVersion = "200"
        #expect(!app.hasUpdate)
    }

    @Test func respectsLegacyOSAndMinimumInstalledBuildRequirements() throws {
        let release = try parse("""
        <item><enclosure url="https://example.com/Future.dmg" sparkle:version="900"
        sparkle:minimumSystemVersion="99.0" /></item>
        <item><sparkle:version>800</sparkle:version><sparkle:maximumSystemVersion>10.0</sparkle:maximumSystemVersion>
        <enclosure url="https://example.com/Legacy.zip" /></item>
        <item><sparkle:version>700</sparkle:version><sparkle:minimumUpdateVersion>100</sparkle:minimumUpdateVersion>
        <enclosure url="https://example.com/NeedsUpgrade.zip" /></item>
        <item><sparkle:version>2</sparkle:version><enclosure url="https://example.com/App.pkg" /></item>
        """)
        #expect(release.version == "2")
        #expect(release.assets.first?.name == "App.pkg")
    }

    @Test func excludesOtherPlatformsAndExternalEntities() throws {
        let release = try parse("""
        <item><sparkle:version>99</sparkle:version><enclosure url="https://example.com/App.zip" sparkle:os="windows" /></item>
        <item><sparkle:version>88</sparkle:version><enclosure url="https://example.com/App-linux.zip" /></item>
        <item><sparkle:version>2</sparkle:version><enclosure url="https://example.com/App.dmg" /></item>
        """)
        #expect(release.version == "2")
        let xml = "<!DOCTYPE rss [<!ENTITY secret SYSTEM 'file:///etc/passwd'>]><rss><channel>&secret;</channel></rss>"
        #expect(throws: (any Error).self) {
            try SparkleAppcastParser.release(from: Data(xml.utf8), feedURL: feed, installedBuild: nil)
        }
    }

    private func parse(_ items: String) throws -> ReleaseInfo {
        let xml = "<rss xmlns:sparkle=\"http://www.andymatuschak.org/xml-namespaces/sparkle\"><channel>\(items)</channel></rss>"
        return try SparkleAppcastParser.release(from: Data(xml.utf8), feedURL: feed, installedBuild: "1")
    }
}
