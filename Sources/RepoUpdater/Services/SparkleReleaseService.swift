import Foundation

struct SparkleReleaseService: Sendable {
    let session: URLSession
    private static let maximumFeedBytes = 2 * 1024 * 1024

    init(session: URLSession = .shared) { self.session = session }

    static func secureURL(_ value: String) -> URL? {
        guard let url = URL(string: value.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.scheme?.lowercased() == "https", url.host != nil,
              url.user == nil, url.password == nil else { return nil }
        return url
    }

    func latestRelease(feedURL: URL, installedBuild: String?) async throws -> ReleaseInfo {
        guard Self.secureURL(feedURL.absoluteString) != nil else { throw SparkleError.insecureFeed }
        var request = URLRequest(url: feedURL, timeoutInterval: 12)
        request.setValue("application/rss+xml, application/xml, text/xml", forHTTPHeaderField: "Accept")
        request.setValue("RepoUpdater/1.0", forHTTPHeaderField: "User-Agent")
        // 第三方 appcast 不携带 GitHub Access Token。
        let (bytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              let finalURL = http.url, Self.secureURL(finalURL.absoluteString) != nil else {
            throw SparkleError.invalidFeed
        }
        guard response.expectedContentLength <= Self.maximumFeedBytes else { throw SparkleError.invalidFeed }
        var data = Data()
        for try await byte in bytes {
            guard data.count < Self.maximumFeedBytes else { throw SparkleError.invalidFeed }
            data.append(byte)
        }
        try Task.checkCancellation()
        return try SparkleAppcastParser.release(from: data, feedURL: finalURL, installedBuild: installedBuild)
    }
}

enum SparkleError: LocalizedError {
    case insecureFeed, invalidFeed, noCompatibleRelease

    var errorDescription: String? {
        switch self {
        case .insecureFeed: "Sparkle 更新源需要使用不含账号密码的 HTTPS 地址。"
        case .invalidFeed: "无法读取有效的 Sparkle 更新源，请重试或在原应用中检查更新。"
        case .noCompatibleRelease: "Sparkle 更新源中没有适合当前 Mac 的正式版完整安装包。"
        }
    }
}
