import Foundation

/// What a process does, read from its command line. Chromium and Electron helpers carry `--type=`;
/// interpreters (python, node…) are named after the script or module they run. Which tab or window a
/// renderer serves is not in the command line: only the browser itself knows that.
public enum ProcessRole {
    private static let interpreters = ["python", "node", "ruby", "perl", "java", "php", "bun", "deno"]

    public static func describe(name: String, arguments: [String]) -> String? {
        if let type = value(of: "--type", in: arguments) {
            return chromiumRole(type: type, arguments: arguments)
        }
        if let role = webKitRole(name) { return role }
        let lowered = name.lowercased()
        if interpreters.contains(where: { lowered.hasPrefix($0) }) {
            return interpretedTarget(arguments)
        }
        return nil
    }

    /// WebKit runs each window or web view of Safari, Mail and WebKit-based apps in its own process.
    private static func webKitRole(_ name: String) -> String? {
        let prefix = "com.apple.WebKit."
        guard name.hasPrefix(prefix) else { return nil }
        switch name.dropFirst(prefix.count) {
        case "WebContent": return "Okno lub strona (WebKit)"
        case "Networking": return "Sieć"
        case "GPU": return "Grafika (GPU)"
        default: return "Usługa WebKit"
        }
    }

    private static func chromiumRole(type: String, arguments: [String]) -> String {
        switch type {
        case "renderer":
            return arguments.contains("--extension-process") ? "Rozszerzenie" : "Karta lub ramka strony"
        case "gpu-process":
            return "Grafika (GPU)"
        case "utility":
            return utilityRole(value(of: "--utility-sub-type", in: arguments))
        case "crashpad-handler":
            return "Raporty awarii"
        default:
            return "Proces pomocniczy (\(type))"
        }
    }

    private static func utilityRole(_ subType: String?) -> String {
        switch subType {
        case "network.mojom.NetworkService": "Sieć"
        case "storage.mojom.StorageService": "Dane stron"
        case "audio.mojom.AudioService": "Dźwięk"
        case "video_capture.mojom.VideoCaptureService": "Kamera"
        case "data_decoder.mojom.DataDecoderService": "Dekoder danych"
        case let subType?: "Usługa: \(subType.split(separator: ".").last.map(String.init) ?? subType)"
        case nil: "Usługa"
        }
    }

    /// `python -m module` → module; `java -jar x.jar` → x.jar; otherwise the first non-flag argument's file name.
    private static func interpretedTarget(_ arguments: [String]) -> String? {
        var index = 1
        while index < arguments.count {
            let argument = arguments[index]
            if inlineCodeFlags.contains(argument) { return "kod z polecenia" }
            if argument == "-m" || argument == "-jar" {
                return arguments.indices.contains(index + 1) ? fileName(arguments[index + 1]) : nil
            }
            // "-" means the script comes from standard input: nothing to name.
            if !argument.hasPrefix("-") { return fileName(argument) }
            index += 1
        }
        return nil
    }

    /// `node -e`, `python -c` and friends run code written in the command line itself.
    private static let inlineCodeFlags: Set = ["-e", "-c", "-p", "--eval", "--print"]

    /// Last path component; `nil` for an empty name, so the list never shows a blank role.
    private static func fileName(_ path: String) -> String? {
        let name = path.split(separator: "/").last.map(String.init) ?? ""
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func value(of flag: String, in arguments: [String]) -> String? {
        let prefix = flag + "="
        return arguments.first { $0.hasPrefix(prefix) }.map { String($0.dropFirst(prefix.count)) }
    }
}

/// A command line safe to show on screen: values of secret-looking flags are replaced with dots.
public enum CommandLineMask {
    private static let secretWords = [
        "token", "secret", "password", "passwd", "key", "auth", "cookie", "credential", "session",
    ]
    private static let hidden = "•••"

    public static func text(_ arguments: [String], limit: Int) -> String {
        var masked: [String] = []
        var hideNext = false
        for argument in arguments {
            if hideNext {
                masked.append(hidden)
                hideNext = false
                continue
            }
            if let equals = argument.firstIndex(of: "=") {
                let key = argument[..<equals]
                masked.append(isSecret(key) ? "\(key)=\(hidden)" : argument)
            } else {
                masked.append(argument)
                hideNext = argument.hasPrefix("-") && isSecret(Substring(argument))
            }
        }
        let text = masked.joined(separator: " ")
        return text.count > limit ? String(text.prefix(limit)) + "…" : text
    }

    private static func isSecret(_ key: Substring) -> Bool {
        let lowered = key.lowercased()
        return secretWords.contains { lowered.contains($0) }
    }
}

/// Processes of one app summed per role, e.g. "Karta lub ramka strony: 49 proc., 12 GB".
public struct RoleUsage: Equatable, Sendable {
    public var role: String
    public var count: Int
    public var cpu: Double
    public var memoryBytes: UInt64
}

public enum RoleSummary {
    public static func summarize(_ processes: [ProcessUsage]) -> [RoleUsage] {
        var byRole: [String: RoleUsage] = [:]
        for process in processes {
            guard let role = process.role else { continue }
            var usage = byRole[role] ?? RoleUsage(role: role, count: 0, cpu: 0, memoryBytes: 0)
            usage.count += 1
            usage.cpu += process.cpu
            usage.memoryBytes += process.memoryBytes
            byRole[role] = usage
        }
        return byRole.values.sorted {
            $0.memoryBytes != $1.memoryBytes ? $0.memoryBytes > $1.memoryBytes : $0.role < $1.role
        }
    }
}
