import AppKit

/// The menu bar icon: the top of the screen with its notch, and a usage ring under it. macOS
/// colours it to fit the menu bar.
enum Icon {
    static let menuBar: NSImage = {
        let image = NSImage(size: NSSize(width: 20, height: 18), flipped: true) { _ in
            func line(_ width: CGFloat, _ strength: CGFloat, _ draw: (NSBezierPath) -> Void) {
                let path = NSBezierPath()
                draw(path)
                path.lineWidth = width
                path.lineCapStyle = .round
                NSColor.black.withAlphaComponent(strength).setStroke()
                path.stroke()
            }
            line(1.5, 1) {   // the edge of the screen, with its corners
                $0.move(to: NSPoint(x: 1.5, y: 6))
                $0.appendArc(from: NSPoint(x: 1.5, y: 1.5), to: NSPoint(x: 10, y: 1.5), radius: 3)
                $0.appendArc(from: NSPoint(x: 18.5, y: 1.5), to: NSPoint(x: 18.5, y: 6), radius: 3)
                $0.line(to: NSPoint(x: 18.5, y: 6))
            }
            NSColor.black.setFill()
            NSBezierPath(roundedRect: NSRect(x: 6.5, y: 0.75, width: 7, height: 4), xRadius: 1.4, yRadius: 1.4).fill()
            let middle = NSPoint(x: 10, y: 12)
            line(1.8, 0.35) { $0.appendArc(withCenter: middle, radius: 4.4, startAngle: 135, endAngle: 45, clockwise: false) }
            line(1.8, 1) { $0.appendArc(withCenter: middle, radius: 4.4, startAngle: 135, endAngle: 315, clockwise: false) }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Terrarium Notch"
        return image
    }()
}
