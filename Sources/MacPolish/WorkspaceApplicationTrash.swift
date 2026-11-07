import AppKit
import Foundation
import Security

/// Uses the system's Finder-style Trash operation for a confirmed whole-app removal.
/// No shell commands, administrator credentials, permission changes or permanently privileged helper.
enum WorkspaceApplicationTrash {
    static func isAllowed(_ url: URL) -> Bool {
        let path = url.standardizedFileURL.path
        let roots = [URL(fileURLWithPath: "/Applications"),
                     FileManager.default.homeDirectoryForCurrentUser.appending(path: "Applications")]
        guard url.isFileURL, url.pathExtension.lowercased() == "app", TrashValidation.isUnredirected(url),
              roots.contains(where: { path.hasPrefix($0.standardizedFileURL.path + "/") }),
              let metadata = ApplicationBundleMetadata.read(url), let identifier = metadata.identifier,
              !identifier.isEmpty, identifier != "com.asaied.macpolish" else { return false }
        return true
    }

    /// Called by the uninstaller's background worker. The main queue remains free for system dialogs.
    static func move(_ url: URL) throws -> URL {
        guard !Thread.isMainThread, isAllowed(url) else {
            throw NSError(domain: "MacPolishApplicationTrash", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "Only a confirmed application in an Applications folder can use the system Trash operation."])
        }
        let reply = Reply()
        DispatchQueue.main.async {
            NSWorkspace.shared.recycle([url]) { moved, error in
                // An error can accompany partial success. The mapping is authoritative for this one item.
                if let entry = moved.first(where: { $0.key.standardizedFileURL.path == url.standardizedFileURL.path }) {
                    reply.finish(.success(entry.value))
                } else {
                    reply.finish(.failure(error ?? NSError(domain: "MacPolishApplicationTrash", code: 2,
                        userInfo: [NSLocalizedDescriptionKey: "macOS did not move the app to Trash. It remains selected; review App Management or use Show in Finder."])))
                }
            }
        }
        return try reply.wait()
    }

    static func isCancellation(_ error: NSError, depth: Int = 0) -> Bool {
        guard depth < 8 else { return false }
        if error.domain == NSCocoaErrorDomain && error.code == NSUserCancelledError { return true }
        if error.domain == NSOSStatusErrorDomain && error.code == -128 { return true } // userCanceledErr
        if error.domain == NSOSStatusErrorDomain && error.code == Int(errAuthorizationCanceled) { return true }
        return (error.userInfo[NSUnderlyingErrorKey] as? NSError).map { isCancellation($0, depth: depth + 1) } ?? false
    }

    private final class Reply: @unchecked Sendable {
        private let lock = NSLock()
        private let ready = DispatchSemaphore(value: 0)
        private var result: Result<URL, Error>?

        func finish(_ value: Result<URL, Error>) {
            lock.lock()
            guard result == nil else { lock.unlock(); return }
            result = value
            lock.unlock()
            ready.signal()
        }

        func wait() throws -> URL {
            ready.wait()
            lock.lock()
            let value = result!
            lock.unlock()
            return try value.get()
        }
    }
}
