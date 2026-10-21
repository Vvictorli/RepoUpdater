import Foundation
import Testing
@testable import RepoUpdater

struct ExclusionInstallationIndexTests {
    @Test func identifiesNestedRenamedAppsAndCleansOnlyMissingRecords() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let contents = root.appending(path: "Utilities/Renamed.app/Contents")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let plist = try PropertyListSerialization.data(fromPropertyList: ["CFBundleIdentifier": "test.installed"],
            format: .xml, options: 0)
        try plist.write(to: contents.appending(path: "Info.plist"))
        let repository = DiscoveryExclusionRepository(fileURL: root.appending(path: "exclusions.json"))
        try repository.add([
            ExcludedApplication(bundleIdentifier: "test.installed", name: "Old name"),
            ExcludedApplication(bundleIdentifier: "test.deleted", name: "Deleted")
        ])
        let index = ExclusionInstallationIndex.scan(roots: [root])
        #expect(index.isComplete)
        #expect(!index.isMissing("test.installed"))
        #expect(index.isMissing("test.deleted"))
        #expect(try repository.load().count == 2)
        try repository.removeMissing(using: index)
        #expect(try repository.load().map(\.bundleIdentifier) == ["test.installed"])
        #expect(FileManager.default.fileExists(atPath: contents.path))
    }

    @Test func incompleteScanCannotCleanRecords() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root.appending(path: "Broken.app"), withIntermediateDirectories: true)
        let repository = DiscoveryExclusionRepository(fileURL: root.appending(path: "exclusions.json"))
        try repository.add(ExcludedApplication(bundleIdentifier: "test.unknown", name: "Unknown"))
        let index = ExclusionInstallationIndex.scan(roots: [root])
        #expect(!index.isComplete)
        #expect(!index.isMissing("test.unknown"))
        try repository.removeMissing(using: index)
        #expect(try repository.load().count == 1)
    }
}
