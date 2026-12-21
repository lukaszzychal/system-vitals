import Testing

@testable import SystemVitalsCore

@Suite("Process role")
struct ProcessRoleTests {
    private let helper = "/Applications/Brave Browser.app/Contents/Frameworks/Brave Browser Helper (Renderer).app/x"

    @Test(
        "Chromium and Electron helpers are named by their --type",
        arguments: [
            (["--type=renderer", "--lang=pl"], "Karta lub ramka strony"),
            (["--type=renderer", "--extension-process"], "Rozszerzenie"),
            (["--extension-process", "--type=renderer"], "Rozszerzenie"),
            (["--type=gpu-process"], "Grafika (GPU)"),
            (["--type=utility", "--utility-sub-type=network.mojom.NetworkService"], "Sieć"),
            (["--type=utility", "--utility-sub-type=storage.mojom.StorageService"], "Dane stron"),
            (["--type=utility", "--utility-sub-type=audio.mojom.AudioService"], "Dźwięk"),
            (["--type=utility", "--utility-sub-type=foo.mojom.BarService"], "Usługa: BarService"),
            (["--type=crashpad-handler"], "Raporty awarii"),
            (["--type=zygote"], "Proces pomocniczy (zygote)"),
        ])
    func chromiumRoles(arguments: [String], expected: String) {
        #expect(ProcessRole.describe(name: "Brave Browser Helper", arguments: [helper] + arguments) == expected)
    }

    @Test(
        "inline code is not a file name; empty or odd targets give no role",
        arguments: [
            ("node", ["node", "-e", "\n pipe broke -> parent gone\nprocess.stdin.resume();"], "kod z polecenia"),
            ("python3.13", ["python3", "-c", "import sys; print(1)"], "kod z polecenia"),
            ("node", ["node", "--eval", "1+1"], "kod z polecenia"),
            ("node", ["node", ""], nil),
            ("node", ["node", "-"], nil),
            ("node", ["node", "/srv/app/"], "app"),
        ])
    func inlineAndOddTargets(name: String, arguments: [String], expected: String?) {
        #expect(ProcessRole.describe(name: name, arguments: arguments) == expected)
    }

    @Test(
        "WebKit services are named after what they do",
        arguments: [
            ("com.apple.WebKit.WebContent", "Okno lub strona (WebKit)"),
            ("com.apple.WebKit.Networking", "Sieć"),
            ("com.apple.WebKit.GPU", "Grafika (GPU)"),
            ("com.apple.WebKit.Model", "Usługa WebKit"),
        ])
    func webKitRoles(name: String, role: String) {
        #expect(ProcessRole.describe(name: name, arguments: []) == role)
    }

    @Test("the main browser process has no role")
    func mainProcess() {
        #expect(ProcessRole.describe(name: "Brave Browser", arguments: ["/Applications/Brave Browser.app/x"]) == nil)
    }

    @Test(
        "interpreters are named by the script or module they run",
        arguments: [
            ("python3.13", ["/usr/bin/python3.13", "-u", "-m", "mcp_server_git", "--repo", "."], "mcp_server_git"),
            ("python3.13", ["python3.13", "/opt/tools/sync_photos.py", "--fast"], "sync_photos.py"),
            ("node", ["node", "--max-old-space-size=4096", "/srv/app/dist/server.js"], "server.js"),
            ("java", ["java", "-Xmx2g", "-jar", "/opt/kafka/kafka.jar"], "kafka.jar"),
            ("node", ["node"], nil),
        ])
    func interpreters(name: String, arguments: [String], expected: String?) {
        #expect(ProcessRole.describe(name: name, arguments: arguments) == expected)
    }
}

@Suite("Command line masking")
struct CommandLineMaskTests {
    @Test("values of secret-looking flags are hidden, in both --key=value and --key value forms")
    func masksSecrets() {
        let arguments = [
            "tool", "--api-key=abc123", "--token", "xyz", "--password=hunter2", "--port=8080", "AUTH_SECRET=s3",
        ]

        let text = CommandLineMask.text(arguments, limit: 500)

        #expect(text == "tool --api-key=••• --token ••• --password=••• --port=8080 AUTH_SECRET=•••")
    }

    @Test("long command lines are cut with an ellipsis")
    func truncates() {
        let text = CommandLineMask.text(["a", String(repeating: "b", count: 50)], limit: 10)

        #expect(text == "a bbbbbbbb…")
    }
}

@Suite("Role summary")
struct RoleSummaryTests {
    @Test("processes of an app are summed per role, biggest memory first; unnamed roles stay out")
    func summary() {
        let processes = [
            ProcessUsage(pid: 1, name: "Brave", cpu: 0.01, memoryBytes: 100),
            ProcessUsage(pid: 2, name: "Helper", role: "Karta lub ramka strony", cpu: 0.02, memoryBytes: 300),
            ProcessUsage(pid: 3, name: "Helper", role: "Karta lub ramka strony", cpu: 0.01, memoryBytes: 200),
            ProcessUsage(pid: 4, name: "Helper", role: "Grafika (GPU)", cpu: 0.03, memoryBytes: 400),
        ]

        let roles = RoleSummary.summarize(processes)

        #expect(roles.map(\.role) == ["Karta lub ramka strony", "Grafika (GPU)"])
        #expect(roles.map(\.count) == [2, 1])
        #expect(roles.map(\.memoryBytes) == [500, 400])
        #expect(abs(roles[0].cpu - 0.03) < 1e-9)
    }
}
