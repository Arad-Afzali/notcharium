import AppKit

/// The top of the built-in screen, measured: where the menu bar and the notch are.
struct Top: Equatable {
    var frame: CGRect        // the whole screen
    var bar: CGFloat         // the menu bar's height
    var notch: ClosedRange<CGFloat>   // from the screen's left edge
    var depth: CGFloat       // the notch's height

    /// The app was drawn beside a notch 38 points high. The notch is about as large on every
    /// MacBook, but its points differ with the model and the chosen resolution, so everything
    /// follows its height and looks equally large on all of them.
    var scale: CGFloat { min(1.6, max(0.5, depth / 38)) }

    /// The notch with the rings beside it: 28 points each, 4 from the notch, 4 from the outside.
    func beside(left: Bool = true, right: Bool = true) -> CGRect {
        let ring = 36 * scale, l = left ? ring : 0, r = right ? ring : 0
        return CGRect(x: frame.minX + notch.lowerBound - l, y: frame.maxY - depth, width: notch.upperBound - notch.lowerBound + l + r, height: depth)
    }

    static func find() -> Top? {
        for screen in NSScreen.screens {
            guard let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea else { continue }
            let bar = max(screen.safeAreaInsets.top, screen.frame.maxY - screen.visibleFrame.maxY)
            return Top(frame: screen.frame, bar: min(bar, screen.safeAreaInsets.top + 2),
                       notch: left.width...(screen.frame.width - right.width), depth: screen.safeAreaInsets.top)
        }
        return nil   // no notch: an outside monitor, or the lid is closed
    }
}

/// A layer of its own above every desktop and full-screen app, so what is in it stands still
/// while they slide past underneath, like the notch itself. macOS has no public way to do this;
/// these functions are its own private ones. If one is ever missing, the windows still show on
/// every desktop and in full screen, and only blink during the slide.
enum FixedLayer {
    private typealias Connection = @convention(c) () -> Int32
    private typealias Create = @convention(c) (Int32, Int32, CFDictionary?) -> UInt64
    private typealias SetLevel = @convention(c) (Int32, UInt64, Int32) -> Int32
    private typealias Show = @convention(c) (Int32, CFArray) -> Int32
    private typealias Add = @convention(c) (Int32, UInt64, CFArray, Int32) -> Int32

    private static let library = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)
    private static func function<T>(_ name: String, _ type: T.Type) -> T? {
        library.flatMap { dlsym($0, name) }.map { unsafeBitCast($0, to: type) }
    }
    private static let layer: (connection: Int32, id: UInt64, add: Add)? = {
        guard let connection = function("SLSMainConnectionID", Connection.self)?(),
              let create = function("SLSSpaceCreate", Create.self), let level = function("SLSSpaceSetAbsoluteLevel", SetLevel.self),
              let show = function("SLSShowSpaces", Show.self),
              let add = function("SLSSpaceAddWindowsAndRemoveFromSpaces", Add.self) else { return nil }
        let id = create(connection, 1, nil)
        guard id != 0 else { return nil }
        _ = level(connection, id, 1)
        _ = show(connection, [NSNumber(value: id)] as CFArray)
        return (connection, id, add)
    }()
    static var works: Bool { layer != nil }

    static func hold(_ window: NSWindow) {
        guard let layer else { return }
        _ = layer.add(layer.connection, layer.id, [NSNumber(value: window.windowNumber)] as CFArray, 7)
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
    func show(_ on: Bool) {
        if !on { orderOut(nil) } else if !isVisible { orderFrontRegardless(); FixedLayer.hold(self) }
    }
    /// Gone while the panel is open; back once the black has shrunk to the notch again.
    func hide(_ on: Bool) {
        guard let layer = contentView?.layer, layer.opacity != (on ? 0 : 1) else { return }
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = on ? layer.presentation()?.opacity ?? 1 : 0
        fade.duration = on ? 0.08 : 0.2
        fade.beginTime = on ? 0 : CACurrentMediaTime() + 0.2
        fade.fillMode = .backwards
        layer.opacity = on ? 0 : 1
        layer.add(fade, forKey: "hide")
    }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    // macOS would push the window below the menu bar
    override func constrainFrameRect(_ rect: NSRect, to screen: NSScreen?) -> NSRect { rect }
}
