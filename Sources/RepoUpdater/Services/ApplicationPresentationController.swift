import AppKit

@MainActor
enum ApplicationPresentationController {
    static func applyDockPresentation() {
        NSApp.setActivationPolicy(.regular)
    }

    static func applyAppearance(_ rawValue: String) {
        let preference = AppearancePreference(rawValue: rawValue) ?? .automatic
        let appearance: NSAppearance? = switch preference {
        case .automatic: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
        NSApp.appearance = appearance
        for window in NSApp.windows {
            window.appearance = appearance
            window.contentView?.appearance = appearance
            window.displayIfNeeded()
        }
    }

    static func updateDockBadge(count: Int, enabled: Bool) {
        NSApp.dockTile.badgeLabel = enabled && count > 0 ? String(count) : nil
        NSApp.dockTile.display()
    }
}

final class RepoUpdaterApplicationDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        ApplicationPresentationController.applyAppearance(AppPreferences.appearance.rawValue)
        ApplicationPresentationController.applyDockPresentation()
    }
}
