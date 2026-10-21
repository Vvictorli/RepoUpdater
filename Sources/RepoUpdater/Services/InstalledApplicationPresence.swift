import Foundation

enum InstalledApplicationPresence {
    static func isConfirmedMissing(_ url: URL) -> Bool {
        // 只有父目录可读取且明确没有此条目时才移除记录。
        // 权限错误、磁盘未挂载或损坏的 Info.plist 都不能当作卸载。
        let parent = url.deletingLastPathComponent()
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: parent, includingPropertiesForKeys: nil
        ) else { return false }
        return !entries.contains { $0.lastPathComponent == url.lastPathComponent }
    }
}
