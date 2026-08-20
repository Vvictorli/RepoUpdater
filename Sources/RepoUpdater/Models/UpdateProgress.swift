import Foundation

struct DownloadProgress: Equatable, Sendable {
    let receivedBytes: Int64
    let totalBytes: Int64

    var fraction: Double {
        guard totalBytes > 0 else { return 0 }
        return min(max(Double(receivedBytes) / Double(totalBytes), 0), 1)
    }

    var percentageText: String {
        fraction.formatted(.percent.precision(.fractionLength(0)))
    }

    var transferredText: String {
        let received = ByteCountFormatter.string(fromByteCount: receivedBytes, countStyle: .file)
        let total = ByteCountFormatter.string(fromByteCount: totalBytes, countStyle: .file)
        return "\(received) / \(total)"
    }
}

enum UpdateEvent: Sendable {
    case downloading(DownloadProgress)
    case verifying
    case installing
}
