import AppKit

final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let glow = Glow(), corner = Corner(), rings = Rings(), ripples = Ripples(), panel = Panel(), settings = SettingsWindow()
    private let meter = Meter(), fans = Fans()
    private lazy var hover = Hover(zone: { [unowned self] in zone }, touch: { [unowned self] in panel.touch($0) },
                                   turn: { [unowned self] in turn($0) })
    private let menu = NSMenu()
    private var item: NSStatusItem!, look: NSKeyValueObservation?, timer: Timer?
    private var options = Options(), load = Load(), measured = false, usage = Terrarium()
    private var top: Top?, light = false, awake = true, trying = 0.0
    private var degrees: Double?, ticks = 0

    func applicationDidFinishLaunching(_ note: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        menu.delegate = self
        icon()
        panel.gear.press = { [unowned self] in turn(false); settings.show() }
        // the menu bar follows the wallpaper, not the Mac's light or dark mode; its icons know which
        look = item.button?.observe(\.effectiveAppearance, options: [.initial]) { [weak self] button, _ in
            let name = button.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua, .vibrantLight, .vibrantDark])
            DispatchQueue.main.async { self?.light = name == .aqua || name == .vibrantLight; self?.show() }
        }
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(place), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        center.addObserver(self, selector: #selector(chosen), name: UserDefaults.didChangeNotification, object: nil)
        center.addObserver(self, selector: #selector(tryFans), name: SettingsView.tryFans, object: nil)
        let screens = NSWorkspace.shared.notificationCenter
        screens.addObserver(self, selector: #selector(slept), name: NSWorkspace.screensDidSleepNotification, object: nil)
        screens.addObserver(self, selector: #selector(woke), name: NSWorkspace.screensDidWakeNotification, object: nil)

        place()
        let timer = Timer(timeInterval: 2, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        timer.tolerance = 0.3
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        tick()
        if CommandLine.arguments.contains("--test") { DispatchQueue.main.asyncAfter(deadline: .now() + 7) { self.test() } }
    }

    @objc private func slept() { awake = false }
    @objc private func woke() { awake = true; place(); tick() }
    /// Every two seconds, but not with the display off, the lid closed or both switched off.
    @objc private func tick() {
        guard awake, glow.window.isVisible || ripples.window.isVisible || corner.window.isVisible || rings.window.isVisible || panel.isOpen else { return }
        if let new = meter.read() {
            measured = true
            if new.differs(from: load) {
                load = new
                glow.show(load)
            }
        }
        feel()
        turnFans()
        usage = Terrarium.read()
        corner.show(usage, light: light, options: options)
        rings.show(usage, light: light)
        if panel.isOpen { panel.update(widgets) }
    }

    /// The ripples follow the fans and the chip's temperature, or for a few seconds the button in Settings.
    private func turnFans() {
        guard ripples.window.isVisible else { return }
        let trying = CACurrentMediaTime() < trying
        ripples.show(!options.fans ? [] : trying ? [0.6, 0.6] : fans.read(), heat: !options.heat ? nil : trying ? 92 : degrees, from: options.from,
                     light: light, strength: options.strength)
    }
    /// The temperature jumps up and down with every small thing the Mac does; this follows it
    /// calmly. Each third time is enough, since many sensors have to be asked.
    private func feel() {
        guard options.heat, ripples.window.isVisible else { degrees = nil; ticks = 0; return }
        defer { ticks += 1 }
        guard ticks % 3 == 0, let new = fans.temperature() else { return }
        degrees = degrees.map { $0 + 0.3 * (new - $0) } ?? new
    }
    @objc private func tryFans() {
        trying = CACurrentMediaTime() + 12
        turnFans()
    }

    @objc private func place() {
        top = Top.find()
        if let top { glow.place(top); ripples.place(top, options.waves); corner.place(top); rings.place(top); panel.place(top, widgets: options.widgets.count) }
        show()
    }

    private func show() {
        glow.window.show(top != nil && options.glow)
        corner.window.show(top != nil && options.corner)
        rings.window.show(top != nil && options.rings)
        ripples.window.show(top != nil && (options.fans || options.heat))
        turnFans()
        glow.light = light
        glow.options = options
        glow.draw()
        rings.choose(claude: options.claude, antigravity: options.antigravity)
        rings.show(usage, light: light)
        corner.show(usage, light: light, options: options)
        hover.wait = options.wait.seconds
        hover.on = top != nil && options.panel && !options.widgets.isEmpty
    }

    // ---------- the panel ----------
    /// The notch with its rings; once open, the whole panel.
    private var zone: CGRect {
        if panel.isOpen { return panel.area }
        guard var zone = top?.beside(left: options.rings && options.claude, right: options.rings && options.antigravity) else { return .zero }
        zone.size.height += 2   // the very top edge counts too
        return zone
    }
    private var widgets: [String: Any] {
        Terrarium.readPanel(measured ? load : nil).merging(["show": options.widgets]) { $1 }
    }
    private func turn(_ open: Bool) {
        rings.window.hide(open)   // the widgets say the same, larger
        corner.window.hide(open)
        ripples.window.hide(open)   // the panel would cut them in half
        open ? panel.open(widgets) : panel.close()
        if open { tick() }
    }

    // ---------- the menu bar icon ----------
    /// Hidden, it stays there without a picture or a width: it is how the app knows whether the
    /// menu bar is light or dark, and macOS tells that only to icons it shows.
    private func icon() {
        item.length = options.icon ? NSStatusItem.squareLength : 0
        item.button?.image = options.icon ? Icon.menuBar : nil
        item.button?.isEnabled = options.icon
        item.menu = options.icon ? menu : nil
    }
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func add(_ title: String, _ action: Selector, _ on: Bool = false, key: String? = nil, shortcut: String = "") {
            let row = menu.addItem(withTitle: title, action: action, keyEquivalent: shortcut)
            row.representedObject = key
            row.state = on ? .on : .off
            row.target = self
        }
        for style in Options.Style.allCases { add(style.rawValue, #selector(choose), options.usage && options.style == style, key: style.rawValue) }
        menu.addItem(.separator())
        add("Colour", #selector(flip), options.glow, key: "glow")
        add("Widgets when you hover", #selector(flip), options.panel, key: "panel")
        menu.addItem(.separator())
        add("Start at login", #selector(flipLogin), Login.on)
        add("Settings…", #selector(openSettings), shortcut: ",")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Notcharium", action: #selector(NSApplication.terminate), keyEquivalent: "q")
    }
    @objc private func flip(_ row: NSMenuItem) {
        UserDefaults.standard.set(row.state == .off, forKey: row.representedObject as! String)
    }
    /// Rings or corner glow; choosing the one that is on switches it off.
    @objc private func choose(_ row: NSMenuItem) {
        UserDefaults.standard.set(row.representedObject, forKey: "style")
        UserDefaults.standard.set(row.state == .off, forKey: "rings")
    }
    @objc private func flipLogin(_ row: NSMenuItem) {
        Login.set(row.state == .off)
        if Login.blocked { settings.show() }   // it says what macOS is waiting for
    }
    @objc private func openSettings() { settings.show() }

    /// Opening the app while it runs shows Settings, also when the menu bar has no room for the icon.
    func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool {
        settings.show()
        return false
    }

    /// Something was chosen in the menu or in Settings.
    @objc private func chosen() {
        DispatchQueue.main.async { [self] in
            let new = Options()
            guard new != options else { return }
            options = new
            icon()
            place()
        }
    }

    // ---------- the self-test: open the app with --test ----------
    private func test() {
        guard let top else { print("no notch found"); return NSApp.terminate(nil) }
        print("screen \(Int(top.frame.width)) wide, menu bar \(top.bar) high, notch \(top.notch), menu bar is \(light ? "light" : "dark")")
        let beside = options.rings ? rings.window : corner.window
        print("beside the notch: \(options.usage ? options.style.rawValue : "nothing"), only that \(rings.window.isVisible == options.rings && corner.window.isVisible == options.corner)")
        let mine = [glow.window.windowNumber, ripples.window.windowNumber, corner.window.windowNumber, rings.window.windowNumber]
        let taken = stride(from: top.frame.minX + 20, to: top.frame.maxX, by: 40).filter {
            mine.contains(NSWindow.windowNumber(at: CGPoint(x: $0, y: top.frame.maxY - 15), belowWindowWithWindowNumber: 0))
        }
        print("clicks this app would take along the menu bar: \(taken.count) of \(Int(top.frame.width) / 40)")
        print("takes the keyboard: \(NSApp.isActive || rings.window.isKeyWindow)")
        // a window in the fixed layer belongs to no desktop
        let windows = [glow.window, ripples.window] + (options.usage ? [beside] : [])
        func held() -> Bool { windows.allSatisfy { $0.isVisible && !$0.isOnActiveSpace } }
        print("fixed layer works \(FixedLayer.works), they are in it \(held())", terminator: "")
        windows.forEach { $0.show(false) }
        show()
        print(", and after switching off and on \(held())")
        print("start at login: \(Login.on)")
        if CommandLine.arguments.contains("--login") {   // macOS shows a message about it, so only when asked
            let was = Login.on
            print("  switched the other way \(Login.set(!was)), and back \(Login.set(was)), as before \(Login.on == was)")
        }
        print("load: cpu \(Int(load.cpu)), gpu \(Int(load.gpu)), memory \(Int(load.memory)), pressure \(load.pressure)")
        print("fans: \(fans.count), turning at \(fans.read().map { "\(Int($0 * 100))%" }), ripples moving \(ripples.moving)", terminator: "")
        let calm = ripples.glowing
        tryFans()
        print(", and when tried \(ripples.moving)")
        print("temperature: \(degrees.map { "\(Int($0)) degrees" } ?? "none"), glow \(calm), and when tried \(ripples.glowing)")
        func text(_ u: Usage?) -> String { u.map { "session \($0.session?.percent ?? -1), week \($0.week?.percent ?? -1)" } ?? "none" }
        print("claude: \(text(usage.claude)) | antigravity: \(text(usage.antigravity)) | fresh \(usage.fresh)")
        let start = CACurrentMediaTime()
        turn(true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [self] in
            print("panel: numbers there after \(Int((panel.opened - start) * 1000)) ms, takes the keyboard \(NSApp.isActive || panel.window.isKeyWindow)")
            func hit(_ x: CGFloat, _ y: CGFloat) -> Bool {
                NSWindow.windowNumber(at: CGPoint(x: panel.area.minX + x, y: top.frame.maxY - y), belowWindowWithWindowNumber: 0) == panel.window.windowNumber
            }
            let on = hit(500, 200)
            let gear = panel.window.convertToScreen(panel.gear.convert(panel.gear.bounds, to: nil))
            let press = panel.gear.press, at = panel.window.convertPoint(fromScreen: CGPoint(x: gear.midX, y: gear.midY))
            var pressed = false
            panel.gear.press = { pressed = true }   // Settings would take the keyboard
            func click(_ type: NSEvent.EventType) -> NSEvent {
                NSEvent.mouseEvent(with: type, location: at, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                                   windowNumber: panel.window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
            }
            NSApp.postEvent(click(.leftMouseUp), atStart: false)
            panel.window.sendEvent(click(.leftMouseDown))
            print("the gear is there \(hit(gear.midX - panel.area.minX, top.frame.maxY - gear.midY)), icon shown \(options.icon), \(Int(item.button?.window?.frame.width ?? 0)) wide")
            panel.touch(false)   // as when the mouse leaves; macOS needs a moment to notice
            panel.words { [self] in
                print("panel shows: " + $0)
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [self] in
                    print("the gear answers a click: \(pressed)")   // macOS brings the click a moment later
                    panel.gear.press = press
                    print("clicks on the open panel stay on it \(on), beside it they pass \(!hit(-20, 200))")
                    turn(false)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [self] in
                        print("panel closed again: \(!panel.window.isVisible)")
                        fflush(stdout)
                        NSApp.terminate(nil)
                    }
                }
            }
        }
    }
}

@main enum Main {
    static func main() {
        Options.bring()
        let app = NSApplication.shared, delegate = App()
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}
