import AppKit

// Plain AppKit start-up: NSStatusItem lets us seed the item's position (see MenuBarController).
MainActor.assumeIsolated {
    if CommandLine.arguments.contains(AppListDump.argument) { AppListDump.run() }
    if CommandLine.arguments.contains(AppListDump.alertsArgument) { AppListDump.runAlerts() }
    SingleInstance.claim()
    let app = NSApplication.shared
    let controller = MenuBarController()
    app.delegate = controller
    app.setActivationPolicy(.accessory)  // menu bar only, no Dock icon
    withExtendedLifetime(controller) { app.run() }  // the delegate property is weak
}
