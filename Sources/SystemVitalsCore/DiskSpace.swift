/// Space on the startup volume.
public struct DiskSpace: Equatable, Sendable {
    public var totalBytes: UInt64
    /// Free plus what macOS can clear by itself, the number Finder shows.
    public var availableBytes: UInt64

    public init(totalBytes: UInt64, availableBytes: UInt64) {
        self.totalBytes = totalBytes
        self.availableBytes = availableBytes
    }

    public var usedShare: Double {
        guard totalBytes > 0, availableBytes < totalBytes else { return 0 }
        return Double(totalBytes - availableBytes) / Double(totalBytes)
    }
}
