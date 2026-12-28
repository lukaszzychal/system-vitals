import AppKit
import SystemVitalsCore

/// Builds the attributed title of the status item in the chosen label style.
@MainActor
enum MenuBarTitle {
    private static let font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
    /// A figure space keeps "5%" as wide as "12%", so the item does not jitter every two seconds.
    private static let figureSpace = "\u{2007}"

    /// Between an icon and its value, and between two values with icons. Narrow on purpose: next to the notch
    /// macOS hides the whole item when it is a few points too wide.
    private static let iconGap = "\u{200A}"
    private static let valueGap = "\u{2005}"

    /// `levels`: values under an alert are drawn orange (warning) or red (critical).
    static func attributed(
        _ segments: [LabelSegment], style: LabelStyle, levels: [Metric: AlertLevel] = [:]
    ) -> NSAttributedString {
        // Nothing to show now ("only on alert"): the app's icon stays, so the panel can still be opened.
        guard !segments.isEmpty else {
            let worst = levels.values.max().flatMap(AlertStyle.nsColor)
            return symbol("gauge.with.dots.needle.33percent", description: "System Vitals", color: worst)
                ?? text("SV", color: worst)
        }
        let title = NSMutableAttributedString()
        for (index, segment) in segments.enumerated() {
            let color = levels[segment.metric].flatMap(AlertStyle.nsColor)
            if index > 0 { title.append(text(style == .icons ? valueGap : " · ")) }
            switch style {
            case .text:
                let word = MenuBarLabel.word(segment.metric)
                if !word.isEmpty { title.append(text("\(word) ")) }
                title.append(text(padded(segment.value), color: color))
                if segment.isPluggedIn, let bolt = symbol("bolt.fill", description: "zasilacz", scale: 0.75) {
                    title.append(bolt)
                }
            case .icons:
                if let icon = icon(for: segment) {
                    title.append(icon)
                    title.append(text(iconGap))
                }
                title.append(text(padded(segment.value), color: color))
            }
        }
        return title
    }

    static func space(_ width: CGFloat) -> NSAttributedString {
        guard width > 0 else { return NSAttributedString() }
        let attachment = NSTextAttachment()
        attachment.image = NSImage(size: NSSize(width: width, height: 1))
        attachment.bounds = CGRect(x: 0, y: 0, width: width, height: 1)
        return NSAttributedString(attachment: attachment)
    }

    private static func padded(_ value: String) -> String {
        value.count == 2 && value.hasSuffix("%") ? figureSpace + value : value
    }

    private static func text(_ string: String, color: NSColor? = nil) -> NSAttributedString {
        var attributes: [NSAttributedString.Key: Any] = [.font: font]
        if let color { attributes[.foregroundColor] = color }
        return NSAttributedString(string: string, attributes: attributes)
    }

    private static func icon(for segment: LabelSegment) -> NSAttributedString? {
        let name =
            switch segment.metric {
            case .cpu: "cpu"
            case .memory: "memorychip"
            case .temperature: "thermometer.medium"
            case .battery: segment.batterySymbol ?? "battery.0percent"
            case .disk: "internaldrive"
            }
        return symbol(name, description: MenuBarLabel.word(segment.metric))
    }

    private static func symbol(_ name: String, description: String, scale: CGFloat = 1, color: NSColor? = nil)
        -> NSAttributedString?
    {
        var configuration = NSImage.SymbolConfiguration(pointSize: NSFont.systemFontSize * scale, weight: .regular)
        if let color { configuration = configuration.applying(.init(paletteColors: [color])) }
        guard
            let image = NSImage(systemSymbolName: name, accessibilityDescription: description)?
                .withSymbolConfiguration(configuration)
        else { return nil }
        image.isTemplate = color == nil  // follows the menu bar's light or dark text colour
        let attachment = NSTextAttachment()
        attachment.image = image
        // Centre the symbol on the digits instead of sitting it on the baseline.
        let offset = (font.capHeight - image.size.height) / 2
        attachment.bounds = CGRect(x: 0, y: offset, width: image.size.width, height: image.size.height)
        return NSAttributedString(attachment: attachment)
    }
}
