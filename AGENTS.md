# Wait a Second Island

- The Swift package requires macOS 14 and Swift 6. Keep AppKit and SwiftUI in `WaitaSecondIsland`, shared models and deterministic logic in `IslandCore`, and Chrome framing and relay in `island-host`.
- Preserve the notch's existing interaction, data, and real integrations. Add app services and widget views in their own files. Coordinate transient presentation through the island model or its presentation coordinator.
- Test with `./scripts/test.sh`. Build the signed local bundle with `./scripts/bundle.sh`. Verify permissions and hardware-dependent behavior with the actual bundle when available. See [the test plan](docs/TEST_PLAN.md) for sandboxed test commands.
- Study_Tracker lives alongside this repository. Use its authenticated endpoints and versioned account state. Keep server and native client changes compatible with older records and clients.
- Wait a Second's existing MV3 extension owns browser focus enforcement, video detection, and browser settings. Reuse the versioned native messaging contract and retain its frame limits and same-user socket check. The extension checkout can be outside the writable workspace.
- Use supported Apple and Chrome interfaces for new work. Keep capability and disconnection states accurate. The command centre's widgets and event system work with deterministic data and external status signals.
- Keep personal data, credentials, browser data, and account identifiers out of logs and fixtures. Use temporary data and test accounts for automated integration checks.
- Preserve existing working-tree edits. Build and test before recording a milestone. Keep commits local unless the user authorizes a push.
- Update [the feature matrix](docs/FEATURE_MATRIX.md) and [progress log](docs/PROGRESS.md) when verification changes a feature's status.
