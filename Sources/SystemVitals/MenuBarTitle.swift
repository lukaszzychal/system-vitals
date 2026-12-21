import AppKit
import SystemVitalsCore

/// Builds the attributed title of the status item in the chosen label style.
@MainActor
enum MenuBarTitle {
    private static let font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
    /// A figure space keeps "5%" as wide as "12%", so the item does not jitter every two seconds.
    private static let figureSpace = "\u{2007}"

    static func attributed(_ segments: [LabelSegment], style: LabelStyle) -> NSAttributedString {
        let title = NSMutableAttributedString()
        for (index, segment) in segments.enumerated() {
            if index > 0 { title.append(text(style == .icons ? "  " : " · ")) }
            switch style {
            case .text:
                let word = MenuBarLabel.word(segment.metric)
                title.append(text(word.isEmpty ? padded(segment.value) : "\(word) \(padded(segment.value))"))
            case .icons:
                if let icon = icon(for: segment.metric) {
                    title.append(icon)
                    title.append(text(" "))
                }
                title.append(text(padded(segment.value)))
            }
        }
        return title
    }

    private static func padded(_ value: String) -> String {
        value.count == 2 && value.hasSuffix("%") ? figureSpace + value : value
    }

    private static func text(_ string: String) -> NSAttributedString {
        NSAttributedString(string: string, attributes: [.font: font])
    }

    private static func icon(for metric: Metric) -> NSAttributedString? {
        let name =
            switch metric {
            case .cpu: "cpu"
            case .memory: "memorychip"
            case .temperature: "thermometer.medium"
            }
        let configuration = NSImage.SymbolConfiguration(pointSize: NSFont.systemFontSize, weight: .regular)
        guard
            let image = NSImage(systemSymbolName: name, accessibilityDescription: MenuBarLabel.word(metric))?
                .withSymbolConfiguration(configuration)
        else { return nil }
        image.isTemplate = true  // follows the menu bar's light or dark text colour
        let attachment = NSTextAttachment()
        attachment.image = image
        // Centre the symbol on the digits instead of sitting it on the baseline.
        let offset = (font.capHeight - image.size.height) / 2
        attachment.bounds = CGRect(x: 0, y: offset, width: image.size.width, height: image.size.height)
        return NSAttributedString(attachment: attachment)
    }
}
