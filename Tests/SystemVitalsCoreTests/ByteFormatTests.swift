import Testing

@testable import SystemVitalsCore

@Suite("Byte format")
struct ByteFormatTests {
    private let gib: UInt64 = 1 << 30
    private let mib: UInt64 = 1 << 20

    @Test(
        "gigabytes always have one decimal, so values line up",
        arguments: [
            (UInt64(64) << 30, "64,0 GB"),
            ((UInt64(1) << 30) * 562 / 10, "56,2 GB"),
            ((UInt64(1) << 30) * 3162 / 100, "31,6 GB"),
            (UInt64(1) << 30, "1,0 GB"),
        ])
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
