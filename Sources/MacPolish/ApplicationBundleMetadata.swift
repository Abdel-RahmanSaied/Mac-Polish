import CryptoKit
import Darwin
import Foundation

/// Fresh metadata for native Mac bundles, flat bundles and iOS apps wrapped for Apple silicon.
/// Scanning and removal share this resolver; Foundation's cached Bundle view is not an identity check.
struct ApplicationBundleMetadata {
    let identifier: String?
    let version: String?
    let displayName: String?
    let signature: String

    static func read(_ app: URL) -> Self? {
        let app = app.standardizedFileURL
        guard app.isFileURL, app.pathExtension.lowercased() == "app", TrashValidation.isUnredirected(app) else { return nil }
        let fm = FileManager.default
        let native = app.appending(path: "Contents/Info.plist")
        let flat = app.appending(path: "Info.plist")
        let plist: URL
        if fm.fileExists(atPath: native.path) {
            plist = native
        } else if fm.fileExists(atPath: flat.path) {
            plist = flat
        } else {
            let wrapper = app.appending(path: "Wrapper").standardizedFileURL
            guard TrashValidation.isUnredirected(wrapper) else { return nil }
            let alias = app.appending(path: "WrappedBundle")
            let wrapped: URL
            // The standard WrappedBundle link is allowed only when it resolves to a direct child of Wrapper.
            if (try? fm.attributesOfItem(atPath: alias.path)) != nil {
                wrapped = alias.resolvingSymlinksInPath().standardizedFileURL
            } else {
                let candidates = ((try? fm.contentsOfDirectory(at: wrapper, includingPropertiesForKeys: nil)) ?? [])
                    .filter { $0.pathExtension.lowercased() == "app" }
                guard candidates.count == 1 else { return nil }
                wrapped = candidates[0].standardizedFileURL
            }
            guard wrapped.pathExtension.lowercased() == "app", wrapped.deletingLastPathComponent().path == wrapper.path,
                  TrashValidation.isUnredirected(wrapped) else { return nil }
            plist = wrapped.appending(path: "Info.plist")
        }
        guard TrashValidation.isUnredirected(plist),
              let data = try? Data(contentsOf: plist),
              let info = (try? PropertyListSerialization.propertyList(from: data, options: [], format: nil)) as? [String: Any] else { return nil }
        var identity = stat()
        guard lstat(app.path, &identity) == 0 else { return nil }
        // Include the outer bundle's identity and metadata location, so an in-place update or wrapper switch
        // with the same displayed version is still rejected. Paths returned for removal remain the OUTER .app.
        let relative = String(plist.path.dropFirst(app.path.count))
        var hash = SHA256()
        hash.update(data: Data("\(identity.st_dev):\(identity.st_ino):\(relative)\u{0}".utf8))
        hash.update(data: data)
        return Self(identifier: info["CFBundleIdentifier"] as? String,
                    version: info["CFBundleShortVersionString"] as? String ?? info["CFBundleVersion"] as? String,
                    displayName: info["CFBundleDisplayName"] as? String ?? info["CFBundleName"] as? String,
                    signature: hash.finalize().map { String(format: "%02x", $0) }.joined())
    }
}
