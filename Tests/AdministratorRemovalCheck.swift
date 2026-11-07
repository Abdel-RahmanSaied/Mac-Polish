import AppKit
import Foundation
import Security

private final class RemovalCalls: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [URL] = []
    func add(_ url: URL) { lock.lock(); values.append(url); lock.unlock() }
    var all: [URL] { lock.lock(); defer { lock.unlock() }; return values }
}

@main
enum AdministratorRemovalCheck {
    @MainActor static func main() async throws {
        let fm = FileManager.default
        let root = fm.homeDirectoryForCurrentUser.appending(path: "Library/Caches/MacPolish-admin-removal-" + UUID().uuidString)
        let apps = root.appending(path: "Applications")
        try fm.createDirectory(at: apps, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        func app(_ name: String, leftovers: [URL] = []) throws -> ApplicationItem {
            let url = apps.appending(path: name + ".app")
            try fm.createDirectory(at: url.appending(path: "Contents"), withIntermediateDirectories: true)
            let info = ["CFBundleIdentifier": "com.example." + name, "CFBundleShortVersionString": "1.0"]
            try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
                .write(to: url.appending(path: "Contents/Info.plist"))
            return ApplicationItem(id: UUID(), name: name, url: url, bundleIdentifier: info["CFBundleIdentifier"],
                                   version: "1.0", size: 100, leftoverURLs: leftovers, leftoverSize: 20,
                                   canRemove: true, isSelected: true, removalNote: "Administrator approval", requiresAdministrator: true)
        }
        let leftover = root.appending(path: "related-data")
        try Data("fixture".utf8).write(to: leftover)
        let first = try app("First", leftovers: [leftover]), second = try app("Second")
        let ownership: @Sendable (URL) -> CleanupIssue? = { CleanupIssue(url: $0, kind: .ownership, detail: "Fixture owner restriction") }
        let normal = RemovalCalls(), authorized = RemovalCalls()

        // Without the system capability, ownership still refuses removal.
        let noCapability = ApplicationUninstaller(applicationRoots: [apps], trashItem: { normal.add($0) }, applicationPreflight: ownership)
        precondition(noCapability.remove([first]).removedIDs.isEmpty && normal.all.isEmpty)
        let uninstaller = ApplicationUninstaller(applicationRoots: [apps], trashItem: { normal.add($0) },
                                                administratorTrashItem: { authorized.add($0) }, applicationPreflight: ownership)
        let success = uninstaller.remove([first, second])
        precondition(success.removedIDs == [first.id, second.id])
        precondition(authorized.all == [first.url, second.url], "Only whole app bundles use administrator handling")
        precondition(normal.all == [leftover], "Related data always uses the ordinary Trash path")
        precondition(fm.fileExists(atPath: first.url.path) && fm.fileExists(atPath: leftover.path), "Mock checks must move nothing")

        // Cancelling the first system operation keeps that app and stops the rest of the batch.
        let cancelled = RemovalCalls()
        let cancelling = ApplicationUninstaller(applicationRoots: [apps], trashItem: { _ in preconditionFailure("No leftover after cancelled app removal") },
            administratorTrashItem: { url in
                cancelled.add(url)
                throw NSError(domain: NSCocoaErrorDomain, code: NSUserCancelledError)
            }, applicationPreflight: ownership)
        let cancellation = cancelling.remove([first, second])
        precondition(cancellation.removedIDs.isEmpty && cancelled.all == [first.url])
        precondition(cancellation.issues.count == 1 && first.isSelected && second.isSelected)
        precondition(WorkspaceApplicationTrash.isCancellation(NSError(domain: NSCocoaErrorDomain, code: NSFileWriteUnknownError,
            userInfo: [NSUnderlyingErrorKey: NSError(domain: NSOSStatusErrorDomain, code: -128)])))
        precondition(WorkspaceApplicationTrash.isCancellation(NSError(domain: NSOSStatusErrorDomain, code: Int(errAuthorizationCanceled))))

        // Authentication does not bypass protected apps, read-only items, or changed bundles.
        var protected = first
        protected = ApplicationItem(id: first.id, name: first.name, url: first.url, bundleIdentifier: first.bundleIdentifier,
                                    version: first.version, size: first.size, leftoverURLs: [], leftoverSize: 0,
                                    canRemove: false, isSelected: true, requiresAdministrator: true)
        let before = authorized.all.count
        precondition(uninstaller.remove([protected]).issues.first?.kind == .unsafe)
        let locked = ApplicationUninstaller(applicationRoots: [apps], administratorTrashItem: { authorized.add($0) },
            applicationPreflight: { CleanupIssue(url: $0, kind: .locked, detail: "fixture locked") })
        precondition(locked.remove([first]).issues.first?.kind == .locked)
        let readOnly = ApplicationUninstaller(applicationRoots: [apps], administratorTrashItem: { authorized.add($0) },
            applicationPreflight: { CleanupIssue(url: $0, kind: .readOnly, detail: "fixture read-only") })
        precondition(readOnly.remove([first]).issues.first?.kind == .readOnly)
        var changedInfo = ["CFBundleIdentifier": first.bundleIdentifier!, "CFBundleShortVersionString": "2.0"]
        try PropertyListSerialization.data(fromPropertyList: changedInfo, format: .xml, options: 0)
            .write(to: first.url.appending(path: "Contents/Info.plist"))
        precondition(uninstaller.remove([first]).issues.first?.kind == .changed && authorized.all.count == before)
        changedInfo["CFBundleShortVersionString"] = "1.0"
        try PropertyListSerialization.data(fromPropertyList: changedInfo, format: .xml, options: 0)
            .write(to: first.url.appending(path: "Contents/Info.plist"))
        let failed = ApplicationUninstaller(applicationRoots: [apps], administratorTrashItem: { _ in
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(EPERM))
        }, applicationPreflight: ownership).remove([first])
        precondition(failed.removedIDs.isEmpty && !failed.issues.isEmpty, "A refused system move is not a successful uninstall")

        let model = AppModel()
        model.applications = [first, protected]
        model.setApplicationSelection(false, id: first.id)
        model.setApplicationSelection(true, id: first.id)
        precondition(model.applications[0].isSelected && first.canSelectForRemoval && !protected.canSelectForRemoval)
        precondition(CleanupConfirmation.forApplications([first])!.notes.contains { $0.contains("administrator approval") })
        precondition(!WorkspaceApplicationTrash.isAllowed(first.url), "The system capability refuses apps outside real Applications folders")
        precondition(!WorkspaceApplicationTrash.isAllowed(URL(fileURLWithPath: "/System/Applications/Calculator.app")))
        let encoded = try JSONEncoder().encode(first)
        let decoded = try JSONDecoder().decode(ApplicationItem.self, from: encoded)
        precondition(decoded.requiresAdministrator)
        print("PASS: scoped administrator app removal, no elevation for Library data, cancellation stops the batch, protected/locked/read-only/changed apps stay intact, failures retain apps, confirmation and selection explain authorization")

        // Optional read-only-owned fixture integration. Never requests root access or removes an installed user app.
        if ProcessInfo.processInfo.environment["MACPOLISH_SYSTEM_TRASH_E2E"] == "1" {
            _ = NSApplication.shared
            let realURL = fm.homeDirectoryForCurrentUser.appending(path: "Applications/MacPolish-AdminTrash-E2E-" + UUID().uuidString + ".app")
            try fm.createDirectory(at: realURL.appending(path: "Contents"), withIntermediateDirectories: true)
            defer { try? fm.removeItem(at: realURL) }
            try fm.copyItem(at: second.url.appending(path: "Contents/Info.plist"), to: realURL.appending(path: "Contents/Info.plist"))
            precondition(WorkspaceApplicationTrash.isAllowed(realURL))
            let answer: Result<URL, Error> = await BackgroundWork.run {
                Result { try WorkspaceApplicationTrash.move(realURL) }
            }
            let moved = try answer.get()
            defer {
                if fm.fileExists(atPath: moved.path) && !fm.fileExists(atPath: realURL.path) {
                    try? fm.moveItem(at: moved, to: realURL)
                    try? fm.removeItem(at: realURL)
                }
            }
            precondition(!fm.fileExists(atPath: realURL.path), "System Trash must really move the fixture")
            // Restore the exact destination returned by the service; never enumerate unrelated Trash contents.
            try fm.moveItem(at: moved, to: realURL)
            precondition(fm.fileExists(atPath: realURL.appending(path: "Contents/Info.plist").path))
            print("PASS E2E: system Trash service moved and restored only a UUID-named, user-owned app fixture. Actual administrator-password UI remains untested.")
        }
    }
}
