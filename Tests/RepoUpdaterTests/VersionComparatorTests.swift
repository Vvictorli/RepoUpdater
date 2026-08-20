import AppKit
import Foundation
import Testing
@testable import RepoUpdater

@Suite("版本比较")
struct VersionComparatorTests {
    @Test("识别更高版本")
    func recognizesNewerVersion() {
        #expect(VersionComparator.isNewer("v2.1.0", than: "2.0.9"))
        #expect(VersionComparator.isNewer("1.10", than: "1.9.8"))
    }

    @Test("相同或更低版本不更新")
    func rejectsSameAndOlderVersions() {
        #expect(!VersionComparator.isNewer("v1.2.0", than: "1.2"))
        #expect(!VersionComparator.isNewer("1.1.9", than: "1.2.0"))
    }

    @Test("解析 GitHub 仓库输入")
    func parsesRepositoryInputs() {
        #expect(GitHubRepository(input: "owner/project")?.slug == "owner/project")
        #expect(GitHubRepository(input: "https://github.com/owner/project.git")?.slug == "owner/project")
        #expect(GitHubRepository(input: "owner/project")?.webURL.absoluteString == "https://github.com/owner/project")
        #expect(GitHubRepository(input: "not-a-repository") == nil)
        #expect(
            GitHubRepository.extract(fromGitHubURL: "https://github.com/owner/project/releases/latest")?.slug
                == "owner/project"
        )
        #expect(GitHubRepository(input: "owner/project")?.releaseAPIPath == "/repos/owner/project/releases/latest")
        #expect(
            GitHubRepository(input: "ghostty-org/ghostty")?.releaseAPIPath
                == "/repos/ghostty-org/ghostty/releases/tags/tip"
        )
    }

    @Test("仓库候选按名称和 Bundle ID 评分")
    func scoresRepositoryCandidate() {
        let metadata = InstalledAppInspector.AppMetadata(
            name: "Davit",
            bundleIdentifier: "com.wouterdebie.davit",
            version: "1.0"
        )
        let application = DiscoveredApplication(metadata: metadata, url: URL(fileURLWithPath: "/Davit.app"))
        let candidate = RepositorySearchItem(
            name: "davit",
            fullName: "wouterdebie/davit",
            owner: .init(login: "wouterdebie"),
            description: "A macOS application",
            stargazersCount: 500
        )
        let score = RepositoryMatcher.score(candidate: candidate, app: application)
        #expect(score == 95)
        #expect(RepositoryMatcher.confidence(for: score) == .high)
        #expect(RepositoryMatcher.searchTerm("Cockpit Tools") == "cockpit-tools")
    }

    @Test("手动指定仓库后自动选中应用")
    func selectsApplicationAfterManualMatch() {
        var application = DiscoveredApplication(
            metadata: .init(name: "Example", bundleIdentifier: "com.example.app", version: "1"),
            url: URL(fileURLWithPath: "/Applications/Example.app")
        )
        let match = RepositoryMatch(
            repository: GitHubRepository(input: "owner/example")!,
            confidence: .high,
            score: 100,
            source: .manual,
            hasCompatibleRelease: false
        )

        application.applyManualMatch(match)

        #expect(application.isSelected)
        #expect(application.match?.repository.slug == "owner/example")
    }

    @Test("展示版本号时移除 tag 的 v 前缀")
    func formatsReleaseVersion() {
        let asset = ReleaseAsset(
            name: "App.dmg",
            downloadURL: URL(string: "https://example.com/App.dmg")!,
            byteCount: 1
        )
        let release = ReleaseInfo(
            version: "v2.1.0",
            title: "Version 2",
            pageURL: URL(string: "https://example.com")!,
            publishedAt: nil,
            assets: [asset]
        )
        #expect(release.displayVersion == "2.1.0")
    }

    @Test("Ghostty tip 作为滚动更新通道")
    func treatsGhosttyTipAsRollingRelease() {
        let repository = GitHubRepository(input: "ghostty-org/ghostty")!
        var app = TrackedApp(
            name: "Ghostty",
            bundleIdentifier: "com.mitchellh.ghostty",
            installedVersion: "1.2.0",
            applicationPath: "/Applications/Ghostty.app",
            repository: repository
        )
        app.availableRelease = ReleaseInfo(
            version: "tip",
            title: "Ghostty Tip",
            pageURL: URL(string: "https://github.com/ghostty-org/ghostty/releases/tag/tip")!,
            publishedAt: nil,
            assets: []
        )
        #expect(app.hasUpdate)
    }

    @Test("列出自动安装和仅下载的 Release 资源")
    func parsesInstallableArchives() throws {
        let json = """
        {
          "tag_name": "v2.0.0",
          "name": "Version 2",
          "html_url": "https://github.com/owner/project/releases/tag/v2.0.0",
          "published_at": "2026-08-20T00:00:00Z",
          "assets": [
            {"name":"Project-intel.dmg","browser_download_url":"https://example.com/intel.dmg","size":20},
            {"name":"Project-arm64.dmg","browser_download_url":"https://example.com/arm64.dmg","size":10},
            {"name":"Project-universal.zip","browser_download_url":"https://example.com/universal.zip","size":15},
            {"name":"Project.pkg","browser_download_url":"https://example.com/Project.pkg","size":30},
            {"name":"Project.7z","browser_download_url":"https://example.com/Project.7z","size":25},
            {"name":"Project-darwin-universal.zip","browser_download_url":"https://example.com/darwin.zip","size":18},
            {"name":"Project-linux-x64.zip","browser_download_url":"https://example.com/linux.zip","size":18},
            {"name":"Project-windows-x64.zip","browser_download_url":"https://example.com/windows.zip","size":18},
            {"name":"Project-win64.zip","browser_download_url":"https://example.com/win64.zip","size":18},
            {"name":"Project-ios.zip","browser_download_url":"https://example.com/ios.zip","size":18},
            {"name":"Project-android-arm64.7z","browser_download_url":"https://example.com/android.7z","size":18},
            {"name":"checksums.txt","browser_download_url":"https://example.com/checksums.txt","size":1}
          ]
        }
        """
        let release = try GitHubReleaseService().decodeRelease(Data(json.utf8))
        #expect(release.assets.count == 6)
        #expect(release.assets.contains { $0.name.hasSuffix(".zip") })
        #expect(release.assets.contains { $0.name == "Project-darwin-universal.zip" })
        let names = release.assets.map(\.name)
        #expect(!names.contains("Project-linux-x64.zip"))
        #expect(!names.contains("Project-windows-x64.zip"))
        #expect(!names.contains("Project-win64.zip"))
        #expect(!names.contains("Project-ios.zip"))
        #expect(!names.contains("Project-android-arm64.7z"))
        #expect(release.assets.first { $0.name.hasSuffix(".pkg") }?.isDownloadOnly == true)
        #expect(release.assets.first { $0.name.hasSuffix(".7z") }?.isDownloadOnly == true)
        #expect(release.assets.first { $0.name.hasSuffix(".dmg") }?.isDownloadOnly == false)
#if arch(arm64)
        #expect(release.recommendedAsset?.name == "Project-arm64.dmg")
        #expect(names.firstIndex(of: "Project-intel.dmg")! > names.firstIndex(of: "Project-universal.zip")!)
#endif
    }

    @Test("下载进度限制在有效范围")
    func clampsDownloadProgress() {
        #expect(DownloadProgress(receivedBytes: 50, totalBytes: 100).fraction == 0.5)
        #expect(DownloadProgress(receivedBytes: 150, totalBytes: 100).fraction == 1)
        #expect(DownloadProgress(receivedBytes: 10, totalBytes: 0).fraction == 0)
    }

    @Test("扫描进度计算百分比")
    func calculatesDiscoveryProgress() {
        let progress = DiscoveryProgress(completed: 26, total: 129, matched: 4, currentApplication: "Cockpit Tools")
        #expect(progress.percentage == 20)
        #expect(progress.fraction > 0.2)
        #expect(DiscoveryProgress(completed: 1, total: 0, matched: 0, currentApplication: nil).fraction == 0)
    }

    @Test("保存并恢复扫描排除项")
    func persistsDiscoveryExclusions() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = DiscoveryExclusionRepository(fileURL: directory.appending(path: "excluded.json"))
        let metadata = InstalledAppInspector.AppMetadata(
            name: "Commercial App",
            bundleIdentifier: "com.example.commercial",
            version: "1.0"
        )
        let application = DiscoveredApplication(metadata: metadata, url: URL(fileURLWithPath: "/Commercial.app"))

        try repository.add(application)
        #expect(try repository.load() == [ExcludedApplication(
            bundleIdentifier: "com.example.commercial",
            name: "Commercial App"
        )])
        try repository.remove(application.bundleIdentifier)
        #expect(try repository.load().isEmpty)
    }

    @Test("批量保存扫描排除项")
    func persistsBatchExclusions() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = DiscoveryExclusionRepository(fileURL: directory.appending(path: "excluded.json"))
        let applications = ["First", "Second"].map { name in
            DiscoveredApplication(
                metadata: .init(name: name, bundleIdentifier: "com.example.\(name.lowercased())", version: "1"),
                url: URL(fileURLWithPath: "/\(name).app")
            )
        }
        try repository.add(applications)
        #expect(try repository.load().count == 2)
    }

    @Test("正在管理的应用可排除并停止管理")
    @MainActor
    func excludesTrackedApplication() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let trackedRepository = TrackedAppRepository(fileURL: directory.appending(path: "apps.json"))
        let exclusionRepository = DiscoveryExclusionRepository(
            fileURL: directory.appending(path: "excluded.json")
        )
        let app = TrackedApp(
            name: "Example",
            bundleIdentifier: "com.example.app",
            installedVersion: "1.0",
            applicationPath: "/Applications/Example.app",
            repository: GitHubRepository(input: "owner/example")!
        )
        try trackedRepository.save([app])
        let store = AppStore(
            repository: trackedRepository,
            exclusionRepository: exclusionRepository
        )

        store.excludeFromDiscovery(app.id)

        #expect(store.apps.isEmpty)
        #expect(try trackedRepository.load().isEmpty)
        #expect(try exclusionRepository.load() == [ExcludedApplication(
            bundleIdentifier: app.bundleIdentifier,
            name: app.name
        )])
    }

    @Test("提供全部安装包架构偏好")
    func exposesArchitecturePreferences() {
        #expect(InstallArchitecturePreference.allCases.map(\.rawValue) == [
            "automatic", "arm64", "universal", "x86_64"
        ])
    }

    @Test("提供中文外观选项")
    func exposesPresentationPreferences() {
        #expect(AppearancePreference.allCases.map(\.label) == ["自动", "浅色", "深色"])
    }

    @Test("启动时保留上次检查到的更新状态")
    @MainActor
    func preservesCachedReleaseOnLaunch() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = TrackedAppRepository(fileURL: directory.appending(path: "apps.json"))
        var app = TrackedApp(
            name: "Example",
            bundleIdentifier: "com.example.app",
            installedVersion: "1.0.0",
            applicationPath: "/Applications/Example.app",
            repository: GitHubRepository(input: "owner/example")!
        )
        app.availableRelease = ReleaseInfo(
            version: "2.0.0",
            title: "2.0.0",
            pageURL: URL(string: "https://github.com/owner/example/releases/tag/2.0.0")!,
            publishedAt: nil,
            assets: []
        )
        try repository.save([app])

        let store = AppStore(repository: repository)

        #expect(store.apps.first?.hasUpdate == true)
    }

    @Test("应用始终使用程序坞显示策略")
    @MainActor
    func appliesDockActivationPolicy() {
        let application = NSApplication.shared
        let originalPolicy = application.activationPolicy()
        defer { application.setActivationPolicy(originalPolicy) }

        ApplicationPresentationController.applyDockPresentation()

        #expect(application.activationPolicy() == .regular)
    }

    @Test("自动外观会清除强制深色模式")
    @MainActor
    func clearsForcedAppearanceForAutomaticMode() {
        let application = NSApplication.shared
        defer { application.appearance = nil }
        ApplicationPresentationController.applyAppearance(AppearancePreference.dark.rawValue)
        #expect(application.appearance?.name == .darkAqua)

        ApplicationPresentationController.applyAppearance(AppearancePreference.automatic.rawValue)

        #expect(application.appearance == nil)
    }
}
