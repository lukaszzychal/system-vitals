/// Raw page counters from the kernel's VM statistics.
public struct MemoryCounters: Equatable, Sendable {
    public var pageSize: UInt64
    public var totalBytes: UInt64
    public var internalPages: UInt64
    public var purgeablePages: UInt64
    public var wiredPages: UInt64
    public var compressorPages: UInt64
    public var externalPages: UInt64
    public var freePages: UInt64

    public init(
        pageSize: UInt64, totalBytes: UInt64, internalPages: UInt64, purgeablePages: UInt64,
        wiredPages: UInt64, compressorPages: UInt64, externalPages: UInt64, freePages: UInt64
    ) {
        self.pageSize = pageSize
        self.totalBytes = totalBytes
        self.internalPages = internalPages
        self.purgeablePages = purgeablePages
        self.wiredPages = wiredPages
        self.compressorPages = compressorPages
        self.externalPages = externalPages
        self.freePages = freePages
    }
}

/// Physical memory split the way Activity Monitor shows it.
public struct MemoryUsage: Equatable, Sendable {
    public var totalBytes: UInt64
    /// App memory: anonymous pages that cannot be dropped (internal minus purgeable).
    public var appBytes: UInt64
    public var wiredBytes: UInt64
    public var compressedBytes: UInt64
    /// File cache and purgeable pages: macOS frees them when apps need memory.
    public var cachedBytes: UInt64
    /// "Memory Used" in Activity Monitor: app + wired + compressed, capped at total.
    public var usedBytes: UInt64
    /// What is left for apps before macOS has to compress or swap more.
    public var availableBytes: UInt64

    public var usage: Double { totalBytes > 0 ? Double(usedBytes) / Double(totalBytes) : 0 }

    public init(_ counters: MemoryCounters) {
        let page = counters.pageSize
        let appPages =
            counters.internalPages > counters.purgeablePages
            ? counters.internalPages - counters.purgeablePages : 0
        totalBytes = counters.totalBytes
        appBytes = appPages * page
        wiredBytes = counters.wiredPages * page
        compressedBytes = counters.compressorPages * page
        cachedBytes = (counters.externalPages + counters.purgeablePages) * page
        usedBytes = min(appBytes + wiredBytes + compressedBytes, totalBytes)
        availableBytes = totalBytes - usedBytes
    }
}

/// The kernel's memory pressure level (`kern.memorystatus_vm_pressure_level`).
public enum MemoryPressure: Equatable, Sendable {
    case normal, warning, critical, unknown

    /// The level as stored in the history and the widget snapshot, back as a pressure.
    public init(level: Double?) {
        switch level {
        case 0: self = .normal
        case 1: self = .warning
        case 2: self = .critical
        default: self = .unknown
        }
    }

    /// The name shown in the panel and the widget.
    public var displayName: String {
        switch self {
        case .normal: "w normie"
        case .warning: "podwyższone"
        case .critical: "krytyczne"
        case .unknown: "—"
        }
    }

    /// 0 normal, 1 warning, 2 critical; `nil` when unknown. Used by alerts and history.
    public var level: Double? {
        switch self {
        case .normal: 0
        case .warning: 1
        case .critical: 2
        case .unknown: nil
        }
    }

    public init(kernelLevel: Int) {
        switch kernelLevel {
        case 1: self = .normal
        case 2: self = .warning
        case 4: self = .critical
        default: self = .unknown
        }
    }
}

/// Swap file usage in bytes.
public struct SwapUsage: Equatable, Sendable {
    public var totalBytes: UInt64
    public var usedBytes: UInt64

    public init(totalBytes: UInt64, usedBytes: UInt64) {
        self.totalBytes = totalBytes
        self.usedBytes = usedBytes
    }
}
