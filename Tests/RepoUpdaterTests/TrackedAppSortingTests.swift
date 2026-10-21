import Foundation
import Testing
@testable import RepoUpdater

@Suite("管理列表排序")
struct TrackedAppSortingTests {
    @Test("置顶优先，其次按更新状态排序")
    @MainActor
    func sortsPinnedAppsBeforeUpdates() throws {
        let repository = temporaryRepository()
        var pinnedCurrent = makeApp("置顶旧版", version: "2.0")
        pinnedCurrent.isPinned = true
        var pinnedUpdate = makeApp("置顶更新", version: "1.0")
        pinnedUpdate.isPinned = true
        pinnedUpdate.availableRelease = release(version: "2.0")
        var update = makeApp("普通更新", version: "1.0")
        update.availableRelease = release(version: "2.0")
        let current = makeApp("普通旧版", version: "2.0")
        try repository.save([current, update, pinnedCurrent, pinnedUpdate])

        let store = AppStore(repository: repository)

        #expect(store.displayedApps.map(\.name) == ["置顶更新", "置顶旧版", "普通更新", "普通旧版"])
    }

    @Test("切换置顶后持久保存")
    @MainActor
    func persistsPinState() throws {
        let repository = temporaryRepository()
        let app = makeApp("Example", version: "1.0")
        try repository.save([app])
        let store = AppStore(repository: repository)

        store.togglePinned(app.id)

        #expect(store.apps.first?.isPinned == true)
        #expect(try repository.load().first?.isPinned == true)
    }

    @Test("旧版应用数据默认不置顶")
    func decodesLegacyDataWithoutPinField() throws {
        let fileURL = temporaryFileURL()
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let json = """
        [{
          "id":"00000000-0000-0000-0000-000000000001",
          "name":"Legacy",
          "bundleIdentifier":"com.example.legacy",
          "installedVersion":"1.0",
          "applicationPath":"/Applications/Legacy.app",
          "repository":{"owner":"owner","name":"legacy"}
        }]
        """
        try Data(json.utf8).write(to: fileURL)

        let apps = try TrackedAppRepository(fileURL: fileURL).load()

        #expect(apps.first?.isPinned == false)
    }

    private func temporaryRepository() -> TrackedAppRepository {
        TrackedAppRepository(fileURL: temporaryFileURL())
    }

    private func temporaryFileURL() -> URL {
        FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString)
            .appending(path: "apps.json")
    }

    private func makeApp(_ name: String, version: String) -> TrackedApp {
        TrackedApp(
            name: name,
            bundleIdentifier: "com.example.\(name)",
            installedVersion: version,
            applicationPath: "/Applications/\(name).app",
            repository: GitHubRepository(input: "owner/\(name)")!
        )
    }

    private func release(version: String) -> ReleaseInfo {
        ReleaseInfo(
            version: version,
            title: version,
            pageURL: URL(string: "https://github.com/owner/app/releases/tag/\(version)")!,
            publishedAt: nil,
            assets: []
        )
    }
}
