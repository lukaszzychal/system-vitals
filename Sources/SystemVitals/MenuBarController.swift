import AppKit
import Observation
import SwiftUI
import SystemVitalsCore

/// Owns the combined menu bar item (by default CPU · RAM · temperature), the sampler and the panel.
@MainActor
final class MenuBarController: NSObject, NSApplicationDelegate {
    private static let autosaveName = "SystemVitals"
    /// Points from the right edge of the menu bar for the first launch.
    private static let initialPosition = 120.0
    private static let sampleInterval: TimeInterval = 2
    private static let titlePadding: CGFloat = 8

    private var item: NSStatusItem?
    private let popover = NSPopover()
    private let model = VitalsModel()
    private let sampler = VitalsSampler()
    private let processSampler = ProcessSampler()
    private let notifier = AlertNotifier()
    private lazy var alertMonitor = AlertMonitor(model: model, notifier: notifier)
    private var fitting = BarFitting()
    private var fitCheck: Task<Void, Never>?
    private var settingsWindow: NSWindow?
    private var historyWindow: NSWindow?
    private let historyStore = HistoryStore()
    private lazy var historyRecorder = historyStore.map { HistoryRecorder(store: $0) }
    /// A development copy must not overwrite the installed app's widget data.
    private let widgetPublisher =
        CommandLine.arguments.contains("--second-instance") && !CommandLine.arguments.contains("--publish-widget")
        ? nil : WidgetPublisher()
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
        observeRoom()
        sampler.start(every: Self.sampleInterval) { [weak self] reading in
            Task { @MainActor in self?.model.reading = reading }
        }
        notifier.onClick = { [weak self] in self?.showPanel() }
        notifier.onPermission = { [weak self] in self?.model.notificationsAllowed = $0 }
        model.openAlertSettings = { [weak self] in self?.showAlertSettings() }
        // Development and screenshots: open the window straight away.
        // A development copy must not point the browsers at its own build.
        if !CommandLine.arguments.contains("--second-instance") { NativeHostInstaller.install() }
        if historyStore != nil { model.openHistory = { [weak self] in self?.showHistory() } }
        alertMonitor.onCheck = { [weak self] reading, groups, alertCount in
            let point = HistoryPoint(reading)
            self?.historyRecorder?.record(point, apps: groups)
            self?.widgetPublisher?.publish(
                point, apps: groups, totalMemoryBytes: reading.memory?.totalBytes ?? 0, alertCount: alertCount,
                pluggedIn: reading.battery?.isPluggedIn)
        }
        if CommandLine.arguments.contains("--open-alert-settings") { showAlertSettings() }
        if CommandLine.arguments.contains("--open-history") { showHistory() }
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

    /// Redraws the item whenever the snapshot, the alerts or the bar settings change.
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
        let levels = AlertLevel.byBarValue(model.alerts)
        let chosen = model.menuBarLayout.metrics(mode: model.barMode, levels: levels)
        func title(_ metrics: [Metric]) -> NSAttributedString {
            MenuBarTitle.attributed(
                MenuBarLabel.segments(for: snapshot, metrics: metrics), style: model.labelStyle, levels: levels)
        }
        let metrics: [Metric]
        var length = NSStatusItem.variableLength
        let compact = chosen.count - barValueCount(chosen)
        let dropped = compact + fitting.dropped
        if model.barMode == .rotating {
            let turns = BarFitting.turns(chosen, dropping: dropped)
            metrics = BarFitting.turn(of: turns, now: ProcessInfo.processInfo.systemUptime)
            // As wide as the widest turn, so the item neither jumps nor stops fitting halfway round.
            if turns.count > 1 {
                length = (turns.map { title($0).size().width }.max() ?? 0).rounded(.up) + Self.titlePadding
            }
        } else {
            metrics = BarFitting.kept(chosen, dropping: dropped, levels: levels)
        }
        if item?.length != length { item?.length = length }
        button.attributedTitle = title(metrics)
        let alerts = model.alerts.isEmpty ? "" : ", alerty: \(model.alerts.count)"
        let label = metrics.isEmpty ? "System Vitals" : MenuBarLabel.text(for: snapshot, metrics: metrics)
        button.setAccessibilityLabel(label + alerts)
        if !isItemVisible || fitting.isWaiting, fitCheck == nil { scheduleFitCheck() }
    }

    private func barValueCount(_ chosen: [Metric]) -> Int {
        BarFitting.visibleCount(of: chosen.count, mode: model.barMode, limit: model.barValueLimit)
    }

    /// False while macOS hides the item; it reports a change after about half a second.
    private var isItemVisible: Bool { item?.button?.window?.occlusionState.contains(.visible) ?? true }

    /// The room changes with the front app's menu, and after the settings changed or the screen woke up.
    private func observeRoom() {
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(
            self, selector: #selector(frontAppChanged), name: NSWorkspace.didActivateApplicationNotification,
            object: nil)
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.screensDidWakeNotification] {
            workspace.addObserver(self, selector: #selector(roomChanged), name: name, object: nil)
        }
        NotificationCenter.default.addObserver(
            self, selector: #selector(roomChanged), name: NSApplication.didChangeScreenParametersNotification,
            object: nil)
        observeBarSettings()
        frontAppChanged()
    }

    private func observeBarSettings() {
        withObservationTracking {
            _ = (model.menuBarLayout, model.labelStyle, model.barMode, model.barValueLimit)
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.roomChanged()
                self?.observeBarSettings()
            }
        }
    }

    @objc private func frontAppChanged() {
        let app = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? ""
        fitting.frontAppChanged(to: app, now: ProcessInfo.processInfo.systemUptime)
        updateButton()
        scheduleFitCheck()
    }

    @objc private func roomChanged() {
        fitting.reset()
        updateButton()
        scheduleFitCheck()
    }

    /// Gives macOS time to place the item, then drops a value if it is still hidden; repeats until it shows.
    private func scheduleFitCheck() {
        fitCheck?.cancel()
        fitCheck = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(900))
            guard !Task.isCancelled, let self else { return }
            fitCheck = nil
            // Under an open panel the item must not change its width: the panel would move with it.
            guard !popover.isShown else { return }
            let before = fitting.dropped
            let chosen = model.menuBarLayout.metrics(
                mode: model.barMode, levels: AlertLevel.byBarValue(model.alerts))
            fitting.settled(
                isVisible: isItemVisible, values: barValueCount(chosen), now: ProcessInfo.processInfo.systemUptime)
            if fitting.dropped != before { updateButton() }
        }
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
        notifier.refreshPermission()  // may have changed in System Settings
        panelHost.rootView = AnyView(VitalsPanel(model: model))
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    private func showAlertSettings() {
        // Tall enough to show every rule; never taller than the screen.
        let height = min(780, (NSScreen.main?.visibleFrame.height ?? 800) - 80)
        settingsWindow = present(
            settingsWindow, title: "Ustawienia alertów", size: NSSize(width: 460, height: height),
            content: AlertSettingsView(model: model))
    }

    private func showHistory() {
        guard let historyStore else { return }
        let height = min(820, (NSScreen.main?.visibleFrame.height ?? 820) - 80)
        historyWindow = present(
            historyWindow, title: "Historia", size: NSSize(width: 620, height: height),
            content: HistoryView(store: historyStore))
    }

    /// Brings `existing` to the front, or builds a window around `content` first.
    private func present(_ existing: NSWindow?, title: String, size: NSSize, content: some View) -> NSWindow {
        popover.performClose(nil)
        let window =
            existing
            ?? {
                let window = NSWindow(contentViewController: NSHostingController(rootView: content))
                window.title = title
                window.styleMask = [.titled, .closable, .resizable]
                window.isReleasedWhenClosed = false
                window.delegate = self
                window.setContentSize(size)
                window.center()
                return window
            }()
        // A menu bar app is never "active" by itself: bring the window to the front explicitly.
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        return window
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
            Task { @MainActor in
                self?.model.appList = list
                self?.model.tabReports = BrowserTabsFiles.loadReports()
            }
        }
    }

    func popoverDidClose(_ notification: Notification) {
        panelHost.rootView = AnyView(EmptyView())
        processSampler.stop()
        model.appList = nil
        model.tabReports = [:]
    }
}

extension MenuBarController: NSWindowDelegate {
    /// Drop a closed window: kept around, its SwiftUI view would keep re-rendering.
    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        // AppKit may keep a closed window around for a while; detach the SwiftUI content right away.
        window.contentViewController = nil
        if window === settingsWindow { settingsWindow = nil }
        if window === historyWindow { historyWindow = nil }
    }
}
