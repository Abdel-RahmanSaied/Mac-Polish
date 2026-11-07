# Mac Polish 0.11.1 — Navigation and app removal fixes

## Interface
- A stable, scrollable sidebar and a bounded page viewport keep page titles, search fields and action bars in place when switching tools or displaying long warnings.
- Cleanup, Large Files, Old Files and Developer Cleanup show **Select all** when nothing visible is selected, and **Deselect all** when there is a selection. Only visible search results are affected; items already in Trash are excluded.
- Applications search stays visible when a query has no results. Empty states fill the available body so footer actions stay at the bottom.
- The menu-bar panel now includes the current **thermal state**, refreshed with memory about every five seconds. This is macOS thermal pressure, not a temperature sensor reading in °C.

## App removal
- Apps marked **Needs an administrator** can be selected. After confirmation, the system's Finder-style Trash service handles ownership-blocked app bundles and may request authentication. Mac Polish never receives the administrator password and does not install a privileged helper.
- Cancelling authentication stops the remaining app batch. Related Library data still uses ordinary permission checks. Protected system apps, locked/read-only items, redirected paths and changed apps remain blocked.
- Native Mac, flat and wrapped iPhone/iPad app layouts use one fresh metadata reader for scanning and pre-removal validation. This fixes the false “changed after the scan” error for wrapped apps such as DJI Mimo.
- Metadata signatures also detect build changes with the same displayed version, wrapper changes and replacement bundles. Removal targets the complete outer app bundle.

## Cancellation and verification
- Cancelling Deep Scan immediately prevents queued work from starting afterwards. Closing Folder Details cancels its measurement worker.
- Corrected a smoke-performance fixture whose fixed hash delay could incorrectly report a deadline failure on a fast machine.
- Validation covers 36 Swift regression checks, the isolated installer, signing/runtime checks, performance smoke scenarios, real Trash move/restore and native/wrapped app fixture move/restore. The UI render harness produces all 15 pages at two sizes, plus long-warning, selection and administrator-app fixtures.

## Requirements and limits
Apple Silicon, macOS 14+. Preview release, signed with the existing stable local identity and hardened runtime; not Apple-notarized. Actual administrator-password interaction on a root-owned installed app has not been verified. Native desktop automation was unavailable for a complete click-through walkthrough; offscreen rendering and model/engine tests do not replace that check. macOS App Management and filesystem protections can still refuse removals.

See [device validation and follow-up details](validation-0.11.0-2026-11-07.md).
