// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "SystemVitals",
    platforms: [.macOS(.v14)],
    targets: [
        // Pure domain: snapshots, formatting, later aggregation and alert rules. No system or file I/O.
        .target(name: "SystemVitalsCore"),
        // Adapters (libproc, IOKit, notifications) and the SwiftUI menu bar app.
        .executableTarget(name: "SystemVitals", dependencies: ["SystemVitalsCore"]),
        .testTarget(name: "SystemVitalsCoreTests", dependencies: ["SystemVitalsCore"]),
    ]
)
