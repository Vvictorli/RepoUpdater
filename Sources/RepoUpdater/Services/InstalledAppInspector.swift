import Foundation

enum InstalledAppInspector {
    struct AppMetadata: Sendable {
        let name: String
        let bundleIdentifier: String
        let version: String
        var buildVersion: String? = nil
        var sparkleFeedURL: URL? = nil
    }

    static func inspect(_ url: URL) throws -> AppMetadata {
        guard url.pathExtension.lowercased() == "app" else {
            throw AppError.invalidApplication
        }
        let infoURL = url.appending(path: "Contents/Info.plist")
        let data = try Data(contentsOf: infoURL)
        guard let values = try PropertyListSerialization.propertyList(
            from: data,
            format: nil
        ) as? [String: Any] else {
            throw AppError.invalidApplication
        }
        guard let identifier = values["CFBundleIdentifier"] as? String, !identifier.isEmpty else {
            throw AppError.missingBundleIdentifier
        }
        let name = (values["CFBundleDisplayName"] as? String)
            ?? (values["CFBundleName"] as? String)
            ?? url.deletingPathExtension().lastPathComponent
        let version = (values["CFBundleShortVersionString"] as? String)
            ?? (values["CFBundleVersion"] as? String)
            ?? "0"
        return AppMetadata(
            name: name, bundleIdentifier: identifier, version: version,
            buildVersion: values["CFBundleVersion"] as? String,
            sparkleFeedURL: (values["SUFeedURL"] as? String).flatMap(SparkleReleaseService.secureURL)
        )
    }
}
