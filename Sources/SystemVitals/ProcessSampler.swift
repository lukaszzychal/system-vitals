import Foundation
import SystemVitalsCore

/// The app list for the panel.
struct AppListReading: Sendable {
    var groups: [AppGroup]
    var processCount: Int
    var deniedCount: Int
    /// False on the first round: CPU needs two samples, memory is already right.
    var cpuReady: Bool
}

/// Reads every process and groups them into apps. Runs only while the panel is open: walking ~1200
/// processes costs ~40 ms, fine every 2 s on screen, wasteful in the background.
final class ProcessSampler: @unchecked Sendable {
    // @unchecked: every mutable property below is touched only on `queue`.
    private let queue = DispatchQueue(label: "dev.lukaszzychal.system-vitals.processes", qos: .utility)
    private var timer: DispatchSourceTimer?
    private var previousCPUTime: [Int32: UInt64] = [:]
    private var previousTimestamp: UInt64?
    private let coreCount = ProcessInfo.processInfo.activeProcessorCount
    private let argumentsCache = ArgumentsCache()

    func start(every interval: TimeInterval, deliver: @escaping @Sendable (AppListReading) -> Void) {
        queue.async { [weak self] in
            guard let self, self.timer == nil else { return }
            let timer = DispatchSource.makeTimerSource(queue: self.queue)
            timer.schedule(deadline: .now(), repeating: interval, leeway: .milliseconds(250))
            timer.setEventHandler { [weak self] in
                guard let self else { return }
                deliver(self.sample())
            }
            timer.resume()
            self.timer = timer
        }
    }

    func stop() {
        queue.async {
            self.timer?.cancel()
            self.timer = nil
            // A stale baseline would turn minutes of closed panel into one huge CPU spike.
            self.previousCPUTime = [:]
            self.previousTimestamp = nil
        }
    }

    /// Also called directly (off the queue) by `--dump-apps`, which runs before the sampler starts.
    func sample() -> AppListReading {
        let table = ProcessReader.read(arguments: argumentsCache)
        let apps = RunningApps.current()
        let now = DispatchTime.now().uptimeNanoseconds
        let elapsed = previousTimestamp.map { now - $0 } ?? 0

        let shares = ProcessCPU.shares(
            previous: previousCPUTime, current: table.samples, elapsedNanoseconds: elapsed, coreCount: coreCount)
        let cpuReady = previousTimestamp != nil
        previousCPUTime = Dictionary(
            table.samples.map { ($0.pid, $0.cpuTimeNanoseconds) }, uniquingKeysWith: { first, _ in first })
        previousTimestamp = now

        return AppListReading(
            groups: AppGrouping.groups(samples: table.samples, cpu: shares, apps: apps),
            processCount: table.samples.count, deniedCount: table.deniedCount, cpuReady: cpuReady)
    }
}
