import AppKit
import WebKit

/// The panel with the three large widgets. The black of the notch itself grows into it, and
/// shrinks back. The widgets are Agent Terrarium's own (see panel/build.py), in a web page.
final class Panel: NSObject, WKNavigationDelegate {
    /// Where things are for a screen: widgets of 304 points, 14 apart, 16 beside and 18 below
    /// them, and above them the notch. All of it scaled like the notch, but the text stays
    /// readable and the panel stays on the screen.
    struct Layout {
        let scale: CGFloat, size: CGSize, page: CGRect, gear: CGRect   // from the panel's bottom left
        init(_ top: Top, widgets: Int) {
            let n = CGFloat(max(1, widgets)), width = 304 * n + 14 * (n - 1) + 32
            scale = min(max(0.8, top.scale), (top.frame.width - 24) / width)
            page = CGRect(x: 16 * scale, y: 18 * scale, width: (width - 32) * scale, height: 304 * scale)
            size = CGSize(width: width * scale, height: page.maxY + max(44 * scale, top.depth + 5))
            // in the strip beside the notch, above the last widget's right end
            gear = CGRect(x: page.maxX - 28 * scale, y: (page.maxY + size.height) / 2 - 14 * scale, width: 28 * scale, height: 28 * scale)
        }
    }
    private var size = CGSize.zero
    private static let shade: CGFloat = 44              // room for the shadow
    let window = ClearWindow(level: 28)
    private let black = CALayer(), cut = CALayer(), page: WKWebView   // cut: the widgets show only on the black
    private let inside = NSView()
    let gear = Gear()
    private var notch = CGRect.zero, top = CGRect.zero   // in the window, and on the screen
    private(set) var isOpen = false
    private var ready = false, waiting: String?, hiding: DispatchWorkItem?
    private(set) var failed: String?   // for the tests: the page's last error
    var opened = 0.0   // for the self-test: when the page first showed its numbers

    override init() {
        let settings = WKWebViewConfiguration()
        settings.websiteDataStore = .nonPersistent()
        page = WKWebView(frame: .zero, configuration: settings)
        super.init()
        let view = NSView()
        view.layer = CALayer()
        view.wantsLayer = true
        for layer in [black, cut] {
            layer.backgroundColor = .black
            layer.cornerCurve = .continuous
            layer.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
        }
        black.shadowRadius = 18
        black.shadowOffset = CGSize(width: 0, height: -8)
        view.layer!.addSublayer(black)
        inside.wantsLayer = true
        inside.layer!.mask = cut
        inside.addSubview(page)
        inside.addSubview(gear)
        view.addSubview(inside)
        window.contentView = view
        page.navigationDelegate = self
        page.setValue(false, forKey: "drawsBackground")
        page.underPageBackgroundColor = .clear
        page.alphaValue = 0
        gear.alphaValue = 0
        // macOS counts a window in the fixed layer as hidden, and WebKit would stop drawing
        let watch = NSSelectorFromString("_setWindowOcclusionDetectionEnabled:")
        if page.responds(to: watch) {
            typealias Set = @convention(c) (AnyObject, Selector, Bool) -> Void
            unsafeBitCast(page.method(for: watch), to: Set.self)(page, watch, false)
        }
        if let file = Bundle.main.url(forResource: "panel", withExtension: "html") { page.loadFileURL(file, allowingReadAccessTo: file) }
    }

    func place(_ t: Top, widgets: Int) {
        let layout = Layout(t, widgets: widgets)
        size = layout.size
        let shade = Panel.shade, wide = size.width + 2 * shade, high = size.height + shade
        let middle = t.frame.minX + (t.notch.lowerBound + t.notch.upperBound) / 2
        window.setFrame(CGRect(x: middle - wide / 2, y: t.frame.maxY - high, width: wide, height: high), display: true)
        let width = t.notch.upperBound - t.notch.lowerBound
        notch = CGRect(x: (wide - width) / 2, y: high - t.depth, width: width, height: t.depth)
        top = CGRect(x: middle - size.width / 2, y: t.frame.maxY - size.height, width: size.width, height: size.height + 2)
        inside.frame = CGRect(x: 0, y: 0, width: wide, height: high)
        page.frame = layout.page.offsetBy(dx: shade, dy: shade)
        page.pageZoom = layout.scale
        gear.frame = layout.gear.offsetBy(dx: shade, dy: shade)
        gear.size = 15 * layout.scale
        isOpen ? shape(grown, 34, 0.5, seconds: 0) : shape(notch, 11, 0, seconds: 0)
    }

    private var grown: CGRect { CGRect(x: Panel.shade, y: Panel.shade, width: size.width, height: size.height) }

    /// Where the mouse keeps the panel open.
    var area: CGRect { top }

    func open(_ state: [String: Any]) {
        guard !isOpen else { return }
        isOpen = true
        hiding?.cancel()
        update(state)
        window.show(true)
        touch(true)
        shape(grown, 34, 0.5, seconds: 0.36)
        fade(to: 1, after: 0.08, seconds: 0.2)
    }

    /// The panel takes clicks only while the mouse is on it, so its shadow never does.
    func touch(_ on: Bool) { window.ignoresMouseEvents = !(on && isOpen) }

    func close() {
        guard isOpen else { return }
        isOpen = false
        touch(false)
        fade(to: 0, after: 0, seconds: 0.12)
        shape(notch, 11, 0, seconds: 0.3)
        let hide = DispatchWorkItem { [weak self] in
            self?.window.show(false)
            self?.run("panel(null)")
        }
        hiding = hide
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.34, execute: hide)
    }

    func update(_ state: [String: Any]) {
        guard isOpen, let json = try? JSONSerialization.data(withJSONObject: state) else { return }
        run("panel(" + String(decoding: json, as: UTF8.self) + ")")
    }

    private func run(_ script: String) {
        guard ready else { waiting = script; return }
        page.evaluateJavaScript(script) { [weak self] _, error in
            if let error {
                self?.failed = "\((error as NSError).userInfo["WKJavaScriptExceptionMessage"] ?? error)"
                NSLog("panel: %@", self?.failed ?? "")
            }
            if let self, self.opened == 0 { self.opened = CACurrentMediaTime() }
        }
    }
    func webView(_ web: WKWebView, didFinish navigation: WKNavigation!) {
        ready = true
        if let script = waiting { waiting = nil; run(script) }
    }
    func webViewWebContentProcessDidTerminate(_ web: WKWebView) { ready = false; web.reload() }

    // ---------- moving ----------
    private func shape(_ frame: CGRect, _ radius: CGFloat, _ shadow: Float, seconds: Double) {
        let now = black.presentation() ?? black, old = (now.position, now.bounds, now.cornerRadius, now.shadowOpacity)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for layer in [black, cut] {
            layer.frame = frame
            layer.cornerRadius = radius
        }
        black.shadowOpacity = shadow
        if seconds > 0 && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            for (key, from) in [("position", NSValue(point: old.0)), ("bounds", NSValue(rect: old.1)), ("cornerRadius", old.2), ("shadowOpacity", old.3)] as [(String, Any)] {
                let a = CABasicAnimation(keyPath: key)
                a.fromValue = from
                a.duration = seconds
                a.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.25, 1)
                black.add(a, forKey: key)
                if key != "shadowOpacity" { cut.add(a, forKey: key) }
            }
        }
        CATransaction.commit()
    }

    private func fade(to alpha: CGFloat, after wait: Double, seconds: Double) {
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [self] in
            guard isOpen == (alpha > 0) else { return }   // changed its mind meanwhile
            NSAnimationContext.runAnimationGroup { $0.duration = seconds; [page, gear].forEach { $0.animator().alphaValue = alpha } }
        }
    }

    /// For the pictures: the page as an image. `wait` lets time pass until something is true.
    func still(_ state: [String: Any], wait: (Double, () -> Bool) -> Void) -> NSImage {
        var image: NSImage?
        page.alphaValue = 1
        isOpen = true
        update(state)
        wait(5) { opened > 0 }
        wait(0.3) { false }
        let settings = WKSnapshotConfiguration()
        settings.snapshotWidth = NSNumber(value: Double(page.bounds.width) * 2)
        page.takeSnapshot(with: settings) { shot, _ in image = shot }
        wait(5) { image != nil }
        return image ?? NSImage()
    }

    /// For the self-test: what the page shows.
    func words(_ done: @escaping (String) -> Void) {
        page.callAsyncJavaScript("""
            return [...document.querySelectorAll(".tile:not([hidden])")].map((t) => t.innerText.replace(/\\s+/g, " ").trim()).join(" | ")
              + " | visible: " + document.visibilityState + ", clipped: " + [...document.querySelectorAll(".tile")].some((t) => t.scrollHeight > t.clientHeight + 1);
            """, in: nil, in: .defaultClient) { done((try? $0.get() as? String) ?? "no answer") }
    }
}

/// The panel's button for Settings. It works while another app stays in front.
final class Gear: NSButton {
    var size: CGFloat = 15 {
        didSet { image = NSImage(systemSymbolName: "gearshape.fill", accessibilityDescription: "Settings")?.withSymbolConfiguration(.init(pointSize: size, weight: .regular)) }
    }
    private static let calm = NSColor(cgColor: Tone.color(0x8a857c)), bright = NSColor(cgColor: Tone.color(0xf1ece3))
    var press: () -> Void = {}

    init() {
        super.init(frame: .zero)
        isBordered = false
        imagePosition = .imageOnly
        contentTintColor = Gear.calm
        target = self
        action = #selector(pressed)
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    @objc private func pressed() { press() }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { contentTintColor = Gear.bright }
    override func mouseExited(with event: NSEvent) { contentTintColor = Gear.calm }
}

/// Watches where the mouse is, for the panel. macOS asks no permission for positions, and the
/// app sees no clicks and no keys.
final class Hover {
    private var monitors: [Any] = [], timer: Timer?, inside = false, change: DispatchWorkItem?
    private let zone: () -> CGRect, touch: (Bool) -> Void, turn: (Bool) -> Void

    /// `zone` is where the mouse counts as on it now. `touch` hears at once when it comes and
    /// goes, `turn` a moment later, when it has stayed.
    init(zone: @escaping () -> CGRect, touch: @escaping (Bool) -> Void, turn: @escaping (Bool) -> Void) {
        self.zone = zone
        self.touch = touch
        self.turn = turn
    }

    var wait = 0.12   // seconds on the notch before it opens

    var on = false {
        didSet {
            guard on != oldValue else { return }
            if on {
                monitors = [NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { [weak self] _ in self?.look() } as Any]
            } else {
                monitors.forEach(NSEvent.removeMonitor)
                monitors = []
                timer?.invalidate()
                change?.cancel()
                inside = false
                turn(false)
            }
        }
    }

    private func look() {
        let here = zone().contains(NSEvent.mouseLocation)
        guard here != inside else { return }
        inside = here
        touch(here)
        change?.cancel()
        let act = DispatchWorkItem { [weak self] in
            guard let self, self.on else { return }
            if here && Hover.busy { self.inside = false; return }
            self.turn(here)
        }
        change = act
        DispatchQueue.main.asyncAfter(deadline: .now() + (here ? wait : 0.26), execute: act)
        // over the open panel no movements arrive, so look by itself until the mouse has left
        timer?.invalidate()
        if here {
            let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in self?.look() }
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        }
    }

    /// Dragging something, or a menu is down: then the mouse is only passing.
    private static var busy: Bool {
        if NSEvent.pressedMouseButtons != 0 { return true }
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        return list.contains { $0[kCGWindowLayer as String] as? Int == Int(CGWindowLevelForKey(.popUpMenuWindow)) }
    }
}
