// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "WaitaSecondIsland",
    platforms: [.macOS(.v14)],
    targets: [
        // Pure logic (timing, notch geometry, bridge, screen time, insights). No AppKit, so it is unit-testable.
        .target(name: "IslandCore"),
        // The menu-bar app: notch panel and SwiftUI island.
        .executableTarget(name: "WaitaSecondIsland", dependencies: ["IslandCore"]),
        // Native-messaging host that Chrome launches; relays frames to the app's Unix socket.
        .executableTarget(name: "island-host", dependencies: ["IslandCore"]),
        .executableTarget(name: "island-keep-awake", dependencies: ["IslandCore"]),
        .testTarget(name: "IslandPreviewTests", dependencies: ["WaitaSecondIsland"]),
        // Fixtures/ holds JSON produced by the extension (scripts/islandFixtures.ts there): the bridge contract.
        .testTarget(name: "IslandCoreTests", dependencies: ["IslandCore"], resources: [.copy("Fixtures")]),
    ]
)
