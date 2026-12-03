# Architecture

## Native app

`main.swift` launches a Swift 6 AppKit accessory app. `AppDelegate` composes services and installs the menu-bar entry. `IslandPanelController` chooses a display using AppKit notch geometry, positions the nonactivating panel, and manages pointer events and click-through. `IslandView` and feature views draw the bezel-connected island. `IslandModel` owns the current tab, activity snapshots, and temporary display state. Its row calculation supplies both the view and the panel hit region.

| Layer | Ownership |
| --- | --- |
| `IslandCore` | Notch geometry, focus time, usage aggregation, transport framing, and messages |
| `WaitaSecondIsland` | Panel, SwiftUI views, system integration, activity recording, and account UI |
| `island-host` | Short-lived Chrome native messaging relay to the Swift app |
| `IslandCoreTests`, `IslandPreviewTests` | Pure logic, protocol fixtures, and AppKit-adjacent model tests |

The existing dashboard offers media, focus, Study, files, clipboard, and system controls. `SystemServices` owns system monitoring. AppKit workspace notifications feed `UsageRecorder`, and `UsageLog` stores foreground app identifiers and durations locally. UserDefaults hold preferences. At baseline the clipboard, file shelf, and offline focus timer are memory-only.

## Integration boundaries

### Study_Tracker

The sibling `Study_Tracker` repository runs a React/Vite web app with an Express API and PostgreSQL account documents. `StudyTracker` uses the existing login cookie, polls authenticated checklist snapshots, and sends compare-and-set writes with account ID and expected version. The in-progress agenda reads the corresponding version of `/api/state` and projects dates from actual account data. `StudyReminders` uses UserNotifications. Preserve Asia/Kolkata calendar dates and version checks when extending the client. The web app owns the underlying scheduling and account rules.

### Wait a Second and Chrome

The actual MV3 extension is at `~/Wait a Second_extension`, outside the two configured writable roots. Its React popup and TypeScript service worker own focus enforcement, presets, Chrome storage, and YouTube/Instagram page detection. Native messages travel between the extension and `island-host` over Chrome-framed stdio, then to `BridgeServer` over an owner-only Unix socket with same-user peer verification. Chrome's host registration allows one extension ID. The Swift app receives focus and viewing snapshots and sends the existing protocol's commands.

The workspace feature uses separate messages on the existing bridge. Chrome's optional tab and group permissions enable tab capture and ordered restore. The island writes workspaces to an owner-only archive and acknowledges the durable write before Chrome can close an explicitly selected set. The extension checks tab identity, window, URL and grouping again before closing. Recovery snapshots are opt-in and bounded.

### Native integrations

The baseline uses CoreAudio for volume, IOKit for battery and keeping the system awake, and Apple Events for Music and Spotify. Its legacy system-wide now-playing fallback loads private MediaRemote. Hardware brightness loads private DisplayServices, and the Lock action uses a private login.framework symbol. These dependencies have varying OS support. Use supported interfaces for new integrations and surface limitations in the UI.

`AgentActivity` accepts local status signals, including the CLI sender and hooks. Its existing Codex log reader depends on a local log format. Keep status ingestion and display separate from any agent runtime. The baseline also includes an inherited optional Foundation Models bridge for the existing Chrome extension, which needs an explicit compatibility decision against the new app's non-AI requirement.

## Module ownership

Implement feature state in dedicated services. Use the central presentation policy for transient priority and interruption. Keep user-selected panels and long-running activities independent so an expiring HUD can reveal the prior activity. Browser and account data stay owned by their respective systems, with versioned contracts and clear disconnected states in the island.
