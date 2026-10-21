import Foundation

struct ReleaseInfo: Codable, Hashable, Sendable {
    let version: String
    let title: String
    let pageURL: URL
    let publishedAt: Date?
    let assets: [ReleaseAsset]
    var sparkleBuildVersion: String? = nil
    var isPrerelease: Bool? = nil

    var recommendedAsset: ReleaseAsset? { assets.first }
    var displayVersion: String {
        guard let first = version.first, first == "v" || first == "V" else { return version }
        return String(version.dropFirst())
    }
}

struct ReleaseAsset: Codable, Hashable, Sendable {
    let name: String
    let downloadURL: URL
    let byteCount: Int
    var requiresManualInstallation: Bool? = nil

    var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: Int64(byteCount), countStyle: .file)
    }

    var isDownloadOnly: Bool {
        requiresManualInstallation == true
            || ["pkg", "7z"].contains(downloadURL.pathExtension.lowercased())
            || ["pkg", "7z"].contains(URL(fileURLWithPath: name).pathExtension.lowercased())
    }
}
