# Test plan

## Automated checks

- Run `./scripts/test.sh` from the island repository. The test targets cover framing, socket permissions, date and duration calculations, multi-screen geometry, activity aggregation, and model presentation.
- Run `npm test` and `npm run build` from `Study_Tracker` for server, account and browser regressions. Set `TEST_DATABASE_URL` to an isolated test database to exercise the real account and checklist API. PostgreSQL 16 is installed on the baseline machine and ran this suite with a temporary cluster.
- Run `npm test`, `npm run typecheck` and `npm run build` in a writable checkout of the existing extension. Its worker integration test creates a transient bundle in `node_modules/.cache`. Use a disposable copy when the source checkout is outside the writable roots.
- Add a regression test when changing cross-process framing, date boundaries, durable save confirmation, viewer counts, reminders, or real app state transitions. Use production entry points and temporary data.

In the managed workspace, SwiftPM's compiler cache may need a writable path. These commands use a temporary module cache and disable only SwiftPM's nested sandbox. The outer workspace policy still applies.

```sh
island_module_cache="$(mktemp -d /tmp/island-swift-modules.XXXXXX)"
CLANG_MODULE_CACHE_PATH="$island_module_cache" \
  SWIFTPM_MODULECACHE_OVERRIDE="$island_module_cache" \
  ./scripts/test.sh --disable-sandbox
```

An outer workspace policy can prevent the socket round-trip test from binding. Record it separately from logic failures and repeat that test in a host environment that permits local AF_UNIX sockets.

## Live checks

| Area | Scenarios |
| --- | --- |
| Panel | Hover off/on, click, Escape, outside dismissal, keyboard traversal, Reduce Motion, and competing activities. Use a notched display and an unnotched external display. Check Spaces, hidden menu bar, and ordinary fullscreen. |
| Utilities | With Spotify and Music playing, test metadata, scrub, previous, pause and next. Drag multiple files and a folder in and out. Remove an original while its reference is retained. Copy text, images and files and test concealed pasteboard types. Check hardware volume, mute and brightness routes, permission denial, keep-awake expiry, and wake. |
| Study | Sign in to a disposable account, use Add on web to open the selected date in Chrome, create a task there, and complete it from the island. Leave a previous day unticked and verify it stays on that date without an overdue section. Check the numbered deadline indicator for today and the next three India-time days, including an elapsed deadline today. Add a hackathon in the notch with its name, URL and registration deadline; verify version conflicts retain the draft and the website receives the saved row. Then edit on the web and wait for island refresh. Exercise 401, version conflict, loss of connectivity, midnight in Asia/Kolkata, and sign-out. Verify a hackathon reminder persists through restart. |
| Focus and viewing | Start a real focus session, check extension state and persistence, end from an allowed surface. On real YouTube Shorts and Instagram Reels, verify one count per meaningful view, site attribution, time when foreground and playing, and no background accumulation after focus loss, idle, pause or sleep. |
| Workspaces | Save and reopen a disposable Chrome window. Reopen selected URLs in order and restore supported groups. Restart Chrome and the island. Simulate failure before durable acknowledgement and confirm tabs remain open. Verify recoverable metadata on a supported page. |
| Reminders and agents | Trigger hydration, Study and workspace reminders, exercise snooze/dismiss, and confirm shared priority. Run the local agent sender against the signed app and check working, input, completion and failure signals. |
| Long uptime | Compare idle CPU and memory over several hours, sleep/wake, Chrome reconnect, clipboard load, and repeated app activation. Check durable files and logs for leaks or unbounded growth. |

Capture screenshots of the running island for idle, playback, expanded and hanging clipboard states when the signed app and target display can be exercised. The existing model tests and preview renderer do not verify hardware interactions.


## Keep Awake recovery checks

See [Keep Awake](KEEP_AWAKE.md) for the recovery design and manual restore command. Use the actual signed bundle for these live checks; automated tests do not close the lid or reboot the Mac.

1. Note the original effective `SleepDisabled` value from `pmset -g`. Click Keep Awake and cancel authorization; verify no override/session is created. Approve a subsequent request and verify the root-owned helper, journal, and system LaunchDaemon are installed before sleep is disabled.
2. Exercise each duration, change duration while active, and use Turn off. Verify the original setting is retained across changes and restored after stopping. If the original was true, restoration must leave it true.
3. With the Mac ventilated and no external display, verify background work continues when the lid closes. Check AC and battery behavior on the target hardware; avoid a reboot during unsaved work.
4. Force-quit the app during a timed session. Verify the system job restores the original setting at expiry (allow launchd scheduling latency), then reopen the app and verify Off.
5. Reboot before a timed session expires and during an indefinite session. After boot/unlock, verify the job restores the original setting rather than resuming the session, with or without the app running.
6. Verify a failed restoration retains the recovery journal and retries. Do not remove the journal or uninstall the job before successful restoration. Controlled failure injection should use temporary data/test doubles; do not corrupt the live recovery record.
