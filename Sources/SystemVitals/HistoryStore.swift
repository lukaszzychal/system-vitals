import Foundation
import SQLite3
import SystemVitalsCore

/// The last week of readings in a local SQLite file
/// (`~/Library/Application Support/SystemVitals/history.sqlite`). Nothing leaves the Mac.
/// Every call runs on one serial queue, so the connection is never shared between threads.
final class HistoryStore: @unchecked Sendable {
    // @unchecked: `database` and the statements are touched only on `queue`.
    static let retention: TimeInterval = 7 * 24 * 3600

    private let queue = DispatchQueue(label: "dev.lukaszzychal.system-vitals.history", qos: .utility)
    private var database: OpaquePointer?
    /// SQLite copies bound text before the call returns.
    private let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    /// A development copy (`--second-instance`) keeps its own file, so it never doubles the readings
    /// of the installed app.
    static var defaultURL: URL {
        let name = CommandLine.arguments.contains("--second-instance") ? "history-dev.sqlite" : "history.sqlite"
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SystemVitals", isDirectory: true)
            .appendingPathComponent(name)
    }

    /// `nil` when the file cannot be opened; the app then simply runs without history.
    init?(url: URL = HistoryStore.defaultURL) {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard sqlite3_open(url.path, &database) == SQLITE_OK else {
            NSLog("System Vitals: cannot open history: \(Self.message(database))")
            sqlite3_close(database)
            return nil
        }
        execute(
            """
            PRAGMA journal_mode = WAL;
            CREATE TABLE IF NOT EXISTS system (
                time REAL NOT NULL, cpu REAL, memory REAL, swap REAL, temperature REAL, pressure REAL);
            CREATE INDEX IF NOT EXISTS system_time ON system(time);
            CREATE TABLE IF NOT EXISTS apps (
                time REAL NOT NULL, group_id TEXT NOT NULL, name TEXT NOT NULL, cpu REAL NOT NULL,
                memory INTEGER NOT NULL);
            CREATE INDEX IF NOT EXISTS apps_time ON apps(time);
            """)
        // Files from before 2026-12-22 hold swap only as a share of the swap files ("swap"), which cannot be
        // turned into bytes. That column stays unused; the rest of the old rows is still good.
        addColumn("swap_bytes")
        addColumn("battery")
    }

    /// Adds a column that files from older versions do not have yet; their rows keep NULL in it.
    /// `name` is always a literal from this file, never input.
    private func addColumn(_ name: String) {
        var exists = false
        query("SELECT 1 FROM pragma_table_info('system') WHERE name = '\(name)' AND ? = 0", 0) { _ in exists = true }
        if !exists { execute("ALTER TABLE system ADD COLUMN \(name) REAL") }
    }

    deinit {
        sqlite3_close(database)
    }

    func record(_ point: HistoryPoint, apps: [AppHistorySample]) {
        queue.async { [self] in
            execute("BEGIN")
            insert(point)
            apps.forEach(insert)
            execute("COMMIT")
        }
    }

    /// Drops everything older than the retention period.
    func prune(now: Date = Date()) {
        let cutoff = now.timeIntervalSince1970 - Self.retention
        queue.async { [self] in
            for table in ["system", "apps"] {
                run("DELETE FROM \(table) WHERE time < ?") { sqlite3_bind_double($0, 1, cutoff) }
            }
        }
    }

    func load(since: Double) async -> (points: [HistoryPoint], apps: [AppHistorySample]) {
        await withCheckedContinuation { continuation in
            queue.async { [self] in
                continuation.resume(returning: (loadPoints(since: since), loadApps(since: since)))
            }
        }
    }

    // MARK: - On the queue

    private func insert(_ point: HistoryPoint) {
        run(
            "INSERT INTO system (time, cpu, memory, swap_bytes, temperature, pressure, battery) VALUES (?, ?, ?, ?, ?, ?, ?)"
        ) { statement in
            sqlite3_bind_double(statement, 1, point.time)
            let values = [
                point.cpu, point.memory, point.swapBytes, point.temperature, point.pressure, point.battery,
            ]
            for (index, value) in values.enumerated() {
                if let value { sqlite3_bind_double(statement, Int32(index + 2), value) }
            }
        }
    }

    private func insert(_ app: AppHistorySample) {
        run("INSERT INTO apps VALUES (?, ?, ?, ?, ?)") { statement in
            sqlite3_bind_double(statement, 1, app.time)
            sqlite3_bind_text(statement, 2, app.groupID, -1, transient)
            sqlite3_bind_text(statement, 3, app.name, -1, transient)
            sqlite3_bind_double(statement, 4, app.cpu)
            sqlite3_bind_int64(statement, 5, Int64(clamping: app.memoryBytes))
        }
    }

    private func loadPoints(since: Double) -> [HistoryPoint] {
        var points: [HistoryPoint] = []
        query(
            "SELECT time, cpu, memory, swap_bytes, temperature, pressure, battery FROM system WHERE time >= ? ORDER BY time",
            since
        ) { statement in
            func optional(_ column: Int32) -> Double? {
                sqlite3_column_type(statement, column) == SQLITE_NULL ? nil : sqlite3_column_double(statement, column)
            }
            points.append(
                HistoryPoint(
                    time: sqlite3_column_double(statement, 0), cpu: optional(1), memory: optional(2),
                    swapBytes: optional(3),
                    temperature: optional(4), pressure: optional(5), battery: optional(6)))
        }
        return points
    }

    private func loadApps(since: Double) -> [AppHistorySample] {
        var apps: [AppHistorySample] = []
        query("SELECT time, group_id, name, cpu, memory FROM apps WHERE time >= ?", since) { statement in
            apps.append(
                AppHistorySample(
                    time: sqlite3_column_double(statement, 0), groupID: Self.text(statement, 1),
                    name: Self.text(statement, 2), cpu: sqlite3_column_double(statement, 3),
                    memoryBytes: UInt64(max(sqlite3_column_int64(statement, 4), 0))))
        }
        return apps
    }

    private func execute(_ sql: String) {
        if sqlite3_exec(database, sql, nil, nil, nil) != SQLITE_OK {
            NSLog("System Vitals: history: \(Self.message(database))")
        }
    }

    /// One statement with parameters, no rows back.
    private func run(_ sql: String, bind: (OpaquePointer?) -> Void) {
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK else {
            NSLog("System Vitals: history: \(Self.message(database))")
            return
        }
        bind(statement)
        if sqlite3_step(statement) != SQLITE_DONE { NSLog("System Vitals: history: \(Self.message(database))") }
    }

    private func query(_ sql: String, _ since: Double, row: (OpaquePointer?) -> Void) {
        var statement: OpaquePointer?
        defer { sqlite3_finalize(statement) }
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK else { return }
        sqlite3_bind_double(statement, 1, since)
        while sqlite3_step(statement) == SQLITE_ROW { row(statement) }
    }

    private static func text(_ statement: OpaquePointer?, _ column: Int32) -> String {
        sqlite3_column_text(statement, column).map { String(cString: $0) } ?? ""
    }

    private static func message(_ database: OpaquePointer?) -> String {
        database.flatMap { sqlite3_errmsg($0) }.map { String(cString: $0) } ?? "unknown error"
    }
}

/// Writes one system point per check (15 s) and the heaviest apps once a minute.
@MainActor
final class HistoryRecorder {
    private let store: HistoryStore
    private var checks = 0
    private let appsEvery = 4

    init(store: HistoryStore) {
        self.store = store
        store.prune()
    }

    func record(_ point: HistoryPoint, apps groups: [AppGroup]) {
        let apps = checks % appsEvery == 0 ? HistoryRecording.appSamples(groups, at: point.time) : []
        store.record(point, apps: apps)
        checks += 1
        // Once an hour (240 checks of 15 s) drop what is older than a week.
        if checks % 240 == 0 { store.prune() }
    }
}

extension HistoryPoint {
    /// The reading as one history point, stamped now.
    init(_ reading: VitalsReading, time: Double = Date().timeIntervalSince1970) {
        self.init(
            time: time, cpu: reading.cpu?.total, memory: reading.memory?.usage,
            swapBytes: reading.swap.map { Double($0.usedBytes) },
            temperature: reading.temperatures?.headline, pressure: reading.pressure.level,
            battery: reading.battery?.charge)
    }
}
