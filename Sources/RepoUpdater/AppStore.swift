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
    private let installer: UpdateInstaller
    @ObservationIgnored private var updateTasks: [UUID: Task<Void, Never>] = [:]

    init(
        repository: TrackedAppRepository = TrackedAppRepository(),
        exclusionRepository: DiscoveryExclusionRepository = DiscoveryExclusionRepository(),
        releaseService: GitHubReleaseService = GitHubReleaseService(),
        installer: UpdateInstaller = UpdateInstaller()
    ) {
        self.repository = repository
        self.exclusionRepository = exclusionRepository
        self.releaseService = releaseService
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

    func add(applicationURL: URL, repositoryInput: String) async throws {
        guard let githubRepository = GitHubRepository(input: repositoryInput) else {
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
            repository: githubRepository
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

    func check(_ id: UUID) async {
        guard let index = apps.firstIndex(where: { $0.id == id }),
              activity[id]?.isBusy != true else { return }
        activity[id] = .checking
        do {
            let release = try await releaseService.latestRelease(for: apps[index].repository)
            guard let currentIndex = apps.firstIndex(where: { $0.id == id }) else { return }
            apps[currentIndex].availableRelease = release
            apps[currentIndex].lastCheckedAt = .now
            activity[id] = .idle
            try persist()
        } catch {
            activity[id] = .failed(error.localizedDescription)
        }
    }

    func checkAll() async {
        for app in apps { await check(app.id) }
    }

    func refreshAllOnLaunch() async {
        refreshInstalledVersions()
        guard AppPreferences.refreshOnLaunch else { return }
        await checkAll()
    }

    func startUpdate(_ id: UUID, asset: ReleaseAsset) {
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
              app.hasUpdate else { return }
        let initialProgress = DownloadProgress(receivedBytes: 0, totalBytes: Int64(asset.byteCount))
        activity[id] = .downloading(initialProgress)
        do {
            if asset.isDownloadOnly {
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

    private func refreshInstalledVersions() {
        for index in apps.indices {
            guard let metadata = try? InstalledAppInspector.inspect(apps[index].applicationURL) else { continue }
            apps[index].name = metadata.name
            apps[index].installedVersion = metadata.version
        }
        do { try persist() } catch { globalMessage = error.localizedDescription }
    }
}
