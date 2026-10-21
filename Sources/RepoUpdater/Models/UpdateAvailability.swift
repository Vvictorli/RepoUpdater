import Foundation

enum UpdateAvailability {
    case unknown, current, updateAvailable, installedNewer, unverifiedPrerelease
}

extension TrackedApp {
    var updateAvailability: UpdateAvailability {
        guard let release = availableRelease else { return .unknown }
        if !usesSparkle && repository?.preferredReleaseTag != nil { return .updateAvailable }
        if (release.isPrerelease == true || VersionComparator.isPrerelease(release.version)),
           !VersionComparator.isPrerelease(installedVersion),
           VersionComparator.sameCore(release.version, installedVersion) {
            return .unverifiedPrerelease
        }
        if let build = release.sparkleBuildVersion, let installedBuildVersion,
           let order = VersionComparator.compare(build, installedBuildVersion), order != .orderedSame {
            return order == .orderedDescending ? .updateAvailable : .installedNewer
        }
        // 某些应用复用构建号；相同时继续比较用户看到的版本号。
        switch VersionComparator.compare(release.version, installedVersion) {
        case .orderedDescending: return .updateAvailable
        case .orderedAscending: return .installedNewer
        case .orderedSame: return .current
        case nil: return .unknown
        }
    }

    var canDownloadRelease: Bool { hasUpdate || updateAvailability == .unverifiedPrerelease }
    var requiresManualDownload: Bool { usesSparkle || updateAvailability == .unverifiedPrerelease }
}
