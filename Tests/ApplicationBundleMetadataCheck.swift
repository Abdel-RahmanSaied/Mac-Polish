import AppKit
import Foundation

private final class BundleMoves: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [URL] = []
    func add(_ url: URL) { lock.lock(); storage.append(url); lock.unlock() }
    var urls: [URL] { lock.lock(); defer { lock.unlock() }; return storage }
}

@main
enum ApplicationBundleMetadataCheck {
    @MainActor static func main() async throws {
        let fm = FileManager.default
        let root = fm.homeDirectoryForCurrentUser.appending(path: "Library/Caches/MacPolish-bundle-layout-" + UUID().uuidString)
        let applications = root.appending(path: "Applications")
        try fm.createDirectory(at: applications, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        func write(_ plist: URL, id: String, version: String = "1.0", build: String = "1") throws {
            try fm.createDirectory(at: plist.deletingLastPathComponent(), withIntermediateDirectories: true)
            try PropertyListSerialization.data(fromPropertyList: ["CFBundleIdentifier": id, "CFBundleShortVersionString": version,
                "CFBundleVersion": build, "CFBundleName": id], format: .xml, options: 0).write(to: plist)
        }
        let native = applications.appending(path: "Native.app")
        let flat = applications.appending(path: "Flat.app")
        let wrapped = applications.appending(path: "Wrapped.app")
        let inner = wrapped.appending(path: "Wrapper/Inner.app")
        let fallback = applications.appending(path: "Fallback.app")
        try write(native.appending(path: "Contents/Info.plist"), id: "com.example.native")
        try write(flat.appending(path: "Info.plist"), id: "com.example.flat")
        try write(inner.appending(path: "Info.plist"), id: "com.example.wrapped")
        try fm.createSymbolicLink(atPath: wrapped.appending(path: "WrappedBundle").path, withDestinationPath: "Wrapper/Inner.app")
        try write(fallback.appending(path: "Wrapper/Only.app/Info.plist"), id: "com.example.fallback")
        let scanned = ApplicationScanner(roots: [applications]).scan()
        precondition(scanned.count == 4)
        for url in [native, flat, wrapped, fallback] {
            let item = scanned.first { $0.url.path == url.path }!
            precondition(item.bundleIdentifier != nil && item.version == "1.0" && item.metadataSignature != nil)
            precondition(ApplicationUninstaller.isUnchanged(item), "Fresh \(url.lastPathComponent) must not be falsely called changed")
        }
        let originalWrapped = scanned.first { $0.url.path == wrapped.path }!
        // Reproduces the original defect: this legitimate wrapped bundle has no native Mac Info.plist.
        precondition(!fm.fileExists(atPath: wrapped.appending(path: "Contents/Info.plist").path))
        let moved = BundleMoves()
        var selectedWrapped = originalWrapped
        selectedWrapped.isSelected = true
        let result = ApplicationUninstaller(applicationRoots: [applications],
            trashItem: { _ in preconditionFailure("Ownership requires the separate system capability") },
            administratorTrashItem: { moved.add($0) },
            applicationPreflight: { CleanupIssue(url: $0, kind: .ownership, detail: "fixture") }).remove([selectedWrapped])
        precondition(result.removedIDs == [selectedWrapped.id] && moved.urls.map(\.standardizedFileURL.path) == [wrapped.standardizedFileURL.path],
                     "Trash must receive the OUTER app, never its internal WrappedBundle link: \(result.failures)")

        // The guard remains effective for real updates, including builds with an unchanged display version.
        try write(inner.appending(path: "Info.plist"), id: "com.example.wrapped", build: "2")
        precondition(!ApplicationUninstaller.isUnchanged(originalWrapped), "Same-version build changes must be rejected")
        let refreshed = ApplicationScanner(roots: [applications]).scan().first { $0.url.path == wrapped.path }!
        precondition(ApplicationUninstaller.isUnchanged(refreshed), "Refresh must use fresh metadata rather than cached Bundle data")
        try write(inner.appending(path: "Info.plist"), id: "com.example.replaced", version: "2.0")
        precondition(!ApplicationUninstaller.isUnchanged(refreshed))
        let nativeRecord = scanned.first { $0.url.path == native.path }!
        try fm.moveItem(at: native, to: root.appending(path: "old-native.app"))
        try write(native.appending(path: "Contents/Info.plist"), id: "com.example.native")
        precondition(!ApplicationUninstaller.isUnchanged(nativeRecord), "A replacement bundle with identical metadata must still be rejected")

        // An internal wrapper link is supported; escaping or ambiguous links and redirected plists are not.
        let external = root.appending(path: "External.app")
        try write(external.appending(path: "Info.plist"), id: "com.example.external")
        let escape = applications.appending(path: "Escape.app")
        try fm.createDirectory(at: escape.appending(path: "Wrapper"), withIntermediateDirectories: true)
        try fm.createSymbolicLink(at: escape.appending(path: "WrappedBundle"), withDestinationURL: external)
        precondition(ApplicationBundleMetadata.read(escape) == nil)
        let ambiguous = applications.appending(path: "Ambiguous.app")
        try write(ambiguous.appending(path: "Wrapper/A.app/Info.plist"), id: "com.example.a")
        try write(ambiguous.appending(path: "Wrapper/B.app/Info.plist"), id: "com.example.b")
        precondition(ApplicationBundleMetadata.read(ambiguous) == nil)
        let redirected = applications.appending(path: "Redirected.app")
        try fm.createDirectory(at: redirected.appending(path: "Contents"), withIntermediateDirectories: true)
        try fm.createSymbolicLink(at: redirected.appending(path: "Contents/Info.plist"), withDestinationURL: external.appending(path: "Info.plist"))
        precondition(ApplicationBundleMetadata.read(redirected) == nil)

        // Read-only reproduction on the reported installed app. Never invokes Trash or changes its files.
        let dji = URL(fileURLWithPath: "/Applications/DJI Mimo.app")
        if fm.fileExists(atPath: dji.path) {
            guard let metadata = ApplicationBundleMetadata.read(dji) else { preconditionFailure("Reported DJI wrapper must resolve") }
            let item = ApplicationItem(id: UUID(), name: "DJI Mimo", url: dji, bundleIdentifier: metadata.identifier,
                version: metadata.version, size: 0, leftoverURLs: [], leftoverSize: 0, canRemove: true,
                isSelected: false, requiresAdministrator: true, metadataSignature: metadata.signature)
            precondition(metadata.identifier == "com.dji.mimo" && ApplicationUninstaller.isUnchanged(item))
            precondition(WorkspaceApplicationTrash.isAllowed(dji), "The system Trash scope must use the same wrapped metadata reader")
            print("PASS READ-ONLY: installed DJI Mimo identity validates; no deletion or administrator prompt requested")
        }
        print("PASS: native, flat and wrapped apps share fresh scan/removal metadata; whole outer bundle selected; updates/replacements and escaping/ambiguous links stay blocked")
        if ProcessInfo.processInfo.environment["MACPOLISH_WRAPPED_TRASH_E2E"] == "1" {
            _ = NSApplication.shared
            let outer = fm.homeDirectoryForCurrentUser.appending(path: "Applications/MacPolish-Wrapped-E2E-" + UUID().uuidString + ".app")
            try write(outer.appending(path: "Wrapper/Inner.app/Info.plist"), id: "com.example.wrapped-e2e")
            defer { try? fm.removeItem(at: outer) }
            try fm.createSymbolicLink(atPath: outer.appending(path: "WrappedBundle").path, withDestinationPath: "Wrapper/Inner.app")
            precondition(WorkspaceApplicationTrash.isAllowed(outer))
            let answer: Result<URL, Error> = await BackgroundWork.run {
                Result { try WorkspaceApplicationTrash.move(outer) }
            }
            let destination = try answer.get()
            defer {
                if fm.fileExists(atPath: destination.path) && !fm.fileExists(atPath: outer.path) {
                    try? fm.moveItem(at: destination, to: outer)
                    try? fm.removeItem(at: outer)
                }
            }
            precondition(!fm.fileExists(atPath: outer.path)
                         && fm.fileExists(atPath: destination.appending(path: "Wrapper/Inner.app/Info.plist").path),
                         "The system must move the entire wrapper, preserving its inner app")
            try fm.moveItem(at: destination, to: outer)
            precondition(ApplicationBundleMetadata.read(outer)?.identifier == "com.example.wrapped-e2e")
            print("PASS E2E: native system Trash moved and restored a complete user-owned wrapped app fixture; installed DJI Mimo was not modified")
        }
    }
}
