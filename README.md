# Wait a Second for Mac: notch island

A macOS menu-bar app whose main surface is a black pill wrapped around the MacBook's camera notch.
It will mirror and control the Wait a Second Chrome extension's focus session and show the
doomscroll counter, like the Android doomscroll island.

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
open build/WaitaSecondIsland.app --args --demo
```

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

`--demo` simulates a Reels stretch, with a new reel every 6 s, through the same code path as real snapshots. Use the hourglass menu-bar icon to
trigger "+1", stop scrolling, or quit. The focus session itself now comes from Chrome.

## Layout

| Path | What it is |
|---|---|
| `Sources/IslandCore/` | Pure logic, unit-tested: `FocusSnapshot` (countdown from timestamps, mirrors the extension's `timer.ts`), `Clock` (formatting), `NotchGeometry` (notch rect from `NSScreen` values), `Doomscroll` / `PlusOneDetector` / `Quiet` |
| `Sources/WaitaSecondIsland/IslandPanelController.swift` | Borderless, non-activating, click-through `NSPanel` above the menu bar, on all Spaces and over full-screen apps; repositions when displays change |
| `Sources/WaitaSecondIsland/IslandView.swift` | SwiftUI pill: wings either side of the notch, expanded "Today" row, "+1" pop and bounce |
| `Sources/WaitaSecondIsland/IslandModel.swift` | Observable state: session snapshots from Chrome, hover, and demo doomscroll data |
| `Sources/IslandCore/Bridge.swift`, `UnixSocket.swift` | Message contract with the extension, framing, socket helpers |
| `Sources/WaitaSecondIsland/BridgeServer.swift` | The app's socket server: snapshots in, commands out |
| `Sources/island-host/main.swift` | Native-messaging host: relays frames between Chrome (stdin/stdout) and the app socket |
| `scripts/install-host.sh` | Registers the host with Chrome for one extension ID |
| `scripts/bundle.sh`, `Resources/Info.plist` | Builds the `.app` (`LSUIElement`, ad-hoc `codesign -s -`) |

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
| Messaging check-in: the island opens on its own ("● Messages · 10 min", "Is this for <goal>?") with "Yes, for work (+10 min)" / "Take me back"; either the island or the page answers it | UNIT-TESTED (decoding and commands here; worker flow in the extension); VERIFIED ON MAC with a fake-Chrome snapshot (12 Nov): opens on its own, and the user's click on "Yes, for work" sent `DM_WORK` over the bridge; live Chrome NOT VERIFIED |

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
