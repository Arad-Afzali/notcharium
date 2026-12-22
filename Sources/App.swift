import AppKit

/// What the menu bar icon switches on and off; kept between starts.
struct Options {
    var rings = Options.on("rings"), glow = Options.on("glow"), panel = Options.on("panel")
    static func on(_ key: String) -> Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? true }
}

final class App: NSObject, NSApplicationDelegate {
    private let glow = Glow(), rings = Rings(), panel = Panel(), meter = Meter()
    private lazy var hover = Hover(zone: { [unowned self] in zone }, touch: { [unowned self] in panel.touch($0) },
                                   turn: { [unowned self] in turn($0) })
    private var item: NSStatusItem!, look: NSKeyValueObservation?, timer: Timer?
    private var options = Options(), load = Load(), measured = false, usage = Terrarium()
    private var top: Top?, light = false, awake = true

    func applicationDidFinishLaunching(_ note: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "leaf.fill", accessibilityDescription: "Terrarium Notch")
        // the menu bar follows the wallpaper, not the Mac's light or dark mode; its icons know which
        look = item.button?.observe(\.effectiveAppearance, options: [.initial]) { [weak self] button, _ in
            let name = button.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua, .vibrantLight, .vibrantDark])
            DispatchQueue.main.async { self?.light = name == .aqua || name == .vibrantLight; self?.show() }
        }
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(place), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        let screens = NSWorkspace.shared.notificationCenter
        screens.addObserver(self, selector: #selector(slept), name: NSWorkspace.screensDidSleepNotification, object: nil)
        screens.addObserver(self, selector: #selector(woke), name: NSWorkspace.screensDidWakeNotification, object: nil)

        menu()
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
        guard awake, glow.window.isVisible || rings.window.isVisible || panel.isOpen else { return }
        if let new = meter.read() {
            measured = true
            if new.differs(from: load) {
                load = new
                glow.show(load)
            }
        }
        usage = Terrarium.read()
        rings.show(usage, light: light && !panel.isOpen)
        if panel.isOpen { panel.update(Terrarium.readPanel(measured ? load : nil)) }
    }

    @objc private func place() {
        top = Top.find()
        if let top { glow.place(top); rings.place(top); panel.place(top) }
        show()
    }

    private func show() {
        glow.window.show(top != nil && options.glow)
        rings.window.show(top != nil && options.rings)
        glow.light = light
        glow.draw()
        rings.show(usage, light: light && !panel.isOpen)
        hover.on = top != nil && options.panel
    }

    // ---------- the panel ----------
    /// The notch with its rings; once open, the whole panel.
    private var zone: CGRect {
        if panel.isOpen { return panel.area }
        guard let top else { return .zero }
        let rings: CGFloat = options.rings ? 36 : 0
        return CGRect(x: top.frame.minX + top.notch.lowerBound - rings, y: top.frame.maxY - 38,
                      width: top.notch.upperBound - top.notch.lowerBound + 2 * rings, height: 40)   // the very top edge counts too
    }
    private func turn(_ open: Bool) {
        open ? panel.open(Terrarium.readPanel(measured ? load : nil)) : panel.close()
        rings.show(usage, light: light && !open)
        if open { tick() }
    }

    // ---------- the menu bar icon ----------
    private func menu() {
        let menu = NSMenu()
        for (title, key, on) in [("Rings", "rings", options.rings), ("Glow", "glow", options.glow),
                                 ("Widgets when you hover", "panel", options.panel)] {
            let row = menu.addItem(withTitle: title, action: #selector(flip), keyEquivalent: "")
            row.representedObject = key
            row.state = on ? .on : .off
            row.target = self
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Terrarium Notch", action: #selector(NSApplication.terminate), keyEquivalent: "")
        item.menu = menu
    }
    @objc private func flip(_ row: NSMenuItem) {
        UserDefaults.standard.set(row.state == .off, forKey: row.representedObject as! String)
        options = Options()
        menu()
        show()
    }

    // ---------- the self-test: open the app with --test ----------
    private func test() {
        guard let top else { print("no notch found"); return NSApp.terminate(nil) }
        print("screen \(Int(top.frame.width)) wide, menu bar \(top.bar) high, notch \(top.notch), menu bar is \(light ? "light" : "dark")")
        let mine = [glow.window.windowNumber, rings.window.windowNumber]
        let taken = stride(from: top.frame.minX + 20, to: top.frame.maxX, by: 40).filter {
            mine.contains(NSWindow.windowNumber(at: CGPoint(x: $0, y: top.frame.maxY - 15), belowWindowWithWindowNumber: 0))
        }
        print("clicks this app would take along the menu bar: \(taken.count) of \(Int(top.frame.width) / 40)")
        print("takes the keyboard: \(NSApp.isActive || rings.window.isKeyWindow)")
        // a window in the fixed layer belongs to no desktop
        let windows = [glow.window, rings.window]
        func held() -> Bool { windows.allSatisfy { $0.isVisible && !$0.isOnActiveSpace } }
        print("fixed layer works \(FixedLayer.works), rings and glow in it \(held())", terminator: "")
        windows.forEach { $0.show(false) }
        show()
        print(", and after switching off and on \(held())")
        print("load: cpu \(Int(load.cpu)), gpu \(Int(load.gpu)), memory \(Int(load.memory)), pressure \(load.pressure)")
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
            panel.touch(false)   // as when the mouse leaves; macOS needs a moment to notice
            panel.words { [self] in
                print("panel shows: " + $0)
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [self] in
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
        let app = NSApplication.shared, delegate = App()
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}
