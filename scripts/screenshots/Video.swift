import AppKit
import SwiftUI
import WidgetKit

/// The demo video: the panel on the left, a caption and a second window on the right. Raw RGBA frames go
/// to standard output, `render-screenshots.sh` turns them into an MP4. Time is sped up: a real memory
/// alert waits ten minutes.
@MainActor
enum Video {
    private static let pixels = (width: 1680, height: 1440)
    private static let size = NSSize(width: 1200, height: 1440 / 1.4)
    private static let frameRate = 24
    private static let length = 31.0
    private static let brave = "app:com.brave.Browser"

    private struct Caption {
        var from: Double
        var title: String
        var english: String
    }

    private static let captions = [
        Caption(
            from: 0, title: "CPU, RAM i temperatura\nzawsze w pasku menu",
            english: "CPU, memory and temperature,\nalways in the menu bar"),
        Caption(
            from: 6, title: "Alert, gdy jedna aplikacja\nzajmuje za dużo pamięci",
            english: "An alert when one app\ntakes too much memory"),
        Caption(
            from: 12, title: "Które karty są ciężkie?\nNieużywane można uśpić",
            english: "Which tabs are heavy?\nUnused ones can be put to sleep"),
        Caption(
            from: 22, title: "Historia z 7 dni,\nzapisana tylko na Macu",
            english: "Seven days of history,\nkept only on the Mac"),
    ]

    /// Where the pointer is (points from the panel's top left corner) and when; it glides in between.
    private static let pointer: [(time: Double, x: Double, y: Double)] = [
        (0, 300, 640), (12, 300, 640), (13.3, 90, 503), (15.6, 90, 503), (17, 150, 540), (20, 150, 540),
        (21.8, 98, 782), (31, 98, 782),
    ]
    private static let clicks = [13.6, 17.4, 22.0]

    static func run() {
        Demo.browserGB = 6.2
        let model = Demo.model(alert: false)
        let panelWindow = Render.window(VitalsPanel(model: model), width: 380)
        let history = Render.content(
            HistoryView(store: Demo.historyStore()), width: 620, height: 690, title: "Historia")

        var panel = NSImage()
        var bar = NSImage()
        var widget = NSImage()
        var shown = -1
        for frame in 0..<Int(length * Double(frameRate)) {
            let time = Double(frame) / Double(frameRate)
            // The app reads every 2 seconds; clicks show at once.
            let step = Int(time / 2) * 10 + clicks.filter { time >= $0 }.count
            if step != shown {
                shown = step
                advance(model, to: time)
                RunLoop.main.run(until: Date().addingTimeInterval(0.25))
                if let host = panelWindow.contentView {
                    panelWindow.setContentSize(NSSize(width: 380, height: host.fittingSize.height))
                }
                panel = Render.capture(panelWindow)
                bar = Render.menuBar(model, width: 230)
                widget = Render.widget(.systemMedium, width: 364)
            }
            write(
                render(time: time) {
                    let top = size.height - 30
                    Render.draw(bar, at: NSPoint(x: 111, y: top - 28), radius: 8)
                    Render.draw(panel, at: NSPoint(x: 36, y: top - 38 - panel.size.height), radius: 12)
                    let appear = min(max((time - 22) / 0.35, 0), 1)
                    if appear > 0 {
                        NSGraphicsContext.current?.cgContext.setAlpha(appear)
                        NSGraphicsContext.current?.cgContext.beginTransparencyLayer(auxiliaryInfo: nil)
                        Render.draw(history, at: NSPoint(x: 496, y: 60 - (1 - appear) * 14), radius: 12)
                        NSGraphicsContext.current?.cgContext.endTransparencyLayer()
                        NSGraphicsContext.current?.cgContext.setAlpha(1)
                    } else {
                        Render.draw(widget, at: NSPoint(x: 496, y: 430), radius: 22)
                    }
                    drawPointer(time: time, panelTop: top - 38)
                })
        }
    }

    /// The made-up state at a moment of the video.
    private static func advance(_ model: VitalsModel, to time: Double) {
        Demo.extraLoad = 0.10 * sin(time * 0.9) + 0.03 * sin(time * 2.3)
        Demo.idleTabsAsleep = time >= clicks[1]
        Demo.browserGB = time < 4 ? 6.2 + time * 0.2 : (time < 6 ? 8.1 : (Demo.idleTabsAsleep ? 5.6 : 9.8))
        DemoState.shared.expanded = time >= clicks[0] ? [brave] : []
        Demo.update(model, alert: time >= 6 && !Demo.idleTabsAsleep)
    }

    private static func render(time: Double, _ content: () -> Void) -> NSBitmapImageRep {
        let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: pixels.width, pixelsHigh: pixels.height, bitsPerSample: 8,
            samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
            bytesPerRow: pixels.width * 4, bitsPerPixel: 32)!
        bitmap.size = size
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        NSGraphicsContext.current?.imageInterpolation = .high
        Render.backdrop.setFill()
        NSRect(origin: .zero, size: size).fill()
        content()
        drawCaption(time: time)
        NSGraphicsContext.restoreGraphicsState()
        return bitmap
    }

    private static func drawCaption(time: Double) {
        guard let caption = captions.last(where: { $0.from <= time }) else { return }
        let alpha = min((time - caption.from) / 0.3 + (caption.from == 0 ? 1 : 0), 1)
        func text(_ string: String, _ font: NSFont, _ white: Double, top: Double) {
            let attributes: [NSAttributedString.Key: Any] = [
                .font: font, .foregroundColor: NSColor(white: white, alpha: alpha),
            ]
            let string = NSAttributedString(string: string, attributes: attributes)
            string.draw(at: NSPoint(x: 496, y: size.height - top - string.size().height))
        }
        text(caption.title, .systemFont(ofSize: 36, weight: .semibold), 1, top: 44)
        text(caption.english, .systemFont(ofSize: 21), 0.72, top: 142)
        let note = "Dane fikcyjne, czas przyspieszony · Made-up data, sped up"
        NSAttributedString(
            string: note,
            attributes: [.font: NSFont.systemFont(ofSize: 14), .foregroundColor: NSColor(white: 0.62, alpha: 1)]
        ).draw(at: NSPoint(x: 496, y: 26))
    }

    private static func drawPointer(time: Double, panelTop: Double) {
        guard time >= 11.5 else { return }
        let next = pointer.firstIndex { $0.time > time } ?? pointer.count - 1
        let (from, to) = (pointer[max(next - 1, 0)], pointer[next])
        let share = to.time > from.time ? min(max((time - from.time) / (to.time - from.time), 0), 1) : 1
        let ease = share * share * (3 - 2 * share)
        let point = NSPoint(
            x: 36 + from.x + (to.x - from.x) * ease, y: panelTop - (from.y + (to.y - from.y) * ease))
        if let click = clicks.last(where: { $0 <= time }), time - click < 0.45 {
            let age = (time - click) / 0.45
            NSColor.white.withAlphaComponent(0.55 * (1 - age)).setStroke()
            let radius = 6 + 20 * age
            let ring = NSBezierPath(
                ovalIn: NSRect(x: point.x - radius, y: point.y - radius, width: 2 * radius, height: 2 * radius))
            ring.lineWidth = 2.5
            ring.stroke()
        }
        let arrow = NSCursor.arrow
        let image = arrow.image
        image.draw(
            in: NSRect(
                x: point.x - arrow.hotSpot.x, y: point.y - image.size.height + arrow.hotSpot.y,
                width: image.size.width, height: image.size.height))
    }

    private static func write(_ bitmap: NSBitmapImageRep) {
        guard let bytes = bitmap.bitmapData else { return }
        let data = Data(bytesNoCopy: bytes, count: pixels.width * pixels.height * 4, deallocator: .none)
        FileHandle.standardOutput.write(data)
    }
}
