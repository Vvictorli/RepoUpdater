import Foundation
import Testing
@testable import RepoUpdater

struct InstalledApplicationSyncTests {
    @Test @MainActor func removesMissingRecordsAndUpdatesSelectionWithoutDeletingFiles() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let existingURL = root.appending(path: "Existing.app")
        try FileManager.default.createDirectory(at: existingURL, withIntermediateDirectories: true)
        let existing = app(existingURL)
        var missing = app(root.appending(path: "Deleted.app"))
        missing.availableRelease = ReleaseInfo(version: "2", title: "2",
            pageURL: URL(string: "https://example.com")!, publishedAt: nil, assets: [])
        let repository = TrackedAppRepository(fileURL: root.appending(path: "apps.json"))
        try repository.save([missing, existing])
        let store = AppStore(repository: repository)
        #expect(store.apps.filter(\.hasUpdate).count == 1)
        store.synchronizeInstalledApplications()
        #expect(store.apps.map(\.id) == [existing.id])
        #expect(store.selection == existing.id)
        #expect(store.apps.filter(\.hasUpdate).isEmpty)
        #expect(try repository.load().map(\.id) == [existing.id])
        #expect(FileManager.default.fileExists(atPath: existingURL.path))
    }

    @Test @MainActor func retainsBusyAndUnavailableDirectoryRecords() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let busy = app(root.appending(path: "Updating.app"))
        let unavailable = app(root.appending(path: "Unavailable/Example.app"))
        let repository = TrackedAppRepository(fileURL: root.appending(path: "apps.json"))
        try repository.save([busy, unavailable])
        let store = AppStore(repository: repository)
        store.activity[busy.id] = .installing
        store.synchronizeInstalledApplications()
        #expect(store.apps.count == 2)
        store.activity[busy.id] = .idle
        store.synchronizeInstalledApplications()
        #expect(store.apps.map(\.id) == [unavailable.id])
    }

    private func app(_ url: URL) -> TrackedApp {
        TrackedApp(name: url.lastPathComponent, bundleIdentifier: "test.\(UUID().uuidString)",
            installedVersion: "1", applicationPath: url.path)
    }
}
