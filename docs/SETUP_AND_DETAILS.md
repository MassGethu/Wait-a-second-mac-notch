# Setup and technical notes

A macOS menu-bar app whose main surface is a black pill wrapped around the MacBook's camera notch.
It mirrors and controls the Wait a Second Chrome extension's focus session, shows the doomscroll
counter like the Android doomscroll island, records Mac screen time locally, and has a
Statistics + Insights window with the phone's rules.

See the [feature matrix](FEATURE_MATRIX.md) and [verification log](PROGRESS.md) for the command centre's current capabilities and testing status.

> "Don't block the app. Block the distraction." Detect → Pause → Reflect → Decide.

Related projects:
- Chrome extension: `~/Wait a Second_extension` stays the detector and enforcer inside Chrome.
- Android app: `~/AndroidStudioProjects/WaitaSecond`.

## Build and run

Requires macOS 14+ and Swift 6. Works with **Xcode** (used on this Mac: Xcode 27.2, Swift 6.4.2)
or with Command Line Tools alone. `scripts/toolchain.sh` picks Xcode automatically when
`/Applications/Xcode.app` exists, by setting `DEVELOPER_DIR` for that script only, so no
`sudo xcode-select` is needed. Each script prints the toolchain it chose.

```bash
./scripts/test.sh                      # unit tests (Swift Testing)
./scripts/bundle.sh                    # builds build/WaitaSecondIsland.app (ad-hoc signed)
open build/WaitaSecondIsland.app
```

### Try the island

Hover briefly over the camera to unfold the island. Click the header to keep it open while moving the pointer away. A second header click or an outside click dismisses it. The hourglass menu includes **Open Island** and **Expand on Hover** for click-only use.

- **Media** shows playback, transport, a seek bar and output volume. In live mode, start playback in Music or Spotify. Availability depends on the player and macOS permissions.
- **Shelf** keeps file references for this launch. Drag files or folders from Finder to the notch, or use the plus button. Drag a tile into another app or use its context menu to reveal or remove it.
- **Controls** groups display, audio and system actions. **Focus** keeps the existing extension controls and statistics together.

**In Xcode:** open `Package.swift` (there's no `.xcodeproj` to maintain). The schemes are
`WaitaSecondIsland` (the app), `island-host` and `WaitaSecondIsland-Package` (all targets plus
tests). ⌘U runs the tests. From the command line:

```bash
xcodebuild test -scheme WaitaSecondIsland-Package -destination 'platform=macOS' -derivedDataPath build/DerivedData
```

Running the app from Xcode skips the `.app` bundle. It still works (it sets itself to menu-bar
only at launch), but Chrome's host path points at `build/WaitaSecondIsland.app`, so use
`scripts/bundle.sh` to test the Chrome bridge.

Connect it to Chrome once (the ID is shown at chrome://extensions with Developer mode on):

```bash
./scripts/install-host.sh <extension-id>   # writes ~/Library/Application Support/Google/Chrome/NativeMessagingHosts/com.waitasecond.island.json
```

Then reload the extension. From then on, Chrome starts `island-host` (inside the .app), which opens
the island if it isn't running. Move the pointer onto the notch to show the controls.

### Chrome Workspaces

In the Wait a Second extension, open **Settings → Chrome Workspaces → Allow tab access**. Open **Workspaces** from the island's Home menu. Save the current Chrome window, highlighted tabs, or active group. **Save and Keep Open** is the default. **Save and Close** checks the captured tabs again after the Mac confirms the save. Automatic recovery snapshots are opt-in and stored locally on the Mac.

Restore reopens normal Chrome windows with supported tabs in order and restores group details and URL anchors. General page scroll, playback position, and drafts are beyond the current restore support.

## Layout

| Path | What it is |
|---|---|
| `Sources/IslandCore/` | Pure logic, unit-tested: `FocusSnapshot` (countdown from timestamps, mirrors the extension's `timer.ts`), `Clock` (formatting), `NotchGeometry` (notch rect from `NSScreen` values), `Doomscroll` / `PlusOneDetector` / `Quiet` |
| `Sources/WaitaSecondIsland/IslandPanelController.swift` | Borderless, non-activating, click-through `NSPanel` above the menu bar, on all Spaces and over full-screen apps; repositions when displays change |
| `Sources/WaitaSecondIsland/IslandView.swift` | SwiftUI pill: wings either side of the notch, expanded "Today" row, "+1" pop and bounce |
| `Sources/WaitaSecondIsland/IslandModel.swift` | Observable state: session snapshots from Chrome, hover, and live scrolling activity |
| `Sources/IslandCore/Bridge.swift`, `UnixSocket.swift` | Message contract with the extension, framing, socket helpers |
| `Sources/WaitaSecondIsland/BridgeServer.swift` | The app's socket server: snapshots in, commands out |
| `Sources/island-host/main.swift` | Native-messaging host: relays frames between Chrome (stdin/stdout) and the app socket |
| `scripts/install-host.sh` | Registers the host with Chrome for one extension ID |
| `scripts/bundle.sh`, `Resources/Info.plist` | Builds the `.app` (`LSUIElement`, ad-hoc `codesign -s -`) |
| `Sources/IslandCore/Usage.swift`, `UsageLog.swift` | Mac screen time: `UsageAggregator` (port of the phone's), and owner-only storage (raw events 8 days, day summaries 90 days) |
| `Sources/IslandCore/Stats.swift`, `Insights.swift`, `InsightCopy.swift` | The extension's 30-day `STATS` reply; `DoomscrollTrend` and `InsightEngine` (ports of the phone's); card wording |
| `Sources/WaitaSecondIsland/UsageRecorder.swift` | Records the front app, display sleep/wake and lock/unlock (no permission prompt) |
| `Sources/WaitaSecondIsland/StatsModel.swift`, `StatsView.swift` | Statistics + Insights window (SwiftUI, Swift Charts) |
| `Tests/IslandCoreTests/Fixtures/` | JSON from the extension's own `islandSnapshot()` / `islandStats()`: the bridge contract (regenerate with its `scripts/islandFixtures.ts`) |

Dev flags: `--stats` (open the window at launch), `--render-stats <folder>`
(save both tabs as PNGs when stats arrive). `WAIT_A_SECOND_ISLAND_SOCKET=/path` moves the socket for
tests, so a fake Chrome doesn't disturb the real one (Chrome never sets it).

## Built during the hackathon (Mac island)

Everything in this repository was built during the hackathon, starting 10 November 2026.

Status labels: **VERIFIED ON MAC** means run and checked on the MacBook Air (Mac17,3, macOS 26.6.2);
**UNIT-TESTED** means covered by `scripts/test.sh` only; **NOT VERIFIED** means built but not yet checked.

| Feature | Status |
|---|---|
| SwiftPM project, `.app` bundling, ad-hoc signing; builds with Xcode 27.2 or Command Line Tools | VERIFIED ON MAC (builds, signs, launches with both; 18 tests pass via `swift test` (13 at first) and `xcodebuild test`) |
| Countdown maths from timestamps (never negative, rounds up; excludes paused time a session from an older version already has) | UNIT-TESTED |
| Notch geometry from `safeAreaInsets` / auxiliary top areas; no-notch fallback | UNIT-TESTED; window centred on the notch on this Mac (checked with `CGWindowListCopyWindowInfo`) |
| Island visuals: resting pill, fake countdown, "+1" pop, 2.6 s expand to today's total | VERIFIED ON MAC (demo data; confirmed by the user on 10 Nov) |
| Real doomscroll island: stretch count and time, "+1" only for a later video in the same stretch on screen (`PlusOneDetector`), today's total; live time stops if Chrome stops confirming for 15 s | VERIFIED ON MAC with Instagram Reels (confirmed by the user on 12 Nov: "counted right"); YouTube Shorts NOT VERIFIED |
| Quiet period label ("Quiet · 24 min") during the Continue Anyway quiet period | UNIT-TESTED; NOT VERIFIED live |
| "Track Reels & Shorts" hover button while the opt-in counter is off (switches it on only; off stays in the popup) | VERIFIED ON MAC (used by the user on 12 Nov) |
| Bridge contract (`IslandCore/Bridge.swift`): snapshot decoding, commands, Chrome's 4-byte framing | UNIT-TESTED |
| Unix socket in an owner-only (0700) folder, with a same-user peer check | UNIT-TESTED |
| `island-host` relay launched by Chrome; launches the app if it isn't running | VERIFIED ON MAC with a fake-Chrome script (app launched in 3.8 s, snapshot received, host exits when Chrome closes the port); rechecked with the Xcode build on 12 Nov |
| Hover controls: +5 min, End (Strict: "End in Chrome…" opens the popup), quick Start | VERIFIED ON MAC with the live extension (confirmed by the user on 12 Nov) |
| No pausing: sessions can't be paused from the island or the extension (removed 12 Nov at the user's request); the Pause/Resume button and commands are gone | UNIT-TESTED; layout VERIFIED ON MAC with a fake-Chrome snapshot (12 Nov) |
| Live Chrome ↔ island connection | VERIFIED ON MAC (confirmed by the user on 12 Nov) |
| Doomscroll model in the extension (videos, 20 s stretches) | UNIT-TESTED; VERIFIED in Chrome on Instagram Reels (12 Nov); YouTube Shorts NOT VERIFIED |
| 30-minute Continue Anyway quiet period | UNIT-TESTED in the extension; NOT VERIFIED in Chrome |
| **Phone parity, 12 Nov** (all below) | |
| Today glance on hover: "Today · 1h 12m focus · 3 attempts · 2 redirected · 48 reels · 6 shorts" | UNIT-TESTED (snapshot); hover NOT VERIFIED on screen |
| Next schedule on hover when idle; "Deep Work started on schedule · Skip" opens on its own for 8 s; Skip (also on hover) ends a schedule-started session in its first 5 minutes, Strict included (the phone's "Skip / End") | UNIT-TESTED; notice VERIFIED ON MAC with a fake-Chrome snapshot; Skip in live Chrome NOT VERIFIED |
| Intervention mirror: "● Instagram \| Choose in Chrome" (or "Resetting…" during a Strict reset); the choice stays in Chrome | UNIT-TESTED; VERIFIED ON MAC with a fake-Chrome snapshot |
| Mac screen time: front app, opens, unlocks (pickups), first unlock, 11 pm–5 am, by hour, during focus; app names and times only | UNIT-TESTED (ports of the phone's aggregator tests, DST, storage, crash recovery); recording VERIFIED ON MAC (files 0700/0600; real apps counted) |
| Statistics + Insights window (Stats button on the island, menu ⌘S): period picker, focus totals, Light/Strict, DM check-ins, time regained, screen time + top 5 apps, Reels/Shorts 7/30 days, heatmaps, Insights cards, week recap | UNIT-TESTED (engine); VERIFIED ON MAC by screenshot with sample history run through the extension's real code; live data NOT VERIFIED |
| One Chrome at a time: the first host wins and others back off (1 s → 30 s), so two Chrome profiles can't flap the island | UNIT-TESTED (backoff); found and fixed during testing |
| Messaging check-in: the island opens on its own ("● Messages · 10 min", "Is this for <goal>?") with "Yes, for work (+10 min)" / "Take me back"; either the island or the page answers it | UNIT-TESTED (decoding and commands here; worker flow in the extension); VERIFIED ON MAC with a fake-Chrome snapshot (12 Nov): opens on its own, and the user's click on "Yes, for work" sent `DM_WORK` over the bridge; live Chrome NOT VERIFIED |
| On-device AI for Chrome: the extension sends `AI_REQUEST` (one prompt) when Chrome has no built-in model; the app answers `AI_RESULT` with Apple Foundation Models (macOS 26, Apple Intelligence on), or null. Nothing is stored or logged. `MacLanguageModel.swift`, `AiRequest` in `Bridge.swift` | UNIT-TESTED (decoding, limits, reply frame); VERIFIED ON MAC over a test socket (13 Nov) |

## Decisions (10 Nov 2026)

- Keep the Chrome extension as the in-page detector and enforcer; the island is the ambient surface
  and remote control. Bridge: Chrome Native Messaging.
- Extension changes planned: the Android doomscroll model (videos, 20 s stretch grace, sticky
  comments), the 30-minute Continue Anyway quiet period, and +5 min.
- Grayscale: skipped for now.
- Minimum macOS 14 Sonoma. SwiftPM package as the single build definition.
- 12 Nov: Xcode 27.2 installed. Kept SwiftPM (Xcode opens `Package.swift` directly) instead of
  adding an `.xcodeproj`, so there's one build setup and the scripts keep working without Xcode.
- No viewfinder or capture-like icons (same rule as Android).

## System island (Sapphire / NotchNook-style), added 28 Nov 2026

`Sources/WaitaSecondIsland/SystemMonitors.swift` (data + actions) and `IslandSystemViews.swift` (UI).

| Feature | How | Status |
|---|---|---|
| Volume HUD in the wings (icon + level bar) | CoreAudio listener on the default output device | VERIFIED on this Mac |
| Brightness HUD + slider | private DisplayServices, read every second | Slider VERIFIED (reads 44%); HUD on key press NOT VERIFIED |
| Hover panel with Focus / Media / Controls tabs, battery % | `IslandModel.Tab`, `rows(at:)` | VERIFIED (Media, Controls) |
| Now playing: artwork, title, scrubber, prev/play/next, equaliser | AppleScript to Spotify / Music (only if already running); MediaRemote for other players | Empty state VERIFIED; live track NOT VERIFIED (nothing playing). First use shows an Automation prompt |
| Charging / unplugged / low-battery (20/10/5%) / charged alerts | IOKit power-source notifications | NOT VERIFIED (needs plugging in) |
| Toggles: Sound, Keep awake, Dark mode, Wi-Fi, Lock, Screen off, Screenshot, Statistics | CoreAudio, IOPMAssertion, System Events, CoreWLAN, login.framework, pmset | States read correctly; taps NOT VERIFIED |

Limit: on macOS 15.4+ MediaRemote no longer reports what browsers play, so YouTube in Chrome shows no track (play/pause/skip keys still go through).

### Focus, clipboard and agent activity

Use **Focus → New session** to choose a goal, minutes and Light or Strict mode. Chrome runs the same start command as its popup, including paired-session rules. Reload the updated unpacked extension after building it. When the bridge is offline, **New Mac timer** runs a local countdown for this launch.

After three distinct copies, recent clips appear in a floating rail beside the notch. Drag a card into another app or click it to copy it. **Clips** opens the full history and its settings. The app skips transient and concealed clipboard entries. **Water Reminders** defaults to an interval of 20 minutes and shows a seven-second notification under the physical notch. Its menu holds the interval, snooze, and acknowledgment controls.

Run `python3 scripts/install-agent-hooks.py` after building to register Codex and Claude Code turn events. Review the new hooks in Codex if prompted. Keep the island running and allow notifications for completion banners. Other CLI agents can run a single job through `scripts/island-run <agent> [arguments...]`; the timer covers that command's lifetime.

The idle island fits the camera cutout. During a turn the left wing displays the agent and the right wing shows elapsed time. Volume and brightness produce an island HUD only when the island consumes the key. Use **Enable Media Key HUD…** in its menu to grant Accessibility access. While interception is active, unsupported audio or display routes show Unavailable in the island.

### Study_Tracker must-do radar

Open the island menu, choose **Study → Connect**, and sign in with the address and credentials of your Study_Tracker installation. The website needs the matching server changes in this phase. Use its HTTPS origin, or a loopback HTTP address for local development. The island uses the tracker session cookie and saves the address for subsequent launches.

The idle wings show today's pending must-dos. Open Study to complete or reopen an item, select its title to edit or reschedule, or use **Add task**. The arrow opens the item in the website calendar. Dates follow the website’s Asia/Kolkata calendar.

The authenticated checklist endpoint reads and updates the existing PostgreSQL account document. Each write checks its version. The island refreshes every 20 seconds, and a visible website checks every 15 seconds and on window focus. Unsaved browser work retains the website’s existing conflict workflow. A connection error leaves the last successful view in memory. Changes require an available server.

The **Upcoming** tab combines your checklist with scheduled revisions, college contests, hackathon registration or submission deadlines, worksheets, and calendar commitments. It loads planning data from the signed-in account’s existing state API when the version changes. Date-only items use 9 am India time as the default reminder anchor.

**Calendar** opens a day in the selected week. **Week** shows weekly goals and progress. With the matching Study_Tracker backend, you can add timed must-do or optional tasks, complete weekly goals, and manage hackathons where your account has access. On **Hackathons**, drop a browser link to prefill the event URL. Registration, event, and submission dates have separate fields.

Use the bell in the Study header to enable macOS notifications and choose the advance notice. An item’s bell sets a specific reminder time and an optional follow-up one hour later. Notification actions open the tracker, snooze for 15 minutes, or complete a must-do. The island queues the nearest 60 alerts with macOS, refreshes them as work changes, and keeps reminder preferences per account on this Mac.


### Student form autofill

Open **Autofill** from the island menu to save a local Keychain profile and repeated custom answers. Reload the updated unpacked Chrome extension; on a form, use its **Settings → Form autofill → Allow on this site**, then **Review form in island**. Review/deselect matches and fill selected empty fields. Existing answers stay intact; submission remains yours. Setup, verified controls, undo and manual-only widgets are documented in [Autofill](AUTOFILL.md).
