/// Memory sizes in binary units, the way Activity Monitor shows them ("GB" = 2^30 bytes).
public enum ByteFormat {
    private static let mebibyte: UInt64 = 1 << 20
    private static let gibibyte: UInt64 = 1 << 30

    /// One decimal for gigabytes (so a column of values lines up), whole megabytes below 1 GB.
    /// Integer arithmetic only: no floating point rounding surprises.
    public static func memory(_ bytes: UInt64, decimalSeparator: String) -> String {
        let megabytes = (bytes + mebibyte / 2) / mebibyte
        guard megabytes >= 1024 else { return "\(megabytes) MB" }
        let tenths = (bytes.multipliedReportingOverflow(by: 10).partialValue + gibibyte / 2) / gibibyte
        return "\(tenths / 10)\(decimalSeparator)\(tenths % 10) GB"
    }

    /// Disk sizes in decimal units, the way Finder shows them ("GB" = 10^9 bytes): whole gigabytes from 10 GB.
    public static func disk(_ bytes: UInt64, decimalSeparator: String) -> String {
        let hundredMegabytes = (bytes + 50_000_000) / 100_000_000
        if hundredMegabytes < 100 { return "\(hundredMegabytes / 10)\(decimalSeparator)\(hundredMegabytes % 10) GB" }
        let gigabytes = (bytes + 500_000_000) / 1_000_000_000
        guard gigabytes >= 1000 else { return "\(gigabytes) GB" }
        let tenths = (gigabytes + 50) / 100
        return "\(tenths / 10)\(decimalSeparator)\(tenths % 10) TB"
    }
}
