import Foundation

/// A user can cancel immediately after Start, before the main actor schedules the scan's child tasks.
@main
enum DeepScanCancellationCheck {
    @MainActor static func main() async {
        let suite = "MacPolish-deep-cancel-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: AccessSetupModel.completedKey)
        defaults.set(true, forKey: AccessSetupModel.reviewedKey)
        let access = AccessSetupModel(defaults: defaults, probe: { .accessible }, copies: { [] })
        let app = AppModel(access: access)
        var starts = 0
        app.deepScan.runnersOverride = { _ in
            [DeepScanModel.Runner(id: "fixture", title: "Fixture", destination: .cleanup,
                                 start: { starts += 1 }, cancel: {}, settle: { .finished }, summary: { "done" })]
        }
        app.deepScan.start()
        app.deepScan.cancel()
        for _ in 0..<100 where app.deepScan.running { try? await Task.sleep(for: .milliseconds(5)) }
        precondition(!app.deepScan.running, "Immediate cancellation must settle")
        precondition(starts == 0, "Cancelled queued work must never start; got \(starts) starts")
        precondition(app.deepScan.steps.allSatisfy { $0.status == .cancelled }, "Queued steps must show Cancelled")
        app.deepScan.start()
        for _ in 0..<100 where app.deepScan.running { try? await Task.sleep(for: .milliseconds(5)) }
        precondition(starts == 1 && app.deepScan.overall == .completed, "A fresh run must work after immediate cancellation")
        print("PASS: immediate Deep Scan cancellation prevents queued work, marks every step cancelled, and permits restart")
    }
}
