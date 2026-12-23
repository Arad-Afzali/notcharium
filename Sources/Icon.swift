import AppKit

/// The menu bar icon: the notch between two lights, like CPU and GPU beside it. macOS colours
/// it to fit the menu bar.
enum Icon {
    static let menuBar: NSImage = {
        let image = NSImage(size: NSSize(width: 20, height: 18), flipped: true) { _ in
            let path = NSBezierPath()
            path.lineWidth = 2
            path.lineCapStyle = .round
            for x in [2.2, 17.8] {
                path.move(to: NSPoint(x: x, y: 5))
                path.line(to: NSPoint(x: x, y: 8.6))
            }
            path.move(to: NSPoint(x: 6.7, y: 5))
            path.appendArc(from: NSPoint(x: 6.7, y: 12.2), to: NSPoint(x: 10, y: 12.2), radius: 3)
            path.appendArc(from: NSPoint(x: 13.3, y: 12.2), to: NSPoint(x: 13.3, y: 5), radius: 3)
            path.line(to: NSPoint(x: 13.3, y: 5))
            NSColor.black.setStroke()
            path.stroke()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Notcharium"
        return image
    }()
}
