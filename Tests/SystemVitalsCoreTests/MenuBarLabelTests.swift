import Testing

@testable import SystemVitalsCore

@Suite("Menu bar label")
struct MenuBarLabelTests {
    @Test("shows CPU, RAM and temperature as rounded whole numbers")
    func formatsAllValues() {
        // Given
        let snapshot = VitalsSnapshot(cpuUsage: 0.124, memoryUsage: 0.635, temperatureCelsius: 54.4)

        // When
        let text = MenuBarLabel.text(for: snapshot)

        // Then
        #expect(text == "CPU 12% · RAM 64% · 54°")
    }

    @Test("shows a dash for every value that could not be read")
    func missingValues() {
        let text = MenuBarLabel.text(for: VitalsSnapshot(cpuUsage: nil, memoryUsage: nil, temperatureCelsius: nil))

        #expect(text == "CPU — · RAM — · —°")
    }

    @Test(
        "clamps usage outside 0...1 instead of showing nonsense",
        arguments: [
            (-0.2, "CPU 0%"),
            (1.7, "CPU 100%"),
        ])
    func clampsUsage(usage: Double, expectedPrefix: String) {
        let text = MenuBarLabel.text(for: VitalsSnapshot(cpuUsage: usage, memoryUsage: nil, temperatureCelsius: nil))

        #expect(text.hasPrefix(expectedPrefix))
    }

    @Test("treats a non-finite reading as missing")
    func nonFiniteIsMissing() {
        let text = MenuBarLabel.text(
            for: VitalsSnapshot(cpuUsage: .nan, memoryUsage: .infinity, temperatureCelsius: .nan))

        #expect(text == "CPU — · RAM — · —°")
    }
}

@Suite("Menu bar label segments")
struct MenuBarLabelSegmentTests {
    @Test("one segment per metric, in the order CPU, RAM, temperature")
    func segments() {
        let snapshot = VitalsSnapshot(cpuUsage: 0.05, memoryUsage: 1, temperatureCelsius: nil)

        let segments = MenuBarLabel.segments(for: snapshot)

        #expect(segments.map(\.metric) == [.cpu, .memory, .temperature])
        #expect(segments.map(\.value) == ["5%", "100%", "—°"])
    }

    @Test("label style is stored by a stable raw value", arguments: [(LabelStyle.text, "text"), (.icons, "icons")])
    func styleRawValues(style: LabelStyle, raw: String) {
        #expect(style.rawValue == raw)
        #expect(LabelStyle(rawValue: raw) == style)
    }
}
