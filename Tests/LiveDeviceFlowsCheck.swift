import Foundation

/// Opt-in read-only integration check: Scripts/test.sh LiveDeviceFlowsCheck.
/// Uses the real services and child workers, never requests cleanup or changes privacy settings.
/// The CLI process has its own macOS permission context; this is not a GUI/TCC acceptance test.
@main
enum LiveDeviceFlowsCheck {
    @MainActor static func main() async {
        if let status = ScanWorker.runIfRequested(CommandLine.arguments) { exit(status) }
        let suite = "MacPolish-live-flows-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: AccessSetupModel.completedKey)
        defaults.set(true, forKey: AccessSetupModel.reviewedKey)
        let access = AccessSetupModel(defaults: defaults, probe: { .unknown }, copies: { [] })
        let app = AppModel(access: access)
        guard let sample = MemoryReader.sample() else { preconditionFailure("Real memory reading unavailable") }
        precondition(sample.total > 0 && sample.used <= sample.total)
        print("LIVE: memory reading valid, pressure \(sample.pressureName)")
        app.deepScan.start()
        precondition(app.deepScan.running && !app.deepScan.steps.isEmpty)
        let start = Date()
        let deadline = Date().addingTimeInterval(180)
        while app.deepScan.running && Date() < deadline { try? await Task.sleep(for: .milliseconds(100)) }
        if app.deepScan.running {
            print("LIVE: 180 s budget reached; cancelling remaining scans")
            app.deepScan.cancel()
            let cancellationDeadline = Date().addingTimeInterval(10)
            while app.deepScan.running && Date() < cancellationDeadline { try? await Task.sleep(for: .milliseconds(50)) }
        }
        precondition(!app.deepScan.running, "Live Deep Scan must settle after cancellation")
        precondition(app.deepScan.steps.count >= 9, "Every production module must be included")
        for step in app.deepScan.steps {
            // Print module/status only: do not write the user's paths or file names into a test report.
            let status: String
            switch step.status {
            case .done: status = "done"
            case .partial: status = "partial"
            case .failed: status = "failed"
            case .cancelled: status = "cancelled"
            default: preconditionFailure("Unsettled live step \(step.id)")
            }
            print("LIVE: \(step.id) — \(status), \(String(format: "%.2f", step.duration ?? 0)) s")
        }
        precondition(app.state != .scanning && app.applicationState != .loading && app.duplicateState != .loading
                     && app.storageState != .loading && app.systemDataState != .loading
                     && app.artifacts.state != .loading && app.startupAudit.state != .loading && app.orphans.state != .loading,
                     "No production page may retain a loading state after Deep Scan settles")
        print("PASS LIVE: real memory and all Deep Scan services settled in \(String(format: "%.2f", Date().timeIntervalSince(start))) s; no cleanup requested; partial/failed module statuses above are retained")
    }
}
