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
            Text("Aplikacje")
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
                .frame(height: 260)
                if let message {
                    Text(message).font(.caption).foregroundStyle(.orange)
                }
                Text(footer(list))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .help(
                        "CPU: udział w całym procesorze, więc suma aplikacji zgadza się z CPU w pasku. "
                            + "Pamięć: jak w Monitorze aktywności, razem z częścią skompresowaną i w swapie, "
                            + "dlatego suma może przekroczyć fizyczny RAM.")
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
                InstanceList(group: group, cpuReady: cpuReady)
                    .padding(.leading, 22)
            }
        }
        .font(.callout)
    }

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
                        Text(process.name).lineLimit(1).truncationMode(.middle)
                        Text("\(process.pid)").foregroundStyle(.tertiary)
                        Spacer()
                        UsageColumns(cpu: cpuReady ? process.cpu : nil, memory: process.memoryBytes)
                    }
                    .font(.caption)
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
