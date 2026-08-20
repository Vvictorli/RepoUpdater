import Foundation

final class ProgressDownloadOperation: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let destination: URL
    private let fallbackByteCount: Int64
    private let progressHandler: @Sendable (DownloadProgress) -> Void
    private var continuation: CheckedContinuation<URL, Error>?
    private var session: URLSession?
    private var response: URLResponse?
    private var downloadedFileURL: URL?
    private var lastReportedFraction = -1.0
    private let lock = NSLock()
    private var isCancelled = false

    init(
        destination: URL,
        expectedByteCount: Int64,
        progressHandler: @escaping @Sendable (DownloadProgress) -> Void
    ) {
        self.destination = destination
        self.fallbackByteCount = expectedByteCount
        self.progressHandler = progressHandler
    }

    func start(request: URLRequest) async throws -> URL {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                lock.lock()
                if isCancelled {
                    lock.unlock()
                    continuation.resume(throwing: CancellationError())
                    return
                }
                self.continuation = continuation
                let queue = OperationQueue()
                queue.maxConcurrentOperationCount = 1
                let session = URLSession(configuration: .default, delegate: self, delegateQueue: queue)
                self.session = session
                lock.unlock()
                session.downloadTask(with: request).resume()
            }
        } onCancel: {
            cancel()
        }
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        let total = totalBytesExpectedToWrite > 0 ? totalBytesExpectedToWrite : fallbackByteCount
        let progress = DownloadProgress(receivedBytes: totalBytesWritten, totalBytes: total)
        guard progress.fraction - lastReportedFraction >= 0.005 || progress.fraction == 1 else { return }
        lastReportedFraction = progress.fraction
        progressHandler(progress)
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        response = downloadTask.response
        do {
            try FileManager.default.moveItem(at: location, to: destination)
            downloadedFileURL = destination
        } catch {
            finish(with: .failure(error))
        }
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didCompleteWithError error: Error?
    ) {
        if let error {
            finish(with: .failure(error))
            return
        }
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              let downloadedFileURL else {
            finish(with: .failure(AppError.downloadFailed))
            return
        }
        progressHandler(DownloadProgress(receivedBytes: fallbackByteCount, totalBytes: fallbackByteCount))
        finish(with: .success(downloadedFileURL))
    }

    private func finish(with result: Result<URL, Error>) {
        lock.lock()
        guard let continuation else {
            lock.unlock()
            return
        }
        self.continuation = nil
        let activeSession = session
        session = nil
        lock.unlock()
        activeSession?.finishTasksAndInvalidate()
        continuation.resume(with: result)
    }

    private func cancel() {
        lock.lock()
        isCancelled = true
        let activeSession = session
        lock.unlock()
        activeSession?.invalidateAndCancel()
    }
}
