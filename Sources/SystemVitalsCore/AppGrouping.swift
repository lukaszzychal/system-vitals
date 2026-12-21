/// One process as read from the kernel, with the links used to find its app.
public struct ProcessSample: Equatable, Sendable {
    public var pid: Int32
    public var parentPid: Int32
    /// The process macOS holds responsible (e.g. Safari for its WebKit XPC services).
    public var responsiblePid: Int32
    public var name: String
    /// Executable path; empty when unknown.
    public var path: String
    /// User + system CPU time since the process started.
    public var cpuTimeNanoseconds: UInt64
    /// Physical footprint, the number Activity Monitor shows as "Memory".
    public var memoryBytes: UInt64
    /// Command line including argv[0]; empty when unreadable.
    public var arguments: [String]

    public init(
        pid: Int32, parentPid: Int32, responsiblePid: Int32, name: String, path: String,
        cpuTimeNanoseconds: UInt64, memoryBytes: UInt64, arguments: [String] = []
    ) {
        self.arguments = arguments
        self.pid = pid
        self.parentPid = parentPid
        self.responsiblePid = responsiblePid
        self.name = name
        self.path = path
        self.cpuTimeNanoseconds = cpuTimeNanoseconds
        self.memoryBytes = memoryBytes
    }
}

/// An app registered with the system (one entry per running copy).
public struct RunningApp: Equatable, Sendable {
    public var pid: Int32
    public var name: String
    public var bundleID: String?

    public init(pid: Int32, name: String, bundleID: String?) {
        self.pid = pid
        self.name = name
        self.bundleID = bundleID
    }
}

public struct ProcessUsage: Equatable, Sendable {
    public var pid: Int32
    public var name: String
    /// Share of the whole machine (all cores), 0...1.
    public var cpu: Double
    public var memoryBytes: UInt64
    /// What the process does ("Karta lub ramka strony", "mcp_server_git"); `nil` when unknown.
    public var role: String?
    /// Command line with secrets masked, for the tooltip; `nil` when unreadable.
    public var commandLine: String?

    public init(
        pid: Int32, name: String, role: String? = nil, commandLine: String? = nil, cpu: Double, memoryBytes: UInt64
    ) {
        self.pid = pid
        self.name = name
        self.role = role
        self.commandLine = commandLine
        self.cpu = cpu
        self.memoryBytes = memoryBytes
    }
}

/// One running copy of an app with all its processes.
public struct AppInstance: Equatable, Sendable {
    /// The app's own pid; `nil` for groups that are not a running app.
    public var pid: Int32?
    public var processes: [ProcessUsage]
    public var cpu: Double
    public var memoryBytes: UInt64

    public init(pid: Int32?, processes: [ProcessUsage], cpu: Double, memoryBytes: UInt64) {
        self.pid = pid
        self.processes = processes
        self.cpu = cpu
        self.memoryBytes = memoryBytes
    }
}

public struct AppGroup: Equatable, Sendable, Identifiable {
    public enum Kind: Equatable, Sendable {
        /// A running app and its helpers.
        case app
        /// Processes inside an .app bundle that is not running as an app (agents, daemons).
        case bundle
        /// Loose processes sharing a name.
        case processes
    }

    public var id: String
    public var name: String
    public var kind: Kind
    public var instances: [AppInstance]

    public var cpu: Double { instances.reduce(0) { $0 + $1.cpu } }
    public var memoryBytes: UInt64 { instances.reduce(0) { $0 + $1.memoryBytes } }
    public var processCount: Int { instances.reduce(0) { $0 + $1.processes.count } }

    public init(id: String, name: String, kind: Kind, instances: [AppInstance]) {
        self.id = id
        self.name = name
        self.kind = kind
        self.instances = instances
    }
}

public enum ProcessCPU {
    /// Share of the whole machine per pid. A pid seen for the first time, or a reused pid whose counter
    /// went backwards, gets 0 instead of a made-up number.
    public static func shares(
        previous: [Int32: UInt64], current: [ProcessSample], elapsedNanoseconds: UInt64, coreCount: Int
    ) -> [Int32: Double] {
        let capacity = Double(elapsedNanoseconds) * Double(coreCount)
        var shares: [Int32: Double] = [:]
        for sample in current {
            guard capacity > 0, let before = previous[sample.pid], sample.cpuTimeNanoseconds >= before else {
                shares[sample.pid] = 0
                continue
            }
            shares[sample.pid] = Double(sample.cpuTimeNanoseconds - before) / capacity
        }
        return shares
    }
}

public enum AppGrouping {
    private static let maxParentDepth = 64

    public static func groups(samples: [ProcessSample], cpu: [Int32: Double], apps: [RunningApp]) -> [AppGroup] {
        let appsByPid = Dictionary(apps.map { ($0.pid, $0) }, uniquingKeysWith: { first, _ in first })
        let samplesByPid = Dictionary(samples.map { ($0.pid, $0) }, uniquingKeysWith: { first, _ in first })

        var builders: [String: GroupBuilder] = [:]
        for sample in samples {
            let usage = ProcessUsage(
                pid: sample.pid, name: sample.name,
                role: ProcessRole.describe(name: sample.name, arguments: sample.arguments),
                commandLine: sample.arguments.isEmpty ? nil : CommandLineMask.text(sample.arguments, limit: 400),
                cpu: cpu[sample.pid] ?? 0, memoryBytes: sample.memoryBytes)
            let owner = owner(of: sample, appsByPid: appsByPid, samplesByPid: samplesByPid)
            builders[owner.groupID, default: GroupBuilder(name: owner.name, kind: owner.kind)]
                .add(usage, instance: owner.instancePid)
        }
        return builders.map { id, builder in builder.build(id: id) }
    }

    private struct Owner {
        var groupID: String
        var name: String
        var kind: AppGroup.Kind
        var instancePid: Int32?
    }

    private static func owner(
        of sample: ProcessSample, appsByPid: [Int32: RunningApp], samplesByPid: [Int32: ProcessSample]
    ) -> Owner {
        if let app = owningApp(of: sample, appsByPid: appsByPid, samplesByPid: samplesByPid) {
            return Owner(
                groupID: "app:\(app.bundleID ?? "pid-\(app.pid)")", name: app.name, kind: .app, instancePid: app.pid)
        }
        if let bundle = outermostBundle(in: sample.path) {
            return Owner(groupID: "bundle:\(bundle.path)", name: bundle.name, kind: .bundle, instancePid: nil)
        }
        return Owner(groupID: "name:\(sample.name)", name: sample.name, kind: .processes, instancePid: nil)
    }

    /// The process itself, then whoever macOS holds responsible, then up the parent chain.
    private static func owningApp(
        of sample: ProcessSample, appsByPid: [Int32: RunningApp], samplesByPid: [Int32: ProcessSample]
    ) -> RunningApp? {
        func app(_ pid: Int32) -> RunningApp? {
            guard let app = appsByPid[pid], !isSystemService(app, samplesByPid[pid]) else { return nil }
            return app
        }
        var current: ProcessSample? = sample
        var visited: Set<Int32> = []
        while let process = current, visited.count < maxParentDepth, visited.insert(process.pid).inserted {
            if let app = app(process.pid) ?? app(process.responsiblePid) { return app }
            guard process.parentPid > 1 else { return nil }
            current = samplesByPid[process.parentPid]
        }
        return nil
    }

    /// macOS lists WebKit's XPC services (one per window or web view, plus networking and GPU) as running
    /// apps named after their client, e.g. "Safari Web Content". They are helpers, not apps.
    private static func isSystemService(_ app: RunningApp, _ sample: ProcessSample?) -> Bool {
        if app.bundleID?.hasPrefix("com.apple.WebKit.") == true { return true }
        return sample?.path.contains(".xpc/") == true
    }

    /// "/Applications/Docker.app/Contents/MacOS/x" → ("/Applications/Docker.app", "Docker").
    private static func outermostBundle(in path: String) -> (path: String, name: String)? {
        let components = path.split(separator: "/", omittingEmptySubsequences: false)
        guard let index = components.firstIndex(where: { $0.hasSuffix(".app") }) else { return nil }
        let bundle = components[index]
        return (components[...index].joined(separator: "/"), String(bundle.dropLast(4)))
    }

    private struct GroupBuilder {
        var name: String
        var kind: AppGroup.Kind
        var processesByInstance: [Int32?: [ProcessUsage]] = [:]

        init(name: String, kind: AppGroup.Kind) {
            self.name = name
            self.kind = kind
        }

        mutating func add(_ usage: ProcessUsage, instance: Int32?) {
            processesByInstance[instance, default: []].append(usage)
        }

        func build(id: String) -> AppGroup {
            let instances = processesByInstance.map { pid, processes in
                AppInstance(
                    pid: pid, processes: processes.sorted(by: AppListQuery.isHeavier),
                    cpu: processes.reduce(0) { $0 + $1.cpu },
                    memoryBytes: processes.reduce(0) { $0 + $1.memoryBytes })
            }
            return AppGroup(id: id, name: name, kind: kind, instances: instances.sorted(by: AppListQuery.isHeavier))
        }
    }
}
