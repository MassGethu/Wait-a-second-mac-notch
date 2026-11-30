# Implementation plan

Use each milestone's automated and applicable manual checks as a gate. Preserve the current public protocol and package entry points until their paired implementations can change together.

1. **Baseline.** Inspect both writable repositories and the existing extension. Capture tests, platform dependencies, and the starting implementation status. Preserve the checked-out Study reminders and agenda.
2. **Island core.** Centralize presentation priority, keep hover and panel hit geometry in sync, and add input and fullscreen preferences. Preserve the compact active states and current Home navigation. Validate on a notched and unnotched geometry.
3. **Mac utilities.** Extend music and supported lyrics display, shelf actions, hanging clipboard, system controls and HUDs, and hydration. Verify each native service through its real entry point or a deterministic service test. Keep optional controls disabled when unsupported.
4. **Study_Tracker.** Extend the existing versioned account contracts to cover the requested checklist, calendar and hackathon flows. Verify stale writes, date handling, sign-out isolation, and reminders. Preserve web ownership of the account.
5. **Wait a Second.** Reuse extension session, preset, and reporting services. Add local timer resilience and supported focus interactions. Check compatibility with the extension's strict-mode behavior and offline connection states.
6. **Chrome tracking.** Verify the current MV3 and native messaging path and the two viewing sites. Test document visibility, active tab and window, pause, reload, browser exit, idle, and sleep.
7. **Workspaces.** Add durable native storage and an explicit snapshot/restore contract. Add Chrome capture and restore, then layer in debounce, optional supported resume metadata, reminders and task links. Saving with tabs open is the default. Require durable acknowledgement before any requested tab close.
8. **Notifications and agent events.** Route reminder, agent, file, and focus events through the presentation coordinator with priority, staleness, and history. Validate the real CLI-to-app path and ordinary use while another widget is active.
9. **Polish.** Verify preferences, accessibility, battery use, long uptime, fullscreen, reconnect, and launch at login. Refresh [the feature matrix](FEATURE_MATRIX.md) with tested and outstanding capabilities.

The browser source is currently outside the writable workspace. Develop independently testable native work while resolving that dependency. Real account verification requires a configured Study_Tracker backend and test credentials.
