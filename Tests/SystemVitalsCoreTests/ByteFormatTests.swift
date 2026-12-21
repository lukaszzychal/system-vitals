import Testing

@testable import SystemVitalsCore

@Suite("Byte format")
struct ByteFormatTests {
    private let gib: UInt64 = 1 << 30
    private let mib: UInt64 = 1 << 20

    // Named constants: inline shift expressions in `arguments` are too slow to type-check on older compilers.
    private static let oneGiB: UInt64 = 1_073_741_824
    private static let cases: [(UInt64, String)] = [
        (64 * oneGiB, "64,0 GB"),
        (oneGiB * 562 / 10, "56,2 GB"),
        (oneGiB * 3162 / 100, "31,6 GB"),
        (oneGiB, "1,0 GB"),
    ]

    @Test("gigabytes always have one decimal, so values line up", arguments: cases)
    func gigabytes(bytes: UInt64, expected: String) {
        #expect(ByteFormat.memory(bytes, decimalSeparator: ",") == expected)
    }

    @Test("below one gigabyte shows whole megabytes")
    func megabytes() {
        #expect(ByteFormat.memory(512 * mib, decimalSeparator: ",") == "512 MB")
        #expect(ByteFormat.memory(0, decimalSeparator: ",") == "0 MB")
    }

    @Test("uses the separator it is given")
    func separator() {
        #expect(ByteFormat.memory(3 * gib / 2, decimalSeparator: ".") == "1.5 GB")
    }
}
