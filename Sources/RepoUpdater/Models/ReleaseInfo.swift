import Foundation

struct ReleaseInfo: Codable, Hashable, Sendable {
    let version: String
    let title: String
    let pageURL: URL
    let publishedAt: Date?
    let assets: [ReleaseAsset]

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

    var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: Int64(byteCount), countStyle: .file)
    }

    var isDownloadOnly: Bool {
        ["pkg", "7z"].contains(downloadURL.pathExtension.lowercased())
            || ["pkg", "7z"].contains(URL(fileURLWithPath: name).pathExtension.lowercased())
    }
}

enum VersionComparator {
    static func isNewer(_ candidate: String, than installed: String) -> Bool {
        let candidateParts = numericParts(candidate)
        let installedParts = numericParts(installed)
        let count = max(candidateParts.count, installedParts.count)
        for index in 0..<count {
            let left = index < candidateParts.count ? candidateParts[index] : 0
            let right = index < installedParts.count ? installedParts[index] : 0
            if left != right { return left > right }
        }
        return false
    }

    private static func numericParts(_ version: String) -> [Int] {
        let normalized = version.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
        return normalized.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
    }
}
