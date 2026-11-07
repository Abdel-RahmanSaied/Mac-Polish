# Mac Polish 0.11.0 — device validation, 7 November 2026

Base: `6f42138` (main), version 0.11.0, build 17. Fixes below are local, not a published release.

## Scope and limits

The app was built on the user's Mac and its real scan services were exercised read-only. Destructive flows used newly created fixtures only; the Trash E2E restored its fixtures after moving them. No user's files were cleaned, no Trash was emptied, and no privacy settings were changed.

**An interactive walkthrough of every GUI page could not be completed.** The native automation bridge failed twice with `Sky Computer Use native pipe startup failed`; browser access was unavailable too. Therefore this report does not certify visual layout, clicking every control, actual permission prompts, a Finder folder-picker flow, Dock/menu-bar interactions, or the installed app's macOS permission identity. CLI integration checks run in their own permission context.

## Defects found and changes

1. **Deep Scan could start work after immediate cancellation.** Start schedules main-actor tasks. Cancel could run before those tasks started, when each module had nothing to cancel. The scheduled tasks would then start anyway. A new `DeepScanCancellationCheck` failed on the original code with `Cancelled queued work must never start; got 1 starts`. Deep Scan now marks queued steps cancelled before starting their modules. The check also verifies that a new scan can complete afterwards.
2. **Closing Folder Details left its worker measuring in the background.** The view previously discarded late results but did not stop the worker. It now cancels the previous measurement on navigation/refresh and cancels the active measurement on disappearance. The app builds with this wiring; the existing release-flow check verifies the underlying cancellation mechanism ends worker processes. Dismissing the real sheet interactively remains unverified because the UI bridge is unavailable.
3. **The smoke performance test could incorrectly fail a healthy duplicate scanner.** Its fixed 1 ms delay per full hash did not guarantee the small fixture reached its deadline. The test now makes a full hash cross the deadline explicitly and uses the real deadline-aware hasher. The scanner must still mark the result incomplete and must never return an unverified duplicate group. All 13 smoke scenarios passed afterwards.

## Results

| Area | Result and evidence |
| --- | --- |
| Release build | Passed `Scripts/build-app.sh` after the fixes. Build output: `dist/Mac Polish.app`. |
| Signature | Passed `Scripts/verify-release-signature.sh`. Existing stable signing identity and hardened runtime preserved. |
| Regression checks | 34 Swift checks, including the new immediate-cancel regression. Covers access gating, queued scans, duplicate-click prevention, cancellation/restart, stale answers, partial results, empty/results/failed/cancelled presentation, 100k-item models, selections, confirmation/cancellation, cleanup revalidation, history and export privacy. |
| Installer | Isolated fixture installer check; no update installed over the user's app during this validation. |
| Signing/runtime | SigningCheck passed: stable requirement across updates/imported backup, ad-hoc negative control, hardened runtime, release gates, and normal Quit. This does not replace testing a real TCC permission grant across installed updates. |
| Real Trash E2E | Passed scan → select extras → revalidate → macOS Trash → restore. Exactly two unchanged duplicates moved, one changed file skipped, both keepers preserved. |
| Disk-map E2E | Passed fixture worker/grafting/hard-link/clone/denial/timeout checks and read-only startup disk walk. That walk intentionally excludes protected folders; it found 114.7 GB of 180.2 GB, 1,169,436 files and 355 unreadable entries in about 9 seconds. These numbers describe that limited test pass, not a complete disk inventory. |
| Performance/load | All 13 smoke scenarios passed in 14.7 s; test-process peak RSS 103.2 MiB. Includes deep trees, hidden/special entries, deadlines, concurrent scans, exact totals, duplicates and transfer. This is smoke scale, not the standard/heavy load suite. |
| Mac Health | Parser/scoring/cancellation/history checks passed. The live Quick check returned all seven categories in about 2.1 s. |
| Diff hygiene | `git diff --check` passed. |

The regression run was split: the initial run stopped because DeepScan.swift changed while a compiler was reading it. Every check after that interruption was rerun; that compiler message is not an app runtime failure.

## Real-device Deep Scan

`Scripts/test.sh LiveDeviceFlowsCheck` uses the production `ScanServices.live` and real child workers. It uses isolated test preferences/history and a reviewed test access gate; it does not grant or certify macOS permissions. It never calls cleanup.

| Module | Observed status | Duration |
| --- | --- | ---: |
| Memory reading | Valid; pressure Normal | — |
| Mac Health | Done | 2.56 s |
| Storage Map | Partial | 26.75 s |
| Cleanup / developer / large-file scan | Partial | 23.65 s |
| Duplicates | Done | 22.37 s |
| Project Artifacts | Partial | 21.73 s |
| Applications | Done | 27.81 s |
| Startup audit | Done | 5.05 s |
| Leftover App Data | Done | 6.48 s |
| System Data | Partial | 17.37 s |

All nine steps settled in 27.87 s. No module retained a loading state. Partial results remain partial, rather than being called complete or empty. This run does not establish that the separately installed application can read the same protected locations.

## Still required for GUI acceptance

Once native UI access is available, walk through onboarding and actual permission prompts; every sidebar page at small and large window sizes; long warning banners and long paths; folder choosing, folder navigation and closing a measurement; Settings, menu-bar monitoring, update actions and report save panels; fixture cleanup confirmation/cancellation through the visible controls. These flows have model-level or engine coverage above but have not all been clicked in this session.

## UI navigation follow-up

The user reported that switching pages broke the layout. The shared application shell was changed to a fixed 240-point sidebar and a separately bounded page viewport. Sidebar branding and footer actions now sit outside a scrollable set of explicit navigation buttons; selecting a page scrolls its sidebar item into view. This avoids relying on NavigationSplitView/List selection and stacked safe-area insets to maintain the shared layout.

Long scan warnings have a bounded, selectable scroll area in Cleanup, Duplicates, Project Artifacts and the security pages. Global notices are limited to three visible lines, with the complete text in accessibility/hover help. Applications search is inside its page and remains visible when a query has no results. Empty states fill the available page body, including Leftover App Data, so headers and footer actions keep their positions.

`Scripts/test-ui-layout.sh` renders the production ContentView offscreen at 1050×680 and 1440×900, switching through all 15 destinations with isolated scanner fixtures. A hidden AppKit hosting window provides the native List lifecycle; it is never shown and does not control the user's desktop. All 30 page renders completed, plus a Cleanup fixture with 500 rows, a long path warning and a global notice. Generated PNGs are under `.build/ui-layout/`; representative renders were visually inspected. This render harness is not an assertion that every control was clicked, that every possible data state was tested, or that the visible app's title-bar interactions passed.

`ReleaseFlowsCheck` passed again after the shell changes. The final app was packaged, verified and installed at `~/Applications/Mac Polish.app` using the local installer. The installed executable's SHA-256 matches the final packaged build, and its signature verifies with the existing identity. The old running app was stopped for installation; the updated app could not be launched through the unavailable native bridge, so it remains closed. Version/build remain 0.11.0/17 for this local build; nothing was published. The pre-UI-update app archive is also retained at `.build/pre-ui-fix-0.11.0-17.zip`.

## Administrator-owned app removal follow-up

Applications that need administrator approval can now be selected. Their uninstall confirmation explains that macOS handles the operation and may request authentication. The uninstaller uses `NSWorkspace.recycle` for ownership-blocked whole app bundles only, with a separate production capability restricted to unredirected `.app` bundles under `/Applications` or `~/Applications`, excluding Mac Polish. It never elevates Library cleanup, changes ownership/permissions, invokes a shell, collects credentials or installs a privileged helper. System/protected, locked, read-only, redirected and changed apps retain their checks. Authentication cancellation (Cocoa, Finder or Authorization Services cancellation) stops the remaining app batch and retains failed/unprocessed selections.

Apple describes `NSWorkspace.recycle` as moving files to Trash in the same manner as Finder: https://developer.apple.com/documentation/appkit/nsworkspace . The user-facing promise is that macOS handles the operation and may ask for authentication, not that every protected item can be removed.

`AdministratorRemovalCheck` covers the scoped capability, ordinary Library-data handling, cancelling the batch, protected/locked/read-only/changed apps, refused operations, selection and confirmation. With `MACPOLISH_SYSTEM_TRASH_E2E=1`, the native service moved a UUID-named, user-owned app fixture to Trash; the exact returned destination was restored and our fixture removed. An initial fixture-restoration attempt failed while locating Trash; it was corrected to use the native operation's returned destination, and the integration test then passed. **An actual administrator-password dialog on an installed root-owned app was not exercised.** No installed user application was removed.

The render harness additionally captures the administrator-app selection row at `.build/ui-layout/1050-Applications-administrator.png`. Existing removal-rights, release-flow, cleanup-history, review-fix and security-audit checks are rerun for this change. No new public release is published by this work.

## Wrapped iOS app removal correction

The reported DJI Mimo uninstall stopped before the system Trash service: scanning used Foundation Bundle (which recognizes its iOS wrapper), but removal and the system-operation scope checked only `Contents/Info.plist`. The installed app instead has `WrappedBundle -> Wrapper/DJIMimo.app` with `Wrapper/DJIMimo.app/Info.plist`. The version/identity guard therefore falsely classified this unchanged app as changed.

`ApplicationBundleMetadata` now resolves native Mac, flat and wrapped iOS layouts for all three call sites. Wrapper links must resolve to a direct, unredirected app under the outer bundle's Wrapper folder; escaping links, redirected metadata and ambiguous wrappers are refused. Scanned records retain a metadata signature covering the outer bundle's filesystem identity, metadata location and plist bytes. Real updates, changed builds with the same display version and same-metadata bundle replacements remain blocked. Removal always targets the outer app bundle.

`ApplicationBundleMetadataCheck` passed for all supported layouts, metadata refresh, same-version updates, replacement bundles and invalid links. It read the installed DJI Mimo without modifying it and verified both revalidation and the system Trash scope. Its opt-in `MACPOLISH_WRAPPED_TRASH_E2E=1` test moved and restored a complete, user-owned wrapped fixture via the native service. Administrator-removal, release-flow, removal-rights, review-fix and scanner-regression checks also passed; packaging and signing passed. This does not claim that an administrator-password dialog was tested on DJI Mimo itself.
