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

/// How macOS draws the menu bar right now. On a desktop it is one window, words included, at
/// level 24. In a full-screen app that window is only black, and the words have their own at 25.
struct MenuBar {
    var fullScreen = false, covers = false   // covers: the black is in front of the given window

    static func look(_ top: Top, _ window: NSWindow) -> MenuBar {
        var bar = MenuBar(), passed = false
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        for info in list {   // front to back
            if info[kCGWindowNumber as String] as? Int == window.windowNumber { passed = true; continue }
            guard let layer = info[kCGWindowLayer as String] as? Int, layer == 24 || layer == 25,
                  let box = info[kCGWindowBounds as String] as? NSDictionary, let frame = CGRect(dictionaryRepresentation: box),
                  frame.width == top.frame.width, frame.height < 60 else { continue }
            if layer == 25 { bar.fullScreen = true } else if !passed { bar.covers = true }
        }
        return bar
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
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
    }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    // macOS would push the window below the menu bar
    override func constrainFrameRect(_ rect: NSRect, to screen: NSScreen?) -> NSRect { rect }
}
