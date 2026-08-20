import Foundation

struct GitHubReleaseService: Sendable {
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    func latestRelease(for repository: GitHubRepository) async throws -> ReleaseInfo {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "api.github.com"
        components.path = repository.releaseAPIPath
        guard let url = components.url else { throw AppError.invalidRepository }

        var request = URLRequest(url: url)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("RepoUpdater/1.0", forHTTPHeaderField: "User-Agent")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        GitHubTokenStore.authorize(&request)
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw AppError.invalidResponse }
        switch http.statusCode {
        case 200: break
        case 403: throw AppError.rateLimited
        case 404: throw AppError.releaseNotFound
        default: throw AppError.githubStatus(http.statusCode)
        }

        return try decodeRelease(data)
    }

    func decodeRelease(_ data: Data) throws -> ReleaseInfo {
        let decoded = try JSONDecoder.github.decode(GitHubRelease.self, from: data)
        let assets = AssetSelector.installableArchives(in: decoded.assets)
        guard let pageURL = URL(string: decoded.htmlURL), !assets.isEmpty else {
            throw AppError.compatibleAssetNotFound
        }
        return ReleaseInfo(
            version: decoded.tagName,
            title: decoded.name ?? decoded.tagName,
            pageURL: pageURL,
            publishedAt: decoded.publishedAt,
            assets: assets
        )
    }
}

private struct GitHubRelease: Decodable {
    let tagName: String
    let name: String?
    let htmlURL: String
    let publishedAt: Date?
    let assets: [GitHubAsset]

    enum CodingKeys: String, CodingKey {
        case name, assets
        case tagName = "tag_name"
        case htmlURL = "html_url"
        case publishedAt = "published_at"
    }
}

private struct GitHubAsset: Decodable {
    let name: String
    let browserDownloadURL: URL
    let size: Int

    enum CodingKeys: String, CodingKey {
        case name, size
        case browserDownloadURL = "browser_download_url"
    }
}

private enum AssetSelector {
    static func installableArchives(in assets: [GitHubAsset]) -> [ReleaseAsset] {
        assets
            .filter { isInstallableArchive($0.name) && !targetsOtherPlatform($0.name) }
            .sorted { score($0.name) > score($1.name) }
            .map {
                ReleaseAsset(name: $0.name, downloadURL: $0.browserDownloadURL, byteCount: $0.size)
            }
    }

    private static func isInstallableArchive(_ name: String) -> Bool {
        let value = name.lowercased()
        return [".dmg", ".zip", ".pkg", ".7z"].contains { value.hasSuffix($0) }
    }

    private static func targetsOtherPlatform(_ name: String) -> Bool {
        let tokens = name.lowercased().split { !$0.isLetter && !$0.isNumber }
        return tokens.contains { token in
            token == "linux" || token.hasPrefix("linux")
                || token == "windows" || token.hasPrefix("windows")
                || token == "ios" || token.hasPrefix("ios")
                || token == "android" || token.hasPrefix("android")
                || windowsAbbreviations.contains(token)
        }
    }

    private static let windowsAbbreviations: Set<Substring> = [
        "win", "win32", "win64", "winx64", "winarm64", "winamd64"
    ]

    private static func score(_ name: String) -> Int {
        let value = name.lowercased()
        // 文件扩展名已限定候选范围，平台词只用于轻微加权，不能盖过用户的架构偏好。
        var result = value.contains("mac") || value.contains("darwin") ? 3 : 0
        result += architectureScore(value, preference: AppPreferences.installArchitecture)
        if value.contains("symbols") || value.contains("debug") || value.contains("cli") { result -= 20 }
        return result
    }

    private static func architectureScore(
        _ value: String,
        preference: InstallArchitecturePreference
    ) -> Int {
        let resolved = preference == .automatic ? currentArchitecture : preference
        let isARM = value.contains("arm64") || value.contains("aarch64")
        let isIntel = value.contains("x86_64") || value.contains("intel") || value.contains("x64")
        let isUniversal = value.contains("universal")
        switch resolved {
        case .arm64: return isARM ? 14 : (isUniversal ? 10 : (isIntel ? -8 : 0))
        case .x86_64: return isIntel ? 14 : (isUniversal ? 10 : (isARM ? -8 : 0))
        case .universal: return isUniversal ? 16 : 0
        case .automatic: return 0
        }
    }

    private static var currentArchitecture: InstallArchitecturePreference {
#if arch(arm64)
        .arm64
#else
        .x86_64
#endif
    }
}

private extension JSONDecoder {
    static var github: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
