import Testing

@testable import SystemVitalsCore

private func process(
    _ pid: Int32, parent: Int32 = 1, responsible: Int32? = nil, name: String, path: String = "",
    cpuTime: UInt64 = 0, memory: UInt64 = 0
) -> ProcessSample {
    ProcessSample(
        pid: pid, parentPid: parent, responsiblePid: responsible ?? pid, name: name, path: path,
        cpuTimeNanoseconds: cpuTime, memoryBytes: memory)
}

@Suite("Process CPU share")
struct ProcessCPUTests {
    @Test("share of the whole machine: CPU time delta over elapsed time times core count")
    func share() {
        // Given 2 cores and 1 s: a process that used 0.5 s of CPU took a quarter of the machine
        let previous: [Int32: UInt64] = [10: 1_000_000_000]
        let current = [process(10, name: "a", cpuTime: 1_500_000_000)]

        // When
        let shares = ProcessCPU.shares(
            previous: previous, current: current, elapsedNanoseconds: 1_000_000_000, coreCount: 2)

        // Then
        #expect(shares[10] == 0.25)
    }

    @Test("a new process or a reused pid with a smaller counter counts as zero, not as garbage")
    func newOrReusedPid() {
        let previous: [Int32: UInt64] = [11: 9_000]
        let current = [process(10, name: "new", cpuTime: 5_000), process(11, name: "reused", cpuTime: 100)]

        let shares = ProcessCPU.shares(previous: previous, current: current, elapsedNanoseconds: 1_000, coreCount: 1)

        #expect(shares[10] == 0)
        #expect(shares[11] == 0)
    }

    @Test("no elapsed time or no cores gives zero for everyone")
    func noTime() {
        let current = [process(10, name: "a", cpuTime: 5)]

        #expect(ProcessCPU.shares(previous: [10: 0], current: current, elapsedNanoseconds: 0, coreCount: 1)[10] == 0)
        #expect(ProcessCPU.shares(previous: [10: 0], current: current, elapsedNanoseconds: 9, coreCount: 0)[10] == 0)
    }
}

@Suite("App grouping")
struct AppGroupingTests {
    private let brave = RunningApp(pid: 100, name: "Brave Browser", bundleID: "com.brave.Browser")

    @Test("helpers join their app through the responsible pid, the parent chain or both; totals are sums")
    func helpersJoinTheirApp() throws {
        // Given Brave's main process, a child helper and an XPC service whose parent is launchd
        let samples = [
            process(100, name: "Brave Browser", memory: 300),
            process(101, parent: 100, name: "Brave Browser Helper (Renderer)", memory: 200),
            process(102, parent: 101, responsible: 102, name: "Brave Browser Helper (GPU)", memory: 100),
            process(103, parent: 1, responsible: 100, name: "com.brave.xpc", memory: 50),
        ]
        let cpu: [Int32: Double] = [100: 0.1, 101: 0.2, 102: 0.05, 103: 0]

        // When
        let groups = AppGrouping.groups(samples: samples, cpu: cpu, apps: [brave])

        // Then
        let group = try #require(groups.first)
        #expect(groups.count == 1)
        #expect(group.name == "Brave Browser")
        #expect(group.kind == .app)
        #expect(group.processCount == 4)
        #expect(group.memoryBytes == 650)
        #expect(abs(group.cpu - 0.35) < 1e-9)
        #expect(group.instances.count == 1)
    }

    @Test("two running copies of one app are two instances of one group")
    func instances() throws {
        let apps = [
            RunningApp(pid: 200, name: "Terminal", bundleID: "com.apple.Terminal"),
            RunningApp(pid: 300, name: "Terminal", bundleID: "com.apple.Terminal"),
        ]
        let samples = [
            process(200, name: "Terminal", memory: 10), process(201, parent: 200, name: "zsh", memory: 1),
            process(300, name: "Terminal", memory: 20),
        ]

        let group = try #require(AppGrouping.groups(samples: samples, cpu: [:], apps: apps).first)

        #expect(group.instances.map(\.pid) == [300, 200])  // bigger instance first
        #expect(group.instances.map(\.memoryBytes) == [20, 11])
        #expect(group.memoryBytes == 31)
    }

    @Test("processes inside an app bundle that is not running as an app group under the bundle name")
    func bundleWithoutRunningApp() throws {
        let samples = [
            process(
                400, name: "com.docker.backend", path: "/Applications/Docker.app/Contents/MacOS/com.docker.backend"),
            process(401, name: "vpnkit", path: "/Applications/Docker.app/Contents/Resources/bin/vpnkit"),
        ]

        let group = try #require(AppGrouping.groups(samples: samples, cpu: [:], apps: []).first)

        #expect(group.name == "Docker")
        #expect(group.kind == .bundle)
        #expect(group.processCount == 2)
    }

    @Test("loose processes with the same name are grouped by name")
    func looseProcessesByName() throws {
        let samples = [process(500, name: "node", memory: 5), process(501, name: "node", memory: 7)]

        let group = try #require(AppGrouping.groups(samples: samples, cpu: [:], apps: []).first)

        #expect(group.name == "node")
        #expect(group.kind == .processes)
        #expect(group.processCount == 2)
        #expect(group.memoryBytes == 12)
    }

    @Test("WebKit services registered as apps join the app responsible for them, not a group of their own")
    func webKitServicesJoinTheirApp() throws {
        // Given two apps whose windows run in WebKit processes that macOS also lists as running apps
        let webContent =
            "/System/Library/Frameworks/WebKit.framework/XPCServices/"
            + "com.apple.WebKit.WebContent.xpc/Contents/MacOS/com.apple.WebKit.WebContent"
        let apps = [
            RunningApp(pid: 700, name: "Superhuman Go", bundleID: "com.superhuman.web-client"),
            RunningApp(pid: 800, name: "Safari", bundleID: "com.apple.Safari"),
            RunningApp(pid: 701, name: "Superhuman Web UI (Window)", bundleID: "com.apple.WebKit.WebContent"),
            RunningApp(pid: 702, name: "Superhuman Web UI (Window)", bundleID: "com.apple.WebKit.WebContent"),
            RunningApp(pid: 703, name: "Superhuman Go Networking", bundleID: "com.apple.WebKit.Networking"),
            RunningApp(pid: 801, name: "Safari Web Content", bundleID: nil),
        ]
        let samples = [
            process(700, name: "app_inkwell", memory: 100),
            process(701, responsible: 700, name: "com.apple.WebKit.WebContent", path: webContent, memory: 10),
            process(702, responsible: 700, name: "com.apple.WebKit.WebContent", path: webContent, memory: 20),
            process(703, responsible: 700, name: "com.apple.WebKit.Networking", memory: 5),
            process(800, name: "Safari", memory: 200),
            process(801, responsible: 800, name: "com.apple.WebKit.WebContent", path: webContent, memory: 30),
        ]

        // When
        let groups = AppGrouping.groups(samples: samples, cpu: [:], apps: apps)

        // Then each app has one instance holding its own WebKit processes
        let superhuman = try #require(groups.first { $0.name == "Superhuman Go" })
        let safari = try #require(groups.first { $0.name == "Safari" })
        #expect(groups.count == 2)
        #expect(superhuman.instances.map(\.pid) == [700])
        #expect(superhuman.processCount == 4)
        #expect(superhuman.memoryBytes == 135)
        #expect(safari.instances.map(\.pid) == [800])
        #expect(safari.memoryBytes == 230)
    }

    @Test("a WebKit service nobody is responsible for falls back to its process name")
    func orphanWebKitService() throws {
        let apps = [RunningApp(pid: 900, name: "Web Content", bundleID: "com.apple.WebKit.WebContent")]
        let samples = [process(900, name: "com.apple.WebKit.WebContent", memory: 9)]

        let group = try #require(AppGrouping.groups(samples: samples, cpu: [:], apps: apps).first)

        #expect(group.kind == .processes)
        #expect(group.name == "com.apple.WebKit.WebContent")
    }

    @Test("a parent chain with a loop does not hang")
    func parentLoop() {
        let samples = [process(600, parent: 601, name: "a"), process(601, parent: 600, name: "b")]

        #expect(AppGrouping.groups(samples: samples, cpu: [:], apps: []).count == 2)
    }
}

@Suite("Sorting and search")
struct AppListQueryTests {
    private func group(_ name: String, cpu: Double, memory: UInt64, processNames: [String] = []) -> AppGroup {
        let processes = processNames.map { ProcessUsage(pid: 1, name: $0, cpu: 0, memoryBytes: 0) }
        return AppGroup(
            id: name, name: name, kind: .processes,
            instances: [AppInstance(pid: nil, processes: processes, cpu: cpu, memoryBytes: memory)])
    }

    @Test("sorts by CPU or by memory, biggest first")
    func sorting() {
        let groups = [group("a", cpu: 0.1, memory: 300), group("b", cpu: 0.5, memory: 100)]

        #expect(AppListQuery.sorted(groups, by: .cpu).map(\.name) == ["b", "a"])
        #expect(AppListQuery.sorted(groups, by: .memory).map(\.name) == ["a", "b"])
    }

    @Test("search ignores case and Polish diacritics and also looks at process names")
    func search() {
        let groups = [
            group("Zażółć", cpu: 0, memory: 0),
            group("Brave Browser", cpu: 0, memory: 0, processNames: ["Brave Browser Helper (Renderer)"]),
            group("Mail", cpu: 0, memory: 0),
        ]

        #expect(AppListQuery.filtered(groups, query: "zazol").map(\.name) == ["Zażółć"])
        #expect(AppListQuery.filtered(groups, query: "renderer").map(\.name) == ["Brave Browser"])
        #expect(AppListQuery.filtered(groups, query: "  ").count == 3)
    }
}

@Suite("Roles in the app list")
struct AppListRoleTests {
    @Test("grouping names each process's role and search finds a group by a role")
    func rolesFlowThroughGrouping() throws {
        let samples = [
            ProcessSample(
                pid: 700, parentPid: 1, responsiblePid: 700, name: "Brave Browser Helper (Renderer)", path: "",
                cpuTimeNanoseconds: 0, memoryBytes: 1, arguments: ["helper", "--type=renderer", "--extension-process"])
        ]

        let groups = AppGrouping.groups(samples: samples, cpu: [:], apps: [])
        let process = try #require(groups.first?.instances.first?.processes.first)

        #expect(process.role == "Rozszerzenie")
        #expect(process.commandLine == "helper --type=renderer --extension-process")
        #expect(AppListQuery.filtered(groups, query: "rozszerz").count == 1)
    }
}
