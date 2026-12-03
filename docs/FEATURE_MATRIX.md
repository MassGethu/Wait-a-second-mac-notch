# Feature matrix

Baseline from the 30 November 2026 working tree, which includes ongoing Study changes. Historic live checks are recorded in the README. Current automated checks and pending manual verification are in [progress](PROGRESS.md).

| Capability | Status | Baseline and remaining work |
| --- | --- | --- |
| Island core | Partial | Central presentation, shared geometry, keyboard focus and Escape, display selection, reduced motion, and fullscreen policy. Sketch-guided Home places playback beside Study on regular widths and keeps Study beside volume on narrower screens. Live keyboard traversal and fullscreen Spaces remain unverified. |
| 1. Music and lyrics | Partial | Music and Spotify use Apple Events. The player includes artwork, seek, progress, a decorative waveform, and plain or timed local lyric import. A live Music test verified that embedded lyrics display in the notch. A separate live test with a paused Apple Music catalog track verified the Open Music fallback. For personal use, opening Lyrics automatically queries LRCLIB when saved lyrics are unavailable. Verified the automatic lookup and the closed-notch lyrics preview during live Music playback. |
| 2. Notifications | Partial | Study reminders, agent status, battery events, and system HUD slots exist. A shared bounded queue, priorities, coalescing, history, and focus or quiet-period behavior remain. Third-party notification interception has no supported integration here. |
| 3. File shelf | Implemented | File and folder references, Quick Look thumbnails, metadata, open and reveal, removal, and pinned-only persistence. Drag-out now uses a native AppKit file-URL source from tiles and the details icon, with copy-only operations and panel stability through the drag. Tests cover exported file/folder URLs, click/drag threshold, ordering, restart, failed pin writes, missing references, and source-file safety. All 107 native tests passed; shelf regressions passed after the final UI change. Finder drag and thumbnail display still need a live check because computer control was unavailable. |
| 4. Hanging clipboard | Implemented | Three distinct copies reveal a floating rail outside the notch. Cards copy and drag out directly. The Clips panel retains history, pinning, deletion and shortcut settings. Only opted-in pins persist. Shortcut delivery and dragging into another app need a live check. |
| 5. Mini Control Centre | Partial | CoreAudio volume, mute and per-output capabilities, and live battery, focus and short-form counts. Keep Awake now offers the explicitly opted-in administrator-authorized pmset workaround, with a root-owned launchd recovery job, durable original-setting journal, expiry/early-stop restoration, and restoration on reboot. The 100-test native suite, signed helper status/privilege checks, installer syntax checks, and signed bundle verification passed. Live administrator approval, closed-lid behavior and reboot recovery remain unverified; see [Keep Awake](KEEP_AWAKE.md). The inherited brightness route is built-in only; hardware adjustment and external-display behavior remain open. |
| 6. Agent status | Partial | Local CLI and hooks, active run timing, input alerts, and completion alerts exist. A validated event contract, failing state, origin actions, and shared queue integration remain. |
| 7. Volume and brightness HUDs | Partial | The opted-in media-key interceptor drives compact HUDs for supported routes. Verify route changes, permissions, and hardware brightness. macOS owns the original HUD when its normal media-key action runs. |
| 8. Wait a Second | Partial | The real extension owns session state and presets. The island supports session start, countdown, add time, end, combined statistics, and local timer fallback. Island preset editing, resilient local timer persistence, and scope-compatible pause behavior remain. Earlier releases intentionally removed browser session pause. |
| 9. Study_Tracker | Implemented | Today, Calendar, Week, Upcoming, and Hackathons use the existing versioned account. Daily tasks stay on their assigned dates without overdue carryover. Non-hackathon additions open the website in Chrome; hackathons have an inline name, link and registration-deadline form, including a version-checked legacy-server add path. A numbered ! opens deadlines from today through the next three India-time days. All 105 native tests and signed-bundle UI/Chrome-routing checks passed. Disposable-account live save, URL-drop and notification-delivery checks remain. |
| 10. Shorts and Reels | Partial | Existing extension content scripts and worker calculate viewer activity, use native messaging, and provide island counters and statistics. Instagram had a historic live check. Current real Chrome verification, including YouTube Shorts and background/sleep/reload edge cases, remains. |
| 11. Chrome workspaces | Partial | Current window, highlighted tabs or group capture, local saves, close after persistence, group restore, opt-in snapshots, reminders, and Study task links. The production extension, native messaging host, and Mac workspace service passed a live save, close, and restore test in a disposable Chrome for Testing profile. General scroll, video position, and drafts remain outside restore support. |
| 12. Water reminders | Implemented | Defaults on at 20 minutes. A click-through toast appears under the physical notch for seven seconds without changing the active panel. Retains interval controls, snooze, and acknowledgments. Real timer dismissal, migration, centering, and fullscreen policy passed independent QA. |

The Screenshot control opens the separate macOS Screenshot app. Additional app-wide settings, launch at login, and long-running performance checks remain planned.


## Incremental verification — 3 December 2026

The committed branch now includes the shared reduced-motion environment key, the deterministic sleep-override recovery engine, and the India-day Study deadline window. The isolated snapshot passed 60 tests and signed bundle verification; the complete working tree passed 107 tests and signed bundle verification. Keep Awake helper installation, administrator approval, lid closure, reboot recovery, and live Study synchronization remain outside this batch. App integrations in the working tree are not all committed yet.


## Workspace foundation verification — 3 December 2026

The committed native foundation includes bounded workspace payload validation, owner-only durable archive writes, capture/close acknowledgments, opt-in recovery snapshots, and disconnect/permission states. Its isolated snapshot passed 64 tests and signed bundle verification. The complete working tree passed 107 tests and signed bundle verification. Browser transport routing and workspace UI remain in the uncommitted integration backlog; this batch does not establish end-to-end browser support.


## Lyrics service verification — 3 December 2026

The committed lyrics foundation now includes source-aware track identity, bounded lyric-file imports, Music-library reply handling, LRCLIB recording matching, and expanded/compact lyric views. The isolated snapshot passed 68 tests and signed bundle verification; the complete working tree passed 107 tests and signed bundle verification. App-model disclosure and lifecycle wiring remain in the integration backlog. This batch did not exercise Music permissions, live LRCLIB requests, or visible playback on hardware.


## Hydration foundation verification — 3 December 2026

The committed hydration service migrates the previous policy once, persists user choices, suspends reminders during unavailable sessions, and dismisses prompts after seven seconds. Its click-through overlay and shared screen-fitting geometry are committed. The isolated snapshot passed 73 tests and signed bundle verification; the complete working tree passed 107 tests and signed bundle verification. App lifecycle wiring and the model-level fullscreen policy remain in the integration backlog. Visible fullscreen and physical-display behavior were not tested in this batch.


## Keep Awake companion verification — 3 December 2026

The committed companion executable, signed packaging, authorization service, and durable-state controller build independently of the pending command-centre integration. The isolated snapshot passed 78 tests; the complete working tree passed 107 tests. Both signed local bundles built and verified. Installer syntax, mocked denial/restoration behavior, app-exit behavior, and child-lock inheritance are covered. No privileged installation or power-setting change was performed; administrator approval, lid closure, and reboot recovery still require live verification.


## Native shelf drag verification — 3 December 2026

The committed shelf now exports file/folder URLs through an AppKit drag source from tiles and the details icon. Drag operations are copy-only, retain the original files and shelf references, and suspend panel hover dismissal during the drag. The isolated snapshot passed 80 tests; the complete working tree passed 107 tests. Both signed local bundles built and verified. Actual Finder drops, cancellation, context menus, and inactive-app interaction still require a live check. Drop-acceptance navigation changes remain in the integration backlog.


## Study planning foundation verification — 3 December 2026

The committed Study foundation now includes India-time agenda projection, week/deadline input models, reminder scheduling and snooze rules, same-origin Chrome routing, and version-checked legacy hackathon payload construction. The isolated snapshot passed 86 tests; the complete working tree passed 107 tests. Both signed local bundles built and verified. Live authenticated save/sync and notification delivery remain unverified in this batch; API, app lifecycle and view wiring remain in the integration backlog.


## Study API and editor verification — 3 December 2026

The committed native client now reads versioned planning data, clears account-scoped state on account changes, gates writes by capability, and retains the version-checked legacy hackathon add path. Week navigation, standalone editors, deadline views and quick hackathon entry are committed. The isolated snapshot passed 88 native tests; the complete working tree passed 107. Both signed local bundles verified. Study_Tracker passed 30 tests with one database integration test skipped, and its production build passed. Study-panel/lifecycle wiring and disposable-account save/sync remain open.


## Clipboard history and rail verification — 4 December 2026

The committed clipboard history now bounds representations and memory, skips concealed/transient content, supports deletion and opt-in pin persistence, and provides settings and a registered shortcut. The floating rail and its click-through layout are committed, with app lifecycle wiring still pending. The isolated snapshot passed 92 tests; the complete working tree passed 107. Both signed local bundles verified. Tests use temporary pasteboards and archives. Live shortcut delivery, cross-app paste/drop and screenshot monitoring remain unverified in this batch.


## Media keys and Study panel verification — 4 December 2026

The committed media-key interceptor now pairs consumed presses/releases, leaves unsupported or modified input to macOS, and bounds authorization retries. Playback artwork uses source-aware track identity. The Study panel is connected to planning, calendar/week, deadlines and hackathon views; optional workspace links and remaining app lifecycle wiring stay in the backlog. The isolated snapshot passed 94 tests; the complete working tree passed 107. Both signed bundles verified. Actual media keys/device routes and disposable-account Study interactions were not exercised.


## Focus coordination and workspace view verification — 4 December 2026

The committed focus draft validates the existing Chrome command shape. Native focus request coordination prevents duplicate starts, waits for a confirming snapshot, clears pending state on disconnect, and retains local Mac timer behavior. Workspace capture/search/edit/reminder views are committed. Focus-panel presentation, workspace-tab/lifecycle wiring and live Chrome checks remain pending. The isolated snapshot passed 97 tests; the complete working tree passed 107. Both signed local bundles verified.


## Pointer policy and accepted-drop verification — 4 December 2026

Deterministic pointer policy helpers now distinguish body/header clicks, screen-clamped hover proximity and recently moved drawer exit delays. Their controller integration remains pending. Shelf navigation now waits for received file URLs rather than changing tabs when a drag enters; provider ordering is retained. The isolated snapshot passed 99 tests; the complete working tree passed 107. Both signed local bundles verified. Actual Finder drops and live pointer/keyboard behavior remain unverified in this batch.


## Final backlog integration verification — 4 December 2026

The remaining native presentation and service wiring is now included in the final committed snapshot, superseding the earlier incremental notes that described those paths as uncommitted. Both the isolated snapshot and complete working tree passed 107 tests and signed bundle verification. Historical live observations above remain historical; this final batch did not repeat hardware, account, Chrome, permission, fullscreen or power-recovery acceptance checks. See the test plan for those remaining checks.
