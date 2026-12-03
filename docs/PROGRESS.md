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

## Milestone 2 · Hanging Clipboard

- Added hanging recent cards, history, pinning, drag-out, optional shortcut and auto-hide. Independent QA passed both AppKit integration tests on temporary named pasteboards, checked PNG and ordered multi-file recopy, and reviewed the native view at 464- and 330-point widths.
- The clipboard honors the island's Reduce Motion setting. PNG, TIFF and other supported image representations are kept in their original format after size and pixel checks. Live global shortcut delivery and drag-out remain open.

## Milestone 2 · Music and lyrics

- Added source-aware track identity and artwork transitions, authorized Music library metadata and explicit local `.lrc` or text import. Timed lines follow playback and seeking. The equalizer is decorative and respects Reduce Motion.
- Independent QA passed all seven targeted tests, including legacy playback controls and source-specific identity. Automation permission, artwork retrieval, and playback against live players remain open.

## Milestone 2 · Water reminders

- Added an opt-in, persistent 25-minute schedule with configurable intervals, snoozing, dismissal and local-day acknowledgments. Four independent tests passed for scheduling, restart, coalescing, and focus, panel, HUD and fullscreen deferral.
- Reminders use silent island notices. Their interruption checks use local island activity. System Do Not Disturb integration and live sleep, wake and idle verification remain open.

## Milestone 2 · Control Centre

- Added device-aware CoreAudio controls, timed Keep Awake, live metrics, and a System Settings fallback for unsupported brightness. Five independent tests passed and a read-only live CoreAudio probe confirmed the Mac reported its active output and supported properties.
- Received the three handwritten sketches after baseline and added the specific Home, compact playback, and hanging clipboard layout details to the UI specification.

## 1 December 2026 · Study_Tracker

- Added the native week and day views, timed tasks, weekly goals, hackathon link drops, milestone editing, and reminder actions. Writes use version checks and patch the existing account data.
- Independent QA passed four native tests, 30 web tests and one real Express/PostgreSQL integration test with temporary accounts. The production web build passed. Checked stale writes, account isolation, and preservation of web edits.
- Recorded the Study_Tracker backend and web changes in local commit `95085a2`. Live macOS sign-in, browser dragging and notification presentation still need verification with a matching backend.

## 1 December 2026 · Chrome Workspaces

- Added opt-in tab access, local workspace storage, current and selected tab capture, group capture, explicit save-and-close, ordered restoration, recovery snapshots, reminders, and optional Study task association.
- Independent QA passed four native tests and 42 extension tests plus typecheck and production build. A disposable Chromium profile exercised the production tab operations with a test command peer. It verified pre-commit tabs stayed open and restored order, URL anchors, group title, and group color. The native tests verified persistence before issuing the close acknowledgment.
- Applied and rebuilt the original extension checkout and recorded the changes in local commit `025e321`. Its four existing modified files match the baseline patch byte for byte.

## 1 December 2026 · Sketch-guided Home

- Placed playback beside the Study date and pending-task glance at regular widths. The volume strip provides Study access on narrower displays. Added a compact lyrics button where the display geometry has room.
- Independent QA passed the six targeted layout, playback, and lyrics tests and reviewed native renders at both widths and in compact mode. Live keyboard traversal and signed-in rendering remain open.

## Integrated build

- All 75 native tests passed, including the local socket and named pasteboard tests. The release bundle passed strict signature verification using ad hoc signing after the configured Keychain signing process stalled.
- The System HUD also passed three independent tests for key pairing, capability changes, and interruption policy. Physical media keys remain a live check.

## Live Chrome native messaging

- Ran the production Chrome extension and native host against the real Mac bridge and workspace store using a disposable Chrome for Testing profile, Unix socket, and archive. Saved two grouped tabs, verified the owner-only archive and closure of the original tabs, and restored tab order, group name, group color, and URL anchor.
- The independent testing agent rebuilt the fixture and repeated the live round trip successfully with a fresh temporary Chrome profile. Both runs granted tab permissions in the test manifest and exercised the transport and browser operations through the Mac workspace service.
- Rebuilt and verified the signed release, replaced the previous bundle at the existing host path, and confirmed the new app was running. The previous bundle is available at `build/.replacement.LFoMGO/previous.app` for rollback.

## Larger sketch-based redesign

- Rechecked the handwritten layout and expanded Home from 464 to 840 points on displays with room. Added larger artwork and controls, month and week calendar layouts with selectable tasks, and direct module actions. Compact playback shows the title and an available timed lyric. Clipboard cards now hang at staggered heights and show timestamps.
- Reviewed seven native fixture renders and fixed the Home task action to use the version of the displayed checklist or planner data. Independent QA passed 17 targeted checks, and the final full suite passed all 75 tests.
- Replaced the running bundle with the verified release. The WindowServer reported the 864-point hosting window on the 1,470-point built-in display. The prior bundle is available at `build/.redesign.OHx1GW/previous.app`.

## Shorter notch, floating clipboard, and reminders

- Reduced the standard expanded Home from 368 to 258 points tall, extended it to 920 points, and shifted it 78 points right while preserving physical camera alignment. Removed the top-left Home button. Verified native Home renders at wide, medium, and narrow widths.
- Restricted Shelf navigation to an explicit selection or a successfully decoded file drop. Interior clicks hold the notch open through resizing. Independent pointer QA passed 13 targeted tests.
- The third distinct clipboard copy opens an independent draggable rail outside the notch. Independent QA checked the separate panel geometry and loaded real text, link, file and image representations from named pasteboard drag providers. Live drag into a second app remains unverified.
- The water toast now defaults on, centered at the physical notch, every 20 minutes with seven-second dismissal. Independent QA confirmed the actual dismissal timer and migration. The installed app reports an active 20-minute schedule.
- All 84 native tests passed. Replaced the signed release and verified the running 1,110-point hosting window. The previous app is at `build/.shallow-notches.ugSJ84/previous.app`.

## Focus panel and Music lyrics

- Inspected Focus in the running app. Replaced the separate setup dialog with a goal, duration and mode form inside the notch. Added an active countdown and progress bar, connection status, and a Today panel on wider displays. Retained existing Chrome commands and local timers.
- Music lookup now checks the playing track and the matching local library entry. The notch identifies an Automation denial or changed track and offers Retry and Open Music. Apple Music's public catalog API exposes lyric availability without the lyric text.
- Compiled the Music AppleScript and passed all 89 native tests, including Focus start confirmation and Music response handling.

- Verified embedded library lyrics live with a disposable track. Verified the Open Music fallback with a paused Apple Music catalog track whose synced lyrics appeared in Music. Evaluated documented synced-lyrics providers. A licensed provider integration and live catalog verification require an account with synced-lyrics API access.

- Added on-demand LRCLIB lookup for personal use. The notch sends the song title and primary artist after a user action, checks the recording duration and album when needed, and keeps results in memory. The signed build loaded timed lyrics from LRCLIB during live Music playback and showed the Follow playback control. All 90 native tests passed.

- Opening Lyrics now automatically loads a timed LRCLIB match when saved lyrics are unavailable. During playback, up to three lines appear beside the closed notch. With an agent active, the left wing shows cover art alongside the agent glyph, and the right wing shows agent elapsed time. Verified the automatic lookup and the compact preview with an active agent in the signed build. All 90 native tests passed.

- Redesigned the expanded lyrics reader with larger native typography, a centered active line, faded surrounding lines and animated following that respects Reduce Motion. Opening Lyrics gives the reader its full height. Verified the rendered active line during live Music playback. The current checkout passed all 97 native tests.


## 2026-12-02 — Keep Awake system sleep override

- Implemented the user-authorized `pmset -a disablesleep` workaround behind the existing Keep Awake button/duration menu, with macOS administrator authorization for start/stop. The app retains its idle-display assertion while running, disables repeated clicks during authorization, reads durable session state after relaunch, and reports failures without claiming restoration.
- Added a separately signed `island-keep-awake` executable, installed as a root-owned copy with a system LaunchDaemon before applying the override. The helper atomically persists and syncs the original effective SleepDisabled setting, deadline, boot time, and transaction phase before mutation. Kernel locks serialize transactions and remain held by in-flight pmset subprocesses if the parent dies. Recovery retries interrupted starts and failed stops, restores at expiry or boot, verifies the setting before removing the journal, and survives app exit. Changing durations retains the original setting; indefinite sessions end at restart.
- Verification: `./scripts/test.sh` passed all 100 native tests outside the workspace sandbox (46 app tests and 54 core tests). The sandboxed run was limited by the existing AF_UNIX bind restriction; the host run passed that test. Tests include disk journal reload, both original setting values, expiry, restart, duration changes, failed/denied commands, failed commits/read-back, child lock retention, and shell/AppleScript compilation without execution.
- `./scripts/bundle.sh` built the signed local bundle, including the helper; deep/strict code-sign verification passed outside the sandbox. Read-only host pmset format and signed helper status checks passed, and the bundled helper rejected an unprivileged start without changing settings. Live administrator approval, actual closed-lid operation, timed restore after forced app termination, and reboot restoration remain pending. No privileged helper was installed and no power settings were changed during verification.
- Added [Keep Awake recovery and manual recovery instructions](KEEP_AWAKE.md). The workaround's global sleep-policy, battery/heat and restart semantics are explicit; it is not claimed as Apple's supported closed-lid API.

- Updated the closed-notch preview with bold type, dimmer surrounding lines, and animated scrolling through a fixed three-line viewport. Verified the active line changed after a seek in live Music playback. All 100 native tests passed.


## 2026-12-02 — Scoped Study Tracker workflow changes

- Kept Study and notch geometry unchanged. Removed previous-day unticked tasks from Today and removed overdue coloring for dated calendar tasks; their records remain available on the assigned dates. Today’s scheduled entries no longer carry earlier days forward.
- Replaced task/weekly-goal creation entry points with labeled website actions that open Chrome using the selected calendar date where applicable. Preserved existing task editing, completion, and unrelated link behavior.
- Added the inline hackathon-only creation form with name, website link, and registration date/time in India time. Save/Cancel and all three fields fit in the existing Study height. Added compatibility with older servers through their existing authenticated, versioned whole-state endpoint: a fresh matching account/version is required, unrelated/unknown state is preserved, and explicit capability restrictions are never bypassed.
- Added the numbered exclamation indicator to the Study dashboard and panel, opening a scrollable deadline list with milestone types, relative urgency and exact dates. The window covers today and the next three India-time days, retains elapsed times until midnight, excludes previous-day daily tasks and completed work, and needs no notification permission. Existing optional system notifications are unchanged.
- Verification: all 105 native tests passed via `./scripts/test.sh --disable-sandbox` on the host (50 app and 55 core tests). New tests cover India midnight/window boundaries, old/completed daily tasks, milestone counts, selected-day website URLs, quick-add fields, and legacy account/version/permission guards with unknown-field preservation. The workspace sandbox alone still blocks the existing AF_UNIX bind and AppleScript compilation checks; both passed on the host. `./scripts/bundle.sh` and deep/strict signature verification passed.
- Live signed-bundle checks passed for the numbered badge and matching deadline list, scrolling to the final item, Today without old overdue tasks, the compact hackathon form and input/Cancel flow, and Add on web opening the current date in a new Chrome tab. No live personal account records were written. End-to-end hackathon persistence using a disposable account, actual deadline notification delivery, and live date-boundary rollover remain manual checks.

- Verified that the closed-notch lyrics button dismisses the live preview. Clipboard regression tests cover re-copying an earlier clip and keeping the right-aligned rail on-screen beside a tall notch on a short display. All 105 native tests passed.

- Added click-to-paste to the floating clipboard rail. It uses the current foreground app and macOS event-posting permission. The signed build passed all 105 native tests, including drag representation coverage. Cross-app paste and drop remain to be verified live.


## 2026-12-02 — File shelf drag-out repair

- Replaced SwiftUI's drag gesture on the shelf tile Button inside its horizontal ScrollView with a dedicated AppKit NSDraggingSource. Mouse-up still opens details; movement past the drag threshold starts a native file-URL drag. Right-click and keyboard/accessibility actions remain on the existing SwiftUI control. The details icon is also a drag source.
- The native source exports the original file/folder URL with a copy-only operation, checks availability at drag time, and leaves original files and shelf references in place. The panel keeps receiving mouse events and suspends hover dismissal for the duration of the native drag.
- Verification: `./scripts/test.sh` passed 107 tests (52 app tests and 55 core tests). Added regressions for file/folder URL export, filenames with spaces/special characters, unavailable files, click/drag threshold, and original-file safety. The six shelf-focused tests passed after the details-icon change. `./scripts/bundle.sh` built the signed app; deep/strict signature verification passed. A transient codesign input/output error required a packaging retry.
- A live Finder drag could not be completed because the computer-control tool returned an expired continuation error. Live drag-out, cancellation, context-menu, and inactive-app interaction remain to be confirmed on the signed app. The app was not restarted automatically, preserving any in-memory unpinned shelf references.


## 2026-12-02 — Running shelf build checked

- Follow-up report clarified that outward dragging produced no preview. A read-only process check showed the running island predated the built drag repair. Preserved the existing shelf reference by pinning it through its exposed accessibility action, stopped the outdated process, and launched the updated signed bundle.
- Live UI confirmed the pinned shelf item survived relaunch and was present in the updated app. No new source changes were made during this follow-up. A separate temporary plain-text fixture was prepared for a local Finder drop test, but the Finder computer-control connection failed with an expired continuation before that test could run. Outward drop success remains unverified; the updated process is now available for the user's check.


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


## 2026-12-04 — Remaining command-centre integration committed

- Recorded the remaining coupled island presentation/model/controller changes and app service wiring. Focus, lyrics, hydration, clipboard rail, workspace transport/views, Study links, and system-control capability states now use the integrated native surface rather than pending standalone components. The old session composer and production demo/preview launch routes are removed as in the existing working-tree changes.
- Recorded the remaining layout, focus, hydration-policy, media-HUD and lyric-disclosure regressions, along with existing architecture/UI/test documentation and local Swift launch configurations. No credentials or machine-specific absolute paths are present in the launch file.
- Verification: the isolated proposed final snapshot and the complete working tree each passed 107 native tests (52 app and 55 core). Both signed local bundles built and verified. These are final-snapshot checks; the presentation and service commits are coupled integration steps. No running app was relaunched and no new live account, Chrome, permission, hardware, fullscreen, clipboard-paste or power-policy checks were performed. The live checks in the test plan remain open.
