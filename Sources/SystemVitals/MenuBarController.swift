import AppKit
import Observation
import SwiftUI
import SystemVitalsCore

/// Owns the combined menu bar item (CPU · RAM · temperature), the sampler and the panel.
@MainActor
final class MenuBarController: NSObject, NSApplicationDelegate {
    private static let autosaveName = "SystemVitals"
    /// Points from the right edge of the menu bar for the first launch.
    private static let initialPosition = 120.0
    private static let sampleInterval: TimeInterval = 2

    private var item: NSStatusItem?
    private let popover = NSPopover()
    private let model = VitalsModel()
    private let sampler = VitalsSampler()
    private let processSampler = ProcessSampler()
    private let notifier = AlertNotifier()
    private lazy var alertMonitor = AlertMonitor(model: model, notifier: notifier)
    private var settingsWindow: NSWindow?
    /// The panel's content while it is open, an empty view while it is closed: a hidden SwiftUI view
    /// would still re-render on every 2-second reading (measured: +1% of a core after the first opening).
    private let panelHost = NSHostingController(rootView: AnyView(EmptyView()))

    func applicationDidFinishLaunching(_ notification: Notification) {
        Self.seedPosition()
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.autosaveName = Self.autosaveName
        item.button?.target = self
        item.button?.action = #selector(togglePanel)
        self.item = item

        popover.behavior = .transient
        popover.delegate = self
        panelHost.sizingOptions = .preferredContentSize  // the popover follows rows expanding and collapsing
        popover.contentViewController = panelHost

        observeModel()
        sampler.start(every: Self.sampleInterval) { [weak self] reading in
            Task { @MainActor in self?.model.reading = reading }
        }
        notifier.onClick = { [weak self] in self?.showPanel() }
        model.openAlertSettings = { [weak self] in self?.showAlertSettings() }
        // Development and screenshots: open the window straight away.
        if CommandLine.arguments.contains("--open-alert-settings") { showAlertSettings() }
        if model.notificationsEnabled { notifier.requestPermission() }
        alertMonitor.start()
    }

    /// Without a saved place, a new item starts at the left end of the status area, which the notch
    /// hides on MacBooks with a full menu bar. macOS keeps the user's own placement after a drag.
    private static func seedPosition() {
        let key = "NSStatusItem Preferred Position \(autosaveName)"
        if UserDefaults.standard.object(forKey: key) == nil {
            UserDefaults.standard.set(initialPosition, forKey: key)
        }
    }

    /// Redraws the item whenever the snapshot or the label style changes.
    private func observeModel() {
        withObservationTracking {
            updateButton()
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeModel() }
        }
    }

    private func updateButton() {
        guard let button = item?.button else { return }
        let snapshot = model.snapshot
        button.attributedTitle = MenuBarTitle.attributed(
            MenuBarLabel.segments(for: snapshot), style: model.labelStyle,
            levels: AlertLevel.byBarValue(model.alerts))
        let alerts = model.alerts.isEmpty ? "" : ", alerty: \(model.alerts.count)"
        button.setAccessibilityLabel(MenuBarLabel.text(for: snapshot) + alerts)
    }

    @objc private func togglePanel() {
        if popover.isShown {
            popover.performClose(nil)
        } else {
            showPanel()
        }
    }

    private func showPanel() {
        guard let button = item?.button, !popover.isShown else { return }
        panelHost.rootView = AnyView(VitalsPanel(model: model))
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    private func showAlertSettings() {
        popover.performClose(nil)
        if settingsWindow == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: AlertSettingsView(model: model)))
            window.title = "Ustawienia alertów"
            window.styleMask = [.titled, .closable, .resizable]
            window.isReleasedWhenClosed = false
            window.delegate = self
            // Tall enough to show every rule; never taller than the screen.
            let height = min(780, (NSScreen.main?.visibleFrame.height ?? 800) - 80)
            window.setContentSize(NSSize(width: 460, height: height))
            window.center()
            settingsWindow = window
        }
        // A menu bar app is never "active" by itself: bring the window to the front explicitly.
        NSApp.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    /// A second launch (or opening the app again from Finder) lands here: show the panel.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showPanel()
        return false
    }
}

extension MenuBarController: NSPopoverDelegate {
    func popoverWillShow(_ notification: Notification) {
        processSampler.start(every: 2) { [weak self] list in
            Task { @MainActor in self?.model.appList = list }
        }
    }

    func popoverDidClose(_ notification: Notification) {
        panelHost.rootView = AnyView(EmptyView())
        processSampler.stop()
        model.appList = nil
    }
}

extension MenuBarController: NSWindowDelegate {
    /// Drop the closed settings window: kept around, its SwiftUI view would keep re-rendering.
    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window === settingsWindow else { return }
        // AppKit may keep a closed window around for a while; detach the SwiftUI content right away.
        window.contentViewController = nil
        settingsWindow = nil
    }
}
