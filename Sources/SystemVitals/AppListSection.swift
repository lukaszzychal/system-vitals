import AppKit
import SwiftUI
import SystemVitalsCore

/// Apps with all their processes summed up; expand a row to see instances and processes.
struct AppListSection: View {
    @Bindable var model: VitalsModel
    @State private var expanded: Set<String> = []
    @State private var pendingQuit: PendingQuit?
    @State private var message: String?

    private static let maxRows = 40

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                Text("Aplikacje")
                InfoButton(text: Glossary.apps)
            }
            .font(.callout.weight(.medium))
            HStack(spacing: 8) {
                TextField("Szukaj aplikacji lub procesu", text: $model.appQuery)
                    .textFieldStyle(.roundedBorder)
                Picker("Sortuj", selection: $model.appSort) {
                    Text("CPU").tag(AppListQuery.Sort.cpu)
                    Text("Pamięć").tag(AppListQuery.Sort.memory)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 120)
            }
            if let list = model.appList {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(model.visibleGroups.prefix(Self.maxRows)) { group in
                            row(group, cpuReady: list.cpuReady)
                        }
                    }
                }
                // Gives way first when the panel would be taller than the screen (see VitalsPanel).
                .frame(minHeight: 120, idealHeight: 260, maxHeight: 260)
                if let message {
                    Text(message).font(.caption).foregroundStyle(.orange)
                }
                HStack(spacing: 4) {
                    Text(footer(list))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    InfoButton(text: Glossary.denied)
                }
            } else {
                Text("Wczytuję procesy…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private func row(_ group: AppGroup, cpuReady: Bool) -> some View {
        let isExpanded = expanded.contains(group.id)
        VStack(alignment: .leading, spacing: 2) {
            Button {
                if isExpanded { expanded.remove(group.id) } else { expanded.insert(group.id) }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.right")
                        .font(.caption2)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .frame(width: 10)
                    AppIcon(group: group)
                    Text(group.name).lineLimit(1).truncationMode(.middle)
                    if group.instances.count > 1 {
                        Text("×\(group.instances.count)").foregroundStyle(.secondary)
                    }
                    if group.processCount > 1 {
                        Text("\(group.processCount) proc.").font(.caption).foregroundStyle(.secondary)
                    }
                    if model.alertSettings.mutedApps[group.id] != nil {
                        Image(systemName: "bell.slash").font(.caption).foregroundStyle(.secondary)
                            .accessibilityLabel("Alerty wyciszone")
                    }
                    Spacer(minLength: 4)
                    UsageColumns(cpu: cpuReady ? group.cpu : nil, memory: group.memoryBytes)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(helpText(group))
            .contextMenu {
                Button("Zakończ") { pendingQuit = PendingQuit(groupID: group.id, force: false) }
                Button("Wymuś zakończenie") { pendingQuit = PendingQuit(groupID: group.id, force: true) }
                Divider()
                if model.alertSettings.mutedApps[group.id] == nil {
                    Button("Wycisz alerty tej aplikacji") { model.setMuted(true, group: group) }
                } else {
                    Button("Włącz alerty tej aplikacji") { model.setMuted(false, group: group) }
                }
            }
            if let pending = pendingQuit, pending.groupID == group.id {
                QuitConfirmation(group: group, force: pending.force) {
                    let failed = AppActions.quit(group, force: pending.force)
                    message = failed > 0 ? "Nie udało się zakończyć \(failed) proc. (brak uprawnień)." : nil
                    pendingQuit = nil
                } cancel: {
                    pendingQuit = nil
                }
            }
            if isExpanded {
                VStack(alignment: .leading, spacing: 6) {
                    browserTabs(group)
                    InstanceList(group: group, cpuReady: cpuReady)
                }
                .padding(.leading, 22)
            }
        }
        .font(.callout)
    }

    /// Tabs from the extension for a browser row, or how to get them.
    @ViewBuilder
    private func browserTabs(_ group: AppGroup) -> some View {
        let bundleID = group.id.hasPrefix("app:") ? String(group.id.dropFirst(4)) : ""
        if let report = model.tabReports[bundleID] {
            BrowserTabsView(report: report, sort: model.appSort) {
                BrowserTabsFiles.requestSleep(browser: bundleID, tabIDs: $0)
            }
        } else if Self.chromiumBrowsers.contains(bundleID) {
            HStack(spacing: 4) {
                Text("Karty: brak rozszerzenia System Vitals").font(.caption).foregroundStyle(.secondary)
                InfoButton(text: Glossary.browserTabsMissing)
            }
        }
    }

    private static let chromiumBrowsers: Set<String> = [
        "com.brave.Browser", "com.google.Chrome", "com.microsoft.edgemac", "org.chromium.Chromium",
        "com.vivaldi.Vivaldi",
    ]

    private func helpText(_ group: AppGroup) -> String {
        switch group.kind {
        case .app: "Aplikacja z jej procesami pomocniczymi. Prawy klik: zakończ."
        case .bundle: "Procesy z paczki \(group.name).app działające w tle."
        case .processes: "Procesy o tej samej nazwie."
        }
    }

    private func footer(_ list: AppListReading) -> String {
        "\(list.processCount) procesów w \(list.groups.count) grupach · \(list.deniedCount) systemowych bez dostępu"
            + (list.cpuReady ? "" : " · CPU po drugim pomiarze")
    }
}

private struct PendingQuit: Equatable {
    var groupID: String
    var force: Bool
}

/// Inline confirmation: a modal dialog would close the transient popover.
private struct QuitConfirmation: View {
    let group: AppGroup
    let force: Bool
    let confirm: () -> Void
    let cancel: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Text("\(force ? "Wymusić zakończenie" : "Zakończyć") \(group.name)?")
                .font(.caption)
                .lineLimit(2)
            Spacer()
            Button("Anuluj", action: cancel)
            Button(force ? "Wymuś" : "Zakończ", role: .destructive, action: confirm)
                .keyboardShortcut(.defaultAction)
        }
        .controlSize(.small)
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 6).fill(.orange.opacity(0.15)))
    }
}

private struct InstanceList: View {
    let group: AppGroup
    let cpuReady: Bool
    private static let maxProcesses = 30

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            RoleSummaryView(roles: RoleSummary.summarize(group.instances.flatMap(\.processes)), cpuReady: cpuReady)
            ForEach(Array(group.instances.enumerated()), id: \.offset) { index, instance in
                if group.instances.count > 1 {
                    HStack {
                        Text("Instancja \(index + 1)" + (instance.pid.map { " · PID \($0)" } ?? ""))
                            .font(.caption.weight(.medium))
                        Spacer()
                        UsageColumns(cpu: cpuReady ? instance.cpu : nil, memory: instance.memoryBytes)
                    }
                }
                ForEach(instance.processes.prefix(Self.maxProcesses), id: \.pid) { process in
                    HStack {
                        // The role says more than a name repeated 300 times ("Brave Browser Helper (Renderer)").
                        Text(process.role ?? process.name).lineLimit(1).truncationMode(.middle)
                        Text("\(process.pid)").foregroundStyle(.tertiary)
                        Spacer()
                        UsageColumns(cpu: cpuReady ? process.cpu : nil, memory: process.memoryBytes)
                    }
                    .font(.caption)
                    .help(processHelp(process))
                    .padding(.leading, group.instances.count > 1 ? 10 : 0)
                }
                if instance.processes.count > Self.maxProcesses {
                    Text("…i jeszcze \(instance.processes.count - Self.maxProcesses)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .foregroundStyle(.secondary)
    }
}

extension InstanceList {
    fileprivate func processHelp(_ process: ProcessUsage) -> String {
        var lines = ["\(process.name) · PID \(process.pid)"]
        if let commandLine = process.commandLine { lines.append(commandLine) }
        return lines.joined(separator: "\n")
    }
}

/// Per-role totals at the top of an expanded app, e.g. "Karta lub ramka strony · 49 proc.".
private struct RoleSummaryView: View {
    let roles: [RoleUsage]
    let cpuReady: Bool

    var body: some View {
        if !roles.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text("Według roli").font(.caption.weight(.medium))
                    InfoButton(text: Glossary.roles)
                }
                ForEach(roles, id: \.role) { role in
                    HStack {
                        Text(role.role).lineLimit(1)
                        Text("\(role.count) proc.").foregroundStyle(.tertiary)
                        Spacer()
                        UsageColumns(cpu: cpuReady ? role.cpu : nil, memory: role.memoryBytes)
                    }
                    .font(.caption)
                }
                Divider().padding(.vertical, 2)
            }
        }
    }
}

/// CPU as a share of the whole machine (so app shares add up to the menu bar CPU) and memory.
private struct UsageColumns: View {
    let cpu: Double?
    let memory: UInt64

    var body: some View {
        HStack(spacing: 6) {
            Text(cpuText).frame(width: 46, alignment: .trailing)
            Text(ByteFormat.memory(memory, decimalSeparator: Locale.current.decimalSeparator ?? ","))
                .frame(width: 64, alignment: .trailing)
        }
        .monospacedDigit()
    }

    /// One decimal below 10%, so a quiet app shows "0,4%" rather than "0%".
    private var cpuText: String {
        guard let cpu, cpu.isFinite else { return "—" }
        let percent = min(max(cpu, 0), 1) * 100
        guard percent < 9.95 else { return "\(Int(percent.rounded()))%" }
        let tenths = Int((percent * 10).rounded())
        return "\(tenths / 10)\(Locale.current.decimalSeparator ?? ",")\(tenths % 10)%"
    }
}

private struct AppIcon: View {
    let group: AppGroup

    var body: some View {
        if group.kind == .app, let pid = group.instances.first?.pid,
            let icon = NSRunningApplication(processIdentifier: pid)?.icon
        {
            Image(nsImage: icon).resizable().frame(width: 16, height: 16)
        } else {
            Image(systemName: group.kind == .bundle ? "shippingbox" : "gearshape")
                .foregroundStyle(.secondary)
                .frame(width: 16, height: 16)
        }
    }
}
