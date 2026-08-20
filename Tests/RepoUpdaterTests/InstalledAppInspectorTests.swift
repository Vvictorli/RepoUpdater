import Foundation
import Testing
@testable import RepoUpdater

@Suite("本地应用信息")
struct InstalledAppInspectorTests {
    @Test("替换 Info.plist 后读取新版本而不是 Bundle 缓存")
    func readsUpdatedVersionFromDisk() throws {
        let root = FileManager.default.temporaryDirectory
            .appending(path: "RepoUpdaterTests-\(UUID().uuidString)")
        let application = root.appending(path: "Fixture.app")
        let contents = application.appending(path: "Contents")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        try writeInfo(version: "1.0.0", to: contents)
        #expect(try InstalledAppInspector.inspect(application).version == "1.0.0")

        try writeInfo(version: "2.0.0", to: contents)
        #expect(try InstalledAppInspector.inspect(application).version == "2.0.0")
    }

    private func writeInfo(version: String, to contents: URL) throws {
        let values: [String: Any] = [
            "CFBundleIdentifier": "com.example.fixture",
            "CFBundleName": "Fixture",
            "CFBundleShortVersionString": version
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: values, format: .xml, options: 0)
        try data.write(to: contents.appending(path: "Info.plist"), options: .atomic)
    }
}
