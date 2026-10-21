import Foundation
import Observation

@MainActor
@Observable
final class AppStore {
    enum Activity: Equatable {
        case idle
        case checking
        case downloading(DownloadProgress)
        case verifying
        case installing
        case cancelling
        case failed(String)

        var isBusy: Bool {
            switch self {
            case .checking, .downloading, .verifying, .installing, .cancelling: true
            default: false
            }
        }

        var isCancellable: Bool {
            switch self {
            case .downloading, .verifying: true
            default: false
            }
        }
    }

    private(set) var apps: [TrackedApp] = []
    var selection: UUID?
    var activity: [UUID: Activity] = [:]
    var globalMessage: String?

    private let repository: TrackedAppRepository
    private let exclusionRepository: DiscoveryExclusionRepository
    private let releaseService: GitHubReleaseService
    private let sparkleService: SparkleReleaseService
    private let installer: UpdateInstaller
    @ObservationIgnored private var updateTasks: [UUID: Task<Void, Never>] = [:]

    init(
        repository: TrackedAppRepository = TrackedAppRepository(),
        exclusionRepository: DiscoveryExclusionRepository = DiscoveryExclusionRepository(),
        releaseService: GitHubReleaseService = GitHubReleaseService(),
        installer: UpdateInstaller = UpdateInstaller(),
        sparkleService: SparkleReleaseService = SparkleReleaseService()
    ) {
        self.repository = repository
        self.exclusionRepository = exclusionRepository
        self.releaseService = releaseService
        self.sparkleService = sparkleService
        self.installer = installer
        do {
            apps = try repository.load()
            selection = apps.first?.id
        } catch {
            globalMessage = "无法读取应用列表：\(error.localizedDescription)"
        }
    }

    var selectedApp: TrackedApp? {
        apps.first { $0.id == selection }
    }

    var displayedApps: [TrackedApp] {
        apps.enumerated().sorted { left, right in
            if left.element.isPinned != right.element.isPinned {
                return left.element.isPinned
            }
            if left.element.hasUpdate != right.element.hasUpdate {
                return left.element.hasUpdate
            }
            return left.offset < right.offset
        }
        .map(\.element)
    }

    func add(applicationURL: URL, repositoryInput: String? = nil, sparkleFeedURL: URL? = nil) async throws {
        let githubRepository = repositoryInput.flatMap { GitHubRepository(input: $0) }
        guard githubRepository != nil || sparkleFeedURL != nil else {
            throw AppError.invalidRepository
        }
        let metadata = try InstalledAppInspector.inspect(applicationURL)
        guard !apps.contains(where: { $0.bundleIdentifier == metadata.bundleIdentifier }) else {
            throw AppError.installFailed("该应用已经在列表中。")
        }
        let app = TrackedApp(
            name: metadata.name,
            bundleIdentifier: metadata.bundleIdentifier,
            installedVersion: metadata.version,
            applicationPath: applicationURL.path,
            repository: githubRepository,
            sparkleFeedURL: sparkleFeedURL,
            installedBuildVersion: metadata.buildVersion
        )
        apps.append(app)
        selection = app.id
        try persist()
        await check(app.id)
    }

    func remove(_ id: UUID) {
        apps.removeAll { $0.id == id }
        activity[id] = nil
        if selection == id { selection = apps.first?.id }
        do { try persist() } catch { globalMessage = error.localizedDescription }
    }

    func togglePinned(_ id: UUID) {
        guard let index = apps.firstIndex(where: { $0.id == id }) else { return }
        apps[index].isPinned.toggle()
        do {
            try persist()
        } catch {
            apps[index].isPinned.toggle()
            globalMessage = "无法保存置顶状态：\(error.localizedDescription)"
        }
    }

    func excludeFromDiscovery(_ id: UUID) {
        guard let app = apps.first(where: { $0.id == id }) else { return }
        let originalApps = apps
        do {
            try exclusionRepository.add(ExcludedApplication(
                bundleIdentifier: app.bundleIdentifier,
                name: app.name
            ))
            apps.removeAll { $0.id == id }
            activity[id] = nil
            if selection == id { selection = apps.first?.id }
            try persist()
        } catch {
            apps = originalApps
            try? exclusionRepository.remove(app.bundleIdentifier)
            globalMessage = "无法排除应用：\(error.localizedDescription)"
        }
    }

    func setUpdateSource(_ source: UpdateSourcePreference, for id: UUID) async {
        guard let index = apps.firstIndex(where: { $0.id == id }),
              activity[id]?.isBusy != true, apps[index].updateSource != source else { return }
        let original = apps[index]
        if apps[index].repository == nil {
            apps[index].repository = original.availableRelease?.assets.lazy
                .compactMap { GitHubRepository.extract(fromGitHubURL: $0.downloadURL.absoluteString) }.first
        }
        apps[index].updateSource = source
        // 切换来源后不能继续展示或安装上一来源的缓存发布。
        apps[index].availableRelease = nil
        apps[index].lastCheckedAt = nil
        do { try persist() }
        catch {
            apps[index] = original
            globalMessage = "无法保存更新来源：\(error.localizedDescription)"
            return
        }
        await check(id)
    }

    func check(_ id: UUID) async {
        synchronizeInstalledApplications(only: id)
        guard let index = apps.firstIndex(where: { $0.id == id }),
              activity[id]?.isBusy != true else { return }
        activity[id] = .checking
        do {
            var app = apps[index]
            if app.repository == nil {
                app.repository = app.availableRelease?.assets.lazy
                    .compactMap { GitHubRepository.extract(fromGitHubURL: $0.downloadURL.absoluteString) }.first
            }
            let metadata = try? InstalledAppInspector.inspect(app.applicationURL)
            let feed = metadata?.sparkleFeedURL ?? app.sparkleFeedURL
            let release = try await resolveRelease(for: app, feed: feed, build: metadata?.buildVersion ?? app.installedBuildVersion)
            guard let currentIndex = apps.firstIndex(where: { $0.id == id }) else { return }
            apps[currentIndex].sparkleFeedURL = feed
            apps[currentIndex].repository = app.repository
            if let metadata {
                apps[currentIndex].installedVersion = metadata.version
                apps[currentIndex].installedBuildVersion = metadata.buildVersion
            }
            apps[currentIndex].availableRelease = release
            apps[currentIndex].lastCheckedAt = .now
            activity[id] = .idle
            try persist()
        } catch {
            activity[id] = .failed(error.localizedDescription)
        }
    }

    private func resolveRelease(for app: TrackedApp, feed: URL?, build: String?) async throws -> ReleaseInfo {
        if app.updateSource == .github {
            guard let repository = app.repository else { throw AppError.missingUpdateSource("GitHub 仓库") }
            return try await releaseService.latestRelease(for: repository)
        }
        if app.updateSource == .sparkle {
            guard let feed else { throw AppError.missingUpdateSource("Sparkle 更新地址（SUFeedURL）") }
            return try await sparkleService.latestRelease(feedURL: feed, installedBuild: build)
        }
        if let repository = app.repository {
            do { return try await releaseService.latestRelease(for: repository) }
            catch {
                try Task.checkCancellation()
                // 网络/限流不是“没有发布”，保留原结果并提示重试，避免来源抖动。
                guard let failure = error as? AppError, feed != nil else { throw error }
                switch failure {
                case .releaseNotFound, .compatibleAssetNotFound: break
                default: throw error
                }
            }
        }
        guard let feed else { throw AppError.compatibleAssetNotFound }
        return try await sparkleService.latestRelease(feedURL: feed, installedBuild: build)
    }

    func checkAll() async {
        for app in apps { await check(app.id) }
    }

    func refreshAllOnLaunch() async {
        synchronizeInstalledApplications()
        guard AppPreferences.refreshOnLaunch else { return }
        await checkAll()
    }

    func startUpdate(_ id: UUID, asset: ReleaseAsset) {
        synchronizeInstalledApplications(only: id)
        guard updateTasks[id] == nil else { return }
        updateTasks[id] = Task { [weak self] in
            await self?.performUpdate(id, asset: asset)
        }
    }

    func cancelUpdate(_ id: UUID) {
        guard activity[id]?.isCancellable == true else { return }
        activity[id] = .cancelling
        updateTasks[id]?.cancel()
    }

    private func performUpdate(_ id: UUID, asset: ReleaseAsset) async {
        defer { updateTasks[id] = nil }
        guard let app = apps.first(where: { $0.id == id }),
              app.availableRelease?.assets.contains(asset) == true,
              app.canDownloadRelease else { return }
        let initialProgress = DownloadProgress(receivedBytes: 0, totalBytes: Int64(asset.byteCount))
        activity[id] = .downloading(initialProgress)
        do {
            if asset.isDownloadOnly || app.requiresManualDownload {
                let destination = try await installer.saveDownload(
                    asset,
                    to: AppPreferences.downloadDirectoryURL
                ) { [weak self] event in
                    Task { @MainActor in self?.receive(event, for: id) }
                }
                activity[id] = .idle
                globalMessage = "已下载到：\(destination.path)"
                return
            }
            try await installer.install(asset, for: app) { [weak self] event in
                Task { @MainActor in self?.receive(event, for: id) }
            }
            let metadata = try InstalledAppInspector.inspect(app.applicationURL)
            guard let index = apps.firstIndex(where: { $0.id == id }) else { return }
            apps[index].installedVersion = metadata.version
            apps[index].installedBuildVersion = metadata.buildVersion
            apps[index].lastCheckedAt = .now
            activity[id] = .idle
            try persist()
        } catch {
            if Task.isCancelled || (error as? URLError)?.code == .cancelled {
                activity[id] = .idle
            } else {
                activity[id] = .failed(error.localizedDescription)
            }
        }
    }

    private func receive(_ event: UpdateEvent, for id: UUID) {
        guard activity[id]?.isBusy == true else { return }
        if case .cancelling = activity[id] { return }
        switch event {
        case .downloading(let progress): activity[id] = .downloading(progress)
        case .verifying: activity[id] = .verifying
        case .installing: activity[id] = .installing
        }
    }

    private func persist() throws {
        try repository.save(apps)
    }

    func synchronizeInstalledApplications(only targetID: UUID? = nil) {
        let originalApps = apps
        let missingIDs = Set(apps.filter {
            (targetID == nil || $0.id == targetID)
                && activity[$0.id]?.isBusy != true && updateTasks[$0.id] == nil
                && InstalledApplicationPresence.isConfirmedMissing($0.applicationURL)
        }.map(\.id))
        apps.removeAll { missingIDs.contains($0.id) }
        for index in apps.indices {
            guard targetID == nil || apps[index].id == targetID else { continue }
            guard activity[apps[index].id]?.isBusy != true else { continue }
            guard let metadata = try? InstalledAppInspector.inspect(apps[index].applicationURL) else { continue }
            apps[index].name = metadata.name
            apps[index].installedVersion = metadata.version
            apps[index].installedBuildVersion = metadata.buildVersion
        }
        guard apps != originalApps else { return }
        do { try persist() }
        catch {
            apps = originalApps
            globalMessage = "无法同步本地应用：\(error.localizedDescription)"
            return
        }
        for id in missingIDs { activity[id] = nil }
        if let selection, missingIDs.contains(selection) { self.selection = displayedApps.first?.id }
    }
}
