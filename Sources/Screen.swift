import AppKit

/// The top of the built-in screen, measured: where the menu bar and the notch are.
struct Top: Equatable {
    var frame: CGRect        // the whole screen
    var bar: CGFloat         // the menu bar's height
    var notch: ClosedRange<CGFloat>   // from the screen's left edge

    static func find() -> Top? {
        for screen in NSScreen.screens {
            guard let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea else { continue }
            let bar = max(screen.safeAreaInsets.top, screen.frame.maxY - screen.visibleFrame.maxY)
            return Top(frame: screen.frame, bar: min(bar, screen.safeAreaInsets.top + 2),
                       notch: left.width...(screen.frame.width - right.width))
        }
        return nil   // no notch: an outside monitor, or the lid is closed
    }
}

/// A see-through window that never takes a click or the keyboard.
final class ClearWindow: NSPanel {
    init(level: Int) {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        self.level = NSWindow.Level(rawValue: level)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        ignoresMouseEvents = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        // on every desktop, and not in full-screen apps
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
    }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    // macOS would push the window below the menu bar
    override func constrainFrameRect(_ rect: NSRect, to screen: NSScreen?) -> NSRect { rect }
}
