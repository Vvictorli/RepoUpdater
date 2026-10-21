import Foundation

struct ExclusionInstallationIndex: Sendable {
    var installedIdentifiers: Set<String> = []
    var isComplete = true

    func isMissing(_ identifier: String) -> Bool {
        isComplete && !installedIdentifiers.contains(identifier)
    }

    static func scan(roots: [URL] = [
        URL(fileURLWithPath: "/Applications"),
        FileManager.default.homeDirectoryForCurrentUser.appending(path: "Applications")
    ]) -> Self {
        var result = Self()
        for root in roots {
            // 尚未创建的 ~/Applications 不算扫描失败；权限错误则保留未知状态。
            do { _ = try root.resourceValues(forKeys: [.isDirectoryKey]) }
            catch {
                let failure = error as NSError
                if failure.domain != NSCocoaErrorDomain || failure.code != NSFileReadNoSuchFileError {
                    result.isComplete = false
                }
                continue
            }
            guard let iterator = FileManager.default.enumerator(
                at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles],
                errorHandler: { _, _ in result.isComplete = false; return true }
            ) else { result.isComplete = false; continue }
            for case let url as URL in iterator where url.pathExtension.lowercased() == "app" {
                iterator.skipDescendants()
                let info = url.appending(path: "Contents/Info.plist")
                guard let data = try? Data(contentsOf: info),
                      let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
                      let identifier = plist["CFBundleIdentifier"] as? String else {
                    result.isComplete = false
                    continue
                }
                result.installedIdentifiers.insert(identifier)
            }
        }
        return result
    }
}
