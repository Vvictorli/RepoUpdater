import Foundation

enum InstallArchitecturePreference: String, CaseIterable, Identifiable, Sendable {
    case automatic
    case arm64
    case universal
    case x86_64

    var id: String { rawValue }

    var label: String {
        switch self {
        case .automatic: "自动（跟随当前 Mac）"
        case .arm64: "Apple Silicon（arm64 / aarch64）"
        case .universal: "通用（Universal）"
        case .x86_64: "Intel（x86_64）"
        }
    }
}

enum AppearancePreference: String, CaseIterable, Identifiable, Sendable {
    case automatic
    case light
    case dark

    var id: String { rawValue }
    var label: String {
        switch self {
        case .automatic: "自动"
        case .light: "浅色"
        case .dark: "深色"
        }
    }
}

enum AppPreferenceKeys {
    static let refreshOnLaunch = "refreshOnLaunch"
    static let installArchitecture = "installArchitecture"
    static let appearance = "appearance"
    static let showDockBadge = "showDockBadge"
    static let downloadDirectory = "downloadDirectory"
}

enum AppPreferences {
    static var refreshOnLaunch: Bool {
        guard UserDefaults.standard.object(forKey: AppPreferenceKeys.refreshOnLaunch) != nil else { return true }
        return UserDefaults.standard.bool(forKey: AppPreferenceKeys.refreshOnLaunch)
    }

    static var installArchitecture: InstallArchitecturePreference {
        guard let value = UserDefaults.standard.string(forKey: AppPreferenceKeys.installArchitecture),
              let preference = InstallArchitecturePreference(rawValue: value) else { return .automatic }
        return preference
    }

    static var appearance: AppearancePreference {
        guard let value = UserDefaults.standard.string(forKey: AppPreferenceKeys.appearance),
              let preference = AppearancePreference(rawValue: value) else { return .automatic }
        return preference
    }

    static var downloadDirectoryURL: URL {
        guard let path = UserDefaults.standard.string(forKey: AppPreferenceKeys.downloadDirectory),
              !path.isEmpty else { return defaultDownloadDirectoryURL }
        return URL(fileURLWithPath: path, isDirectory: true)
    }

    static var defaultDownloadDirectoryURL: URL {
        FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appending(path: "Downloads")
    }
}
