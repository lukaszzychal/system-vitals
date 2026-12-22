import AppKit
import SwiftUI
import WidgetKit

/// Draws controls as in the active window; the window itself is never shown.
private final class OffscreenWindow: NSWindow {
    override var isKeyWindow: Bool { true }
    override var isMainWindow: Bool { true }
    // AppKit's own question when it picks accent colours or the grey, inactive look.
    @objc(_hasActiveAppearance) func hasActiveAppearance() -> Bool { true }
    @objc(_hasKeyAppearance) func hasKeyAppearance() -> Bool { true }
}

@MainActor
private enum Render {
    static let scale = 2.0
    static let backdrop = NSColor(srgbRed: 0.17, green: 0.20, blue: 0.25, alpha: 1)

    static func image(of view: NSView) -> NSImage {
        let size = view.bounds.size
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
            bytesPerRow: 0, bitsPerPixel: 0)!
        bitmap.size = size
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let image = NSImage(size: size)
        image.addRepresentation(bitmap)
        return image
    }

    /// `height` nil: as tall as the content wants. The run loop turns so that `.task` can load data.
    static func content(_ view: some View, width: CGFloat, height: CGFloat? = nil, title: String? = nil) -> NSImage {
        let host = NSHostingView(rootView: AnyView(view.environment(\.controlActiveState, .key)))
        let size = NSSize(width: width, height: height ?? host.fittingSize.height)
        let window = OffscreenWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: title == nil ? [.borderless] : [.titled, .closable],
            backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .darkAqua)
        window.title = title ?? ""
        window.contentView = host
        window.setContentSize(size)
        RunLoop.main.run(until: Date().addingTimeInterval(1.5))
        window.layoutIfNeeded()
        return image(of: title == nil ? host : host.superview ?? host)
    }

    /// Places images on the backdrop with rounded corners and a shadow, and writes a PNG.
    static func save(_ name: String, size: NSSize, _ parts: [(image: NSImage, origin: NSPoint, radius: CGFloat)]) {
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
            bytesPerRow: 0, bitsPerPixel: 0)!
        bitmap.size = size
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        backdrop.setFill()
        NSRect(origin: .zero, size: size).fill()
        for part in parts {
            let frame = NSRect(origin: part.origin, size: part.image.size)
            let shape = NSBezierPath(roundedRect: frame, xRadius: part.radius, yRadius: part.radius)
            NSGraphicsContext.saveGraphicsState()
            let shadow = NSShadow()
            shadow.shadowColor = .black.withAlphaComponent(0.45)
            shadow.shadowBlurRadius = 18
            shadow.shadowOffset = NSSize(width: 0, height: -6)
            shadow.set()
            NSColor.black.setFill()
            shape.fill()
            NSGraphicsContext.restoreGraphicsState()
            NSGraphicsContext.saveGraphicsState()
            shape.addClip()
            part.image.draw(in: frame)
            NSGraphicsContext.restoreGraphicsState()
        }
        NSGraphicsContext.restoreGraphicsState()
        let url = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent("\(name).png")
        do {
            try bitmap.representation(using: .png, properties: [:])?.write(to: url)
            print("\(url.lastPathComponent) \(bitmap.pixelsWide)x\(bitmap.pixelsHigh)")
        } catch {
            fatalError("cannot write \(url.path): \(error)")
        }
    }

    static func framed(_ name: String, _ image: NSImage, radius: CGFloat) {
        let margin = 36.0
        save(
            name, size: NSSize(width: image.size.width + 2 * margin, height: image.size.height + 2 * margin),
            [(image, NSPoint(x: margin, y: margin), radius)])
    }

    /// The app's own menu bar item on a dark strip, as macOS would draw it.
    static func menuBar(_ model: VitalsModel, width: CGFloat) -> NSImage {
        let title = MenuBarTitle.attributed(
            MenuBarLabel.segments(for: model.snapshot), style: .text, levels: AlertLevel.byBarValue(model.alerts))
        let strip = HStack {
            Spacer()
            Text(AttributedString(title)).foregroundStyle(.white)
            Spacer()
        }
        .frame(width: width, height: 28)
        .background(Color(white: 0.1))
        return content(strip, width: width, height: 28)
    }

    static func panel(_ name: String, model: VitalsModel) {
        let panel = content(VitalsPanel(model: model), width: 380)
        let bar = menuBar(model, width: 230)
        let margin = 36.0
        let gap = 10.0
        let size = NSSize(
            width: panel.size.width + 2 * margin, height: panel.size.height + bar.size.height + gap + 2 * margin)
        save(
            name, size: size,
            [
                (panel, NSPoint(x: margin, y: margin), 12),
                (bar, NSPoint(x: (size.width - bar.size.width) / 2, y: margin + panel.size.height + gap), 8),
            ])
    }

    static func widget(_ family: WidgetFamily, width: CGFloat) -> NSImage {
        let view = VitalsWidgetView(family: family, entry: VitalsEntry(date: Date(), snapshot: Demo.widget))
            .padding(16)
            .frame(width: width, height: 170)
            .background(Color(white: 0.16))
        return content(view, width: width, height: 170)
    }
}

MainActor.assumeIsolated {
    NSApplication.shared.appearance = NSAppearance(named: .darkAqua)
    // Read by VitalsModel instead of the saved settings, and never written to disk.
    var arguments = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
    arguments["appSort"] = "memory"
    arguments["labelStyle"] = "text"
    arguments["notificationsEnabled"] = true
    arguments["alertSettings"] = Data()
    UserDefaults.standard.setVolatileDomain(arguments, forName: UserDefaults.argumentDomain)

    Render.panel("panel", model: Demo.model(alert: true))
    Demo.expanded = ["app:com.brave.Browser"]
    Render.panel("browser-tabs", model: Demo.model(alert: false))
    Render.framed(
        "history", Render.content(HistoryView(store: Demo.historyStore()), width: 620, height: 760, title: "Historia"),
        radius: 12)
    Render.framed(
        "alert-settings",
        Render.content(
            AlertSettingsView(model: Demo.model(alert: false)), width: 460, height: 760, title: "Ustawienia alertów"),
        radius: 12)
    let small = Render.widget(.systemSmall, width: 170)
    let medium = Render.widget(.systemMedium, width: 364)
    Render.save(
        "widget", size: NSSize(width: 36 + 170 + 24 + 364 + 36, height: 242),
        [(small, NSPoint(x: 36, y: 36), 22), (medium, NSPoint(x: 230, y: 36), 22)])
}
