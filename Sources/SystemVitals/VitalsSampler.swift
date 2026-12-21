import Foundation
import SystemVitalsCore

/// One round of system readings, handed to the main thread.
struct VitalsReading: Sendable {
    var cpu: CPULoad?
    var memory: MemoryUsage?
    var pressure: MemoryPressure
    var swap: SwapUsage?
    var temperatures: TemperatureSummary?
    var thermalState: ProcessInfo.ThermalState
}

/// Samples the system on a background queue. CPU and memory every tick; sensors only every
/// `temperatureEvery` ticks, because they are the most expensive read (Stats reports the same).
final class VitalsSampler: @unchecked Sendable {
    // @unchecked: every mutable property below is touched only on `queue`.
    private let queue = DispatchQueue(label: "dev.lukaszzychal.system-vitals.sampler", qos: .utility)
    private var timer: DispatchSourceTimer?
    private var previousTicks: [CoreTicks]?
    private var temperatureReader: TemperatureReader?
    private var lastTemperatures: TemperatureSummary?
    private var tickCount = 0
    private let efficiencyCoreCount = CPUReader.efficiencyCoreCount()
    private let temperatureEvery = 3

    func start(every interval: TimeInterval, deliver: @escaping @Sendable (VitalsReading) -> Void) {
        let timer = DispatchSource.makeTimerSource(queue: queue)
        // Leeway lets macOS batch our wake-ups with others: cheaper on battery.
        timer.schedule(deadline: .now(), repeating: interval, leeway: .milliseconds(250))
        timer.setEventHandler { [weak self] in
            guard let self else { return }
            deliver(self.sample())
        }
        timer.resume()
        self.timer = timer
    }

    private func sample() -> VitalsReading {
        let ticks = CPUReader.ticks()
        var cpu: CPULoad?
        if let previousTicks, let ticks {
            cpu = CPULoadCalculator.load(
                previous: previousTicks, current: ticks, efficiencyCoreCount: efficiencyCoreCount)
        }
        previousTicks = ticks

        if tickCount % temperatureEvery == 0 {
            let reader = temperatureReader ?? TemperatureReader()
            temperatureReader = reader
            lastTemperatures = TemperatureSummary(reader.readings())
        }
        tickCount += 1

        return VitalsReading(
            cpu: cpu, memory: MemoryReader.usage(), pressure: MemoryReader.pressure(),
            swap: MemoryReader.swap(), temperatures: lastTemperatures,
            thermalState: ProcessInfo.processInfo.thermalState)
    }
}
