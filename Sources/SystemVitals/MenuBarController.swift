import AppKit
import SwiftUI
import SystemVitalsCore

/// Owns the combined menu bar item (CPU · RAM · temperature) and the panel shown under it.
@MainActor
final class MenuBarController: NSObject, NSApplicationDelegate {
    private static let autosaveName = "SystemVitals"
    /// Points from the right edge of the menu bar for the first launch.
    private static let initialPosition = 120.0

    private var item: NSStatusItem?
    private let popover = NSPopover()
    private var snapshot = VitalsSnapshot.unknown

    func applicationDidFinishLaunching(_ notification: Notification) {
        Self.seedPosition()
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.autosaveName = Self.autosaveName
        item.button?.target = self
        item.button?.action = #selector(togglePanel)
        self.item = item

        popover.behavior = .transient
        popover.contentViewController = NSHostingController(rootView: VitalsPanel(snapshot: snapshot))
        updateButton()
    }

    /// Without a saved place, a new item starts at the left end of the status area, which the notch
    /// hides on MacBooks with a full menu bar. macOS keeps the user's own placement after a drag.
    private static func seedPosition() {
        let key = "NSStatusItem Preferred Position \(autosaveName)"
        if UserDefaults.standard.object(forKey: key) == nil {
            UserDefaults.standard.set(initialPosition, forKey: key)
        }
    }

    private func updateButton() {
        guard let button = item?.button else { return }
        let text = MenuBarLabel.text(for: snapshot)
        button.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        button.title = text
        button.setAccessibilityLabel(text)
    }

    @objc private func togglePanel() {
        guard let button = item?.button else { return }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }
}
