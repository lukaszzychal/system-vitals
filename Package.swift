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
        // Desktop widget, packed into the app as an extension by scripts/build-app.sh.
        // Xcode links app extensions with this entry point; with the plain `main` the process exits at
        // once and macOS never lists the widget.
        .executableTarget(
            name: "SystemVitalsWidget", dependencies: ["SystemVitalsCore"],
            linkerSettings: [.unsafeFlags(["-Xlinker", "-e", "-Xlinker", "_NSExtensionMain"])]),
        // Native messaging host for the browser extension, packed into the app by scripts/build-app.sh.
        .executableTarget(name: "SystemVitalsBrowserHost", dependencies: ["SystemVitalsCore"]),
        .testTarget(name: "SystemVitalsCoreTests", dependencies: ["SystemVitalsCore"]),
    ]
)
