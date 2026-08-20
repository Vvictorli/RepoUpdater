import Foundation

actor UpdateInstaller {
    private let fileManager = FileManager.default

    func install(
        _ asset: ReleaseAsset,
        for app: TrackedApp,
        progress: @escaping @Sendable (UpdateEvent) -> Void
    ) async throws {
        let workspace = fileManager.temporaryDirectory
            .appending(path: "RepoUpdater-\(UUID().uuidString)", directoryHint: .isDirectory)
        try fileManager.createDirectory(at: workspace, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: workspace) }

        let archive = try await download(asset, into: workspace, progress: progress)
        try Task.checkCancellation()
        progress(.verifying)
        let candidate = try extractApplication(from: archive, into: workspace)
        try Task.checkCancellation()
        let metadata = try InstalledAppInspector.inspect(candidate)
        guard metadata.bundleIdentifier == app.bundleIdentifier else {
            throw AppError.bundleIdentifierMismatch(
                expected: app.bundleIdentifier,
                actual: metadata.bundleIdentifier
            )
        }
        try CodeSignatureVerifier.validate(candidate: candidate, replacing: app.applicationURL)
        try Task.checkCancellation()
        progress(.installing)
        try replaceApplication(at: app.applicationURL, with: candidate, workspace: workspace)
    }

    func saveDownload(
        _ asset: ReleaseAsset,
        to directory: URL,
        progress: @escaping @Sendable (UpdateEvent) -> Void
    ) async throws -> URL {
        let workspace = fileManager.temporaryDirectory
            .appending(path: "RepoUpdater-\(UUID().uuidString)", directoryHint: .isDirectory)
        try fileManager.createDirectory(at: workspace, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: workspace) }
        let archive = try await download(asset, into: workspace, progress: progress)
        try Task.checkCancellation()
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let destination = availableDestination(for: asset.name, in: directory)
        try fileManager.copyItem(at: archive, to: destination)
        return destination
    }

    private func download(
        _ asset: ReleaseAsset,
        into workspace: URL,
        progress: @escaping @Sendable (UpdateEvent) -> Void
    ) async throws -> URL {
        var request = URLRequest(url: asset.downloadURL)
        request.setValue("RepoUpdater/1.0", forHTTPHeaderField: "User-Agent")
        let destination = workspace.appending(path: asset.name)
        let operation = ProgressDownloadOperation(
            destination: destination,
            expectedByteCount: Int64(asset.byteCount)
        ) { value in
            progress(.downloading(value))
        }
        return try await operation.start(request: request)
    }

    private func availableDestination(for filename: String, in directory: URL) -> URL {
        let original = directory.appending(path: filename)
        guard fileManager.fileExists(atPath: original.path) else { return original }
        let fileURL = URL(fileURLWithPath: filename)
        let stem = fileURL.deletingPathExtension().lastPathComponent
        let extensionName = fileURL.pathExtension
        for index in 2...999 {
            let suffix = extensionName.isEmpty ? "" : ".\(extensionName)"
            let candidate = directory.appending(path: "\(stem) (\(index))\(suffix)")
            if !fileManager.fileExists(atPath: candidate.path) { return candidate }
        }
        return directory.appending(path: "\(UUID().uuidString)-\(filename)")
    }

    private func extractApplication(from archive: URL, into workspace: URL) throws -> URL {
        let extraction = workspace.appending(path: "extracted", directoryHint: .isDirectory)
        try fileManager.createDirectory(at: extraction, withIntermediateDirectories: true)
        switch archive.pathExtension.lowercased() {
        case "zip":
            let result = try ProcessRunner.run(
                "/usr/bin/ditto",
                arguments: ["-x", "-k", archive.path, extraction.path]
            )
            guard result.status == 0 else { throw AppError.archiveInvalid }
        case "dmg":
            try extractDiskImage(archive, into: extraction)
        default:
            throw AppError.archiveInvalid
        }
        return try findApplication(in: extraction)
    }

    private func extractDiskImage(_ archive: URL, into extraction: URL) throws {
        let mount = extraction.appending(path: "mount", directoryHint: .isDirectory)
        try fileManager.createDirectory(at: mount, withIntermediateDirectories: true)
        let attach = try ProcessRunner.run(
            "/usr/bin/hdiutil",
            arguments: ["attach", archive.path, "-nobrowse", "-readonly", "-mountpoint", mount.path]
        )
        guard attach.status == 0 else { throw AppError.archiveInvalid }
        defer { _ = try? ProcessRunner.run("/usr/bin/hdiutil", arguments: ["detach", mount.path, "-force"]) }
        let app = try findApplication(in: mount)
        let copied = extraction.appending(path: app.lastPathComponent)
        try fileManager.copyItem(at: app, to: copied)
    }

    private func findApplication(in directory: URL) throws -> URL {
        let keys: [URLResourceKey] = [.isDirectoryKey, .isPackageKey]
        let options: FileManager.DirectoryEnumerationOptions = [.skipsHiddenFiles]
        guard let enumerator = fileManager.enumerator(
            at: directory,
            includingPropertiesForKeys: keys,
            options: options
        ) else { throw AppError.archiveInvalid }
        for case let url as URL in enumerator where url.pathExtension.lowercased() == "app" {
            enumerator.skipDescendants()
            return url
        }
        throw AppError.archiveInvalid
    }

    private func replaceApplication(at destination: URL, with source: URL, workspace: URL) throws {
        let backup = workspace.appending(path: "backup.app")
        do {
            try fileManager.copyItem(at: destination, to: backup)
            try fileManager.removeItem(at: destination)
            do {
                try fileManager.copyItem(at: source, to: destination)
            } catch {
                try? fileManager.removeItem(at: destination)
                try? fileManager.copyItem(at: backup, to: destination)
                throw error
            }
        } catch let error as CocoaError where error.code == .fileWriteNoPermission {
            try privilegedReplace(destination: destination, source: source, backup: backup)
        } catch {
            throw AppError.installFailed(error.localizedDescription)
        }
    }

    private func privilegedReplace(destination: URL, source: URL, backup: URL) throws {
        let script = """
        set sourcePath to \"\(appleScriptEscape(source.path))\"
        set destinationPath to \"\(appleScriptEscape(destination.path))\"
        set backupPath to \"\(appleScriptEscape(backup.path))\"
        set restoreText to \"/bin/rm -rf \" & quoted form of destinationPath & \"; /usr/bin/ditto \" & quoted form of backupPath & \" \" & quoted form of destinationPath & \"; exit 1\"
        set installText to \"/usr/bin/ditto \" & quoted form of sourcePath & \" \" & quoted form of destinationPath & \" || (\" & restoreText & \")\"
        set commandText to \"/usr/bin/ditto \" & quoted form of destinationPath & \" \" & quoted form of backupPath & \" && /bin/rm -rf \" & quoted form of destinationPath & \" && (\" & installText & \")\"
        do shell script commandText with administrator privileges
        """
        let result = try ProcessRunner.run("/usr/bin/osascript", arguments: ["-e", script])
        guard result.status == 0 else {
            if result.output.contains("User canceled") { throw AppError.updateCancelled }
            throw AppError.installFailed(result.output.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    private func appleScriptEscape(_ value: String) -> String {
        value.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }
}
