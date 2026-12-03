# Progress

## 30 November 2026 · Milestone 0 baseline

- Inspected the Swift app, its build scripts, the existing Study_Tracker server and web app, and the real Wait a Second extension. Study agenda and reminders were already in progress in the island working tree. Four reel-related TypeScript files were already modified in the external extension. Kept those changes in place.
- Created the repository guide, architecture, feature matrix, milestone order, UI specification and test plan.
- Confirmed Xcode and Swift 6.4.2 on macOS 27.2.1. The package targets macOS 14 or newer.
- Built native app and test executables. All 46 Swift tests passed across two independent verification runs. The first run used a temporary module cache. The local socket test needed a separate run with local socket access because the outer workspace sandbox returned `EPERM` at `bind`.
- Study_Tracker production build succeeded. Its default test suite passed 30 and skipped the database test. The database test passed separately against an isolated PostgreSQL 16 cluster using temporary accounts.
- The existing extension source was readable outside the writable roots. Its production build, typecheck, all 40 automated tests and scripted checks passed in a disposable copy. The packaged Manifest V3 worker and popup loaded in a temporary Chromium profile.
- The attachment directory held only the written brief. Live app interactions, hardware routes, account sync, and website-specific browser behavior remain to be verified.

## Milestone 1 · Island core

- Centralized presentation selection and hit geometry. Explicit open supports keyboard focus and Escape. Added display selection, reduced motion, fullscreen visibility, and the Study glance on Home.
- Independent QA built the app and passed the targeted 16-test run, which included the existing Study flow, notch geometry, and concurrent File Shelf tests. Live keyboard focus and fullscreen Space behavior remain open.

## Milestone 2 · File Shelf

- Added durable pins, file details, open and reveal, and clear actions. Independent QA passed all three targeted tests and round-tripped a native item provider's file URL. Live Finder drag and thumbnail display remain open.


## 2026-12-03 — Second incremental commit batch

- Restored the shared reduced-motion environment key required by the committed shelf view, resolving the previous branch compile error without including the remaining island UI changes.
- Recorded the sleep-override journal and recovery engine with expiry, reboot, interrupted-start, rollback, failed-restoration, and durable-journal regression tests. Added the India-day Study deadline window and its midnight-boundary regression test.
- Verification: the isolated proposed snapshot passed 60 tests (7 app and 53 core); the complete working tree passed 107 tests (52 app and 55 core). Both snapshots built signed local bundles. No live power settings, administrator permissions, lid closure, reboot, or account state were changed or verified.


## 2026-12-03 — Chrome workspace foundation commit batch

- Recorded the versioned workspace payload model and bounded HTTP(S) tab/group validation, rejecting URL credentials and unsupported schemes.
- Recorded owner-only local archive persistence and the native request coordinator. Close acknowledgments follow successful durable storage; unreadable archives are preserved, mismatched replies are ignored, and recovery snapshots require opt-in and remain bounded.
- Existing regression tests use temporary archives and synthetic browser messages to verify permissions, close ordering, corrupt-archive preservation, snapshot retention, and unsafe URL rejection. The isolated proposed snapshot passed 64 tests (11 app and 53 core), and the complete working tree passed 107 tests (52 app and 55 core). Both signed local bundles built and verified.
- Chrome transport routing, app lifecycle wiring, and workspace views remain for a later integration batch. No live Chrome tabs, account data, or permissions were changed during this verification.


## 2026-12-03 — Lyrics services and views commit batch

- Recorded stable source-aware track keys, separating system metadata identity from player identifiers, with the existing identity regression test.
- Recorded bounded ephemeral LRCLIB lookup and recording selection, including artist, album, duration, and timed-lyrics matching tests.
- Recorded the bounded per-track lyric cache, local UTF-8/UTF-16 import, Music-library reply handling, and expanded/compact presentation views. Import-size/encoding and Music reply regressions are committed; the app-model disclosure test remains with its uncommitted integration.
- Verification: the isolated proposed snapshot passed 68 tests (15 app and 53 core); the complete working tree passed 107 tests (52 app and 55 core). Both signed local bundles built and verified. No live library content, external lyrics requests, app permissions, or playback state were accessed by these tests. Visible app wiring remains for a later batch.


## 2026-12-03 — Hydration service and overlay commit batch

- Recorded shared notch geometry that fits asymmetric displays, preserves fractional notch centering, and supports horizontal hit-region offsets, with the existing geometry regression tests.
- Recorded the hydration app service, preference migration, reminder menus, unavailable-session suspension, snooze, and seven-second prompt expiry. Migration/history retention and real timer-dismissal tests use isolated preference suites.
- Recorded the independent click-through reminder overlay and compact reminder view, with a physical-notch centering regression test. App lifecycle wiring and model presentation-policy integration remain for a later batch.
- Verification: the isolated proposed snapshot passed 73 tests (18 app and 55 core); the complete working tree passed 107 tests (52 app and 55 core). Both signed local bundles built and verified. No running app was relaunched; visible fullscreen behavior and display hardware were not exercised.


## 2026-12-03 — Keep Awake companion commit batch

- Recorded the companion helper target and signed packaging. The helper serializes recovery with a kernel lock, syncs the original-setting journal before power changes, and preserves recovery state on failure.
- Recorded the authorization/installation service and durable-state controller. Existing tests verify installer and AppleScript syntax without execution, repeated-click suppression, app-exit behavior, failed restoration status, and inherited child-process locks using temporary data.
- Verification: the isolated proposed snapshot passed 78 tests (23 app and 55 core); the complete working tree passed 107 tests (52 app and 55 core). Both signed local bundles built and verified. No helper was installed and no privileged command or power-setting change was executed.
- Command-centre wiring remains in the integration backlog. Administrator approval, closed-lid operation, force-quit recovery, and reboot recovery remain live checks documented in the recovery guide.


## 2026-12-03 — Native shelf drag commit batch

- Recorded file/folder drag-item export with existence checks and original-file safety regression coverage.
- Recorded the AppKit drag source, preserving normal click handling and requiring movement past a drag threshold. It exports copy-only operations and retains references after success or cancellation.
- Wired the native source into shelf tiles and the details icon. Recorded only the panel drag-stability changes; other panel interaction and drop-acceptance changes remain in the integration backlog.
- Verification: the isolated proposed snapshot passed 80 tests (25 app and 55 core); the complete working tree passed 107 tests (52 app and 55 core). Both signed local bundles built and verified. Tests cover temporary file/folder URLs, unavailable originals, click handling and drag threshold. No running app was relaunched and no live Finder drag was performed.


## 2026-12-03 — Study planning foundation commit batch

- Recorded India-time agenda projection, week boundaries, deadline input models, and the existing nonisolated date helper dependency. Regression tests cover midnight, invalid dates/times, milestone separation and planning exclusions.
- Recorded account-scoped notification reminder scheduling, snooze replacement and repeat-once rules, with deterministic scheduling regression coverage.
- Recorded same-origin Chrome website routing and legacy hackathon payload construction. Tests use synthetic accounts and verify origin/port/credential rejection, version and capability denial, duplicate IDs, and preservation of unknown account state.
- Verification: the isolated proposed snapshot passed 86 tests (31 app and 55 core); the complete working tree passed 107 tests (52 app and 55 core). Both signed local bundles built and verified. No authenticated endpoint, live notification permission/delivery, or browser navigation was exercised. API, lifecycle and UI wiring remain for a later batch.


## 2026-12-03 — Study API and editor commit batch

- Recorded versioned planning reads, capability-gated writes, legacy hackathon add compatibility, account-state clearing and offline/save confirmation behavior in the native client. Checked request fields against the sibling server endpoints without accessing live accounts.
- Recorded standalone Study editors and week navigation, plus deadline views and the constrained quick hackathon form. Existing regressions cover deadline filtering, selected-day routing, quick-form fields and legacy-state preservation. The Study panel and app lifecycle wiring remain in the integration backlog.
- Verification: the isolated proposed snapshot passed 88 native tests (33 app and 55 core); the complete working tree passed 107 (52 app and 55 core). Both signed local bundles built and verified. The sibling Study_Tracker suite passed 30 tests with one database integration test skipped; its production build passed.
- No authenticated account was used and no live save, notification delivery or visible editor interaction was exercised. Database-backed and disposable-account integration checks remain required.


## 2026-12-04 — Clipboard history and floating rail commit batch

- Recorded the chosen-key shortcut registrar, bounded clipboard representations/history, private pasteboard-type exclusions, deletion, opt-in persistent pins, and the replacement clipboard settings/card view.
- Recorded the floating rail controller, recent-copy trigger, click-through gaps, screen-fitting layout, and explicit paste action. App lifecycle wiring remains in the integration backlog.
- Verification: the isolated proposed snapshot passed 92 tests (37 app and 55 core); the complete working tree passed 107 (52 app and 55 core). Both signed local bundles built and verified. Regression tests use temporary pasteboards and archives to cover distinct-copy ordering, exported representations, concealed data, pin persistence/history bounds and rail layout.
- No running app was relaunched and no real clipboard content was used in fixtures. Live shortcut delivery, cross-app paste/drop, screenshot monitoring and event-posting permission remain live checks.


## 2026-12-04 — Media key handling and Study panel commit batch

- Recorded media-key press/release pairing, modified-input and unsupported-route fallback, bounded permission retries and event-tap cleanup. Existing deterministic regressions verify release pairing and interrupted/repeated presses without installing an event tap.
- Recorded source-aware playback artwork identity to reject stale artwork and distinguish player sources.
- Connected the Study panel to its committed planning/calendar/week/deadline/hackathon views and retained deadline-disclosure state in the island model. Optional workspace links and broader island/lifecycle wiring remain in the integration backlog.
- Verification: the isolated proposed snapshot passed 94 tests (39 app and 55 core); the complete working tree passed 107 (52 app and 55 core). Both signed local bundles built and verified. Actual hardware keys/routes, authorization changes, live players and authenticated Study interactions were not exercised.


## 2026-12-04 — Focus coordination and workspace views commit batch

- Recorded the validated focus draft and existing versioned START_SESSION command payload, with topic/duration/mode regression coverage.
- Recorded native focus request coordination, confirmation handling, timeout/disconnect messages and protection against duplicate starts. Tests verify local-timer behavior, snapshot confirmation and disconnect handling without invoking Chrome. The focus panel view and browser callback wiring remain in the integration backlog.
- Recorded workspace capture/search/edit/reminder views, including optional account-scoped Study task links. Workspace-tab and lifecycle wiring remain pending.
- Verification: the isolated proposed snapshot passed 97 tests (42 app and 55 core); the complete working tree passed 107 (52 app and 55 core). Both signed local bundles built and verified. No live Chrome focus request, tab capture/restore, account operation or visible keyboard interaction was exercised.


## 2026-12-04 — Pointer policy and accepted shelf drop commit batch

- Recorded deterministic pointer helpers for body clicks, screen-clamped proximity and recently resized drawer exit delay, with the existing two geometry/timing regression tests. These helpers are not yet wired into the committed controller lifecycle.
- Recorded shelf drop acceptance changes that keep provider order and navigate to the shelf only after file URLs are received. Removed the earlier app-level tab switch on drag entry; the broader controller interaction changes remain in the backlog.
- Verification: the isolated proposed snapshot passed 99 tests (44 app and 55 core); the complete working tree passed 107 (52 app and 55 core). Both signed local bundles built and verified. No running app was relaunched, and actual Finder drops and live pointer/keyboard behavior were not exercised.
