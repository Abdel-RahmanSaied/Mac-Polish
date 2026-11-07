import AppKit
import SwiftUI

/// Offscreen component rendering; does not click/control the user's desktop or certify visible UI interactions.
@main
struct UILayoutCheck {
    @MainActor static func main() throws {
        let application = NSApplication.shared
        application.setActivationPolicy(.prohibited)
        if let icon = NSImage(contentsOfFile: "Resources/AppIcon.icns") { application.applicationIconImage = icon }
        let suite = "MacPolish-layout-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: AccessSetupModel.completedKey)
        defaults.set(true, forKey: AccessSetupModel.reviewedKey)
        var services = ScanServices.live
        services.basicScan = { _, _ in .success(DiskScanOutcome(items: [], incomplete: [])) }
        services.duplicates = { _ in .success(ScanReport(items: [], deniedPaths: [])) }
        services.applications = { _ in .success([]) }
        services.storage = { _ in .success(DiskMapReport(tree: DiskTreeResult(root: DiskNode(name: "Data", kind: .folder)), volumes: nil, reconciliation: nil, date: Date())) }
        services.startupItems = { _ in .success([]) }
        services.systemData = { _ in SystemDataReport(areas: [], dockerOutput: "", date: Date()) }
        services.artifacts = { _ in .success(ScanReport(items: [], deniedPaths: [])) }
        services.toolchainCaches = { _ in [] }
        services.startupAudit = { _ in .success(ScanReport(items: [], deniedPaths: [])) }
        services.orphans = { _ in .success(ScanReport(items: [], deniedPaths: [])) }
        services.appInsights = { _, _ in .success([]) }
        services.trashItem = { _ in preconditionFailure("Rendering must never request cleanup") }
        let model = AppModel(access: AccessSetupModel(defaults: defaults, probe: { .accessible }, copies: { [] }), services: services)
        let host = NSHostingView(rootView: ContentView().environmentObject(model))
        host.sizingOptions = []
        // Attach native List/ScrollView children to a window for their normal lifecycle, without showing it.
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1050, height: 680),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.close() }
        let output = URL(fileURLWithPath: ".build/ui-layout", isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        var count = 0
        for size in [NSSize(width: 1050, height: 680), NSSize(width: 1440, height: 900)] {
            for destination in SidebarDestination.allCases {
                model.destination = destination
                window.setContentSize(size)
                host.frame = NSRect(origin: .zero, size: size)
                host.layoutSubtreeIfNeeded()
                RunLoop.main.run(until: Date().addingTimeInterval(0.12))
                host.layoutSubtreeIfNeeded()
                precondition(host.bounds.size == size, "Navigation must not resize the viewport")
                guard let image = host.bitmapImageRepForCachingDisplay(in: host.bounds) else {
                    preconditionFailure("Cannot render \(destination.rawValue)")
                }
                host.cacheDisplay(in: host.bounds, to: image)
                guard let png = image.representation(using: .png, properties: [:]) else { preconditionFailure("PNG rendering failed") }
                let name = destination.rawValue.replacingOccurrences(of: " ", with: "-")
                try png.write(to: output.appendingPathComponent("\(Int(size.width))-\(name).png"))
                print("RENDER: \(destination.rawValue) at \(Int(size.width))×\(Int(size.height))")
                count += 1
            }
        }
        model.destination = .cleanup
        model.state = .finished
        model.scanWarning = String(repeating: "/fixture/very-long-denied-folder-path ", count: 200)
        model.gateNotice = ScanGateNotice(kind: .startedWithLimitedAccess(restricted: Array(repeating: "Fixture protected folder", count: 50)), scans: ["Cleanup"])
        model.items = (0..<500).map { ScanItem(url: URL(fileURLWithPath: "/fixture/cache-\($0)"), size: 1024, category: .cache, modifiedAt: nil) }
        host.frame = NSRect(x: 0, y: 0, width: 1050, height: 680)
        window.setContentSize(host.frame.size)
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        host.layoutSubtreeIfNeeded()
        let image = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
        host.cacheDisplay(in: host.bounds, to: image)
        try image.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent("1050-Cleanup-long-warning.png"))
        for index in model.items.indices { model.items[index].isSelected = false }
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        host.layoutSubtreeIfNeeded()
        let noSelectionImage = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
        host.cacheDisplay(in: host.bounds, to: noSelectionImage)
        try noSelectionImage.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent("1050-Cleanup-select-all.png"))
        model.gateNotice = nil
        model.applications = [ApplicationItem(id: UUID(), name: "Administrator App Fixture",
            url: URL(fileURLWithPath: "/Applications/Administrator App Fixture.app"),
            bundleIdentifier: "com.example.admin-fixture", version: "1.0", size: 2_000_000_000,
            leftoverURLs: [], leftoverSize: 0, canRemove: true, isSelected: false,
            removalNote: "Administrator approval is required. Confirm uninstall to let macOS handle the Trash operation.",
            requiresAdministrator: true)]
        model.applicationState = .ready
        model.destination = .applications
        RunLoop.main.run(until: Date().addingTimeInterval(0.12))
        host.layoutSubtreeIfNeeded()
        let adminImage = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
        host.cacheDisplay(in: host.bounds, to: adminImage)
        try adminImage.representation(using: .png, properties: [:])!.write(to: output.appendingPathComponent("1050-Applications-administrator.png"))
        model.health.cancel()
        print("PASS: \(count) offscreen page renders plus 500-row cleanup/long warning fixture; no viewport size changes. Snapshots: .build/ui-layout. This is not a click-through UI test.")
    }
}
