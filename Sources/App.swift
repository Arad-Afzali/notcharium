import AppKit

/// What the menu bar icon switches on and off; kept between starts.
struct Options {
    var rings = Options.on("rings"), glow = Options.on("glow")
    var fullScreen = Options.on("fullScreen")
    static func on(_ key: String) -> Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? true }
}

final class App: NSObject, NSApplicationDelegate {
    private let glow = Glow(), rings = Rings(), meter = Meter()
    private var item: NSStatusItem!, look: NSKeyValueObservation?, timer: Timer?
    private var options = Options(), load = Load(), usage = Terrarium()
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
        let spaces = NSWorkspace.shared.notificationCenter
        spaces.addObserver(self, selector: #selector(moved), name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        spaces.addObserver(self, selector: #selector(slept), name: NSWorkspace.screensDidSleepNotification, object: nil)
        spaces.addObserver(self, selector: #selector(woke), name: NSWorkspace.screensDidWakeNotification, object: nil)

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
    /// Another desktop or a full-screen app; macOS may still be sliding, so look twice.
    @objc private func moved() {
        tick()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { self.tick() }
    }

    /// Every two seconds, but only while there is something to see: not with the display
    /// off, the lid closed, or in a full-screen app the colour is switched off for.
    @objc private func tick() {
        guard awake else { return }
        show()
        guard glow.window.isVisible || rings.window.isVisible else { return }
        if let new = meter.read(), new.differs(from: load) {
            load = new
            glow.show(load)
        }
        usage = Terrarium.read()
        rings.show(usage, light: light)
    }

    @objc private func place() {
        top = Top.find()
        if let top { glow.place(top); rings.place(top) }
        show()
    }

    private func show() {
        guard let top else { glow.window.orderOut(nil); rings.window.orderOut(nil); return }
        let bar = MenuBar.look(top, glow.window)
        let level = bar.fullScreen ? Glow.between : Glow.behind
        if !(options.glow && (options.fullScreen || !bar.fullScreen)) {
            glow.window.orderOut(nil)
        } else if !glow.window.isVisible || glow.window.level.rawValue != level || (bar.fullScreen && bar.covers) {
            glow.window.level = NSWindow.Level(rawValue: level)
            glow.window.orderFrontRegardless()
        }
        if !(options.rings && !bar.fullScreen) { rings.window.orderOut(nil) } else if !rings.window.isVisible { rings.window.orderFrontRegardless() }
        rings.show(usage, light: light)
    }

    // ---------- the menu bar icon ----------
    private func menu() {
        let menu = NSMenu()
        for (title, key, on) in [("Rings", "rings", options.rings), ("Glow", "glow", options.glow),
                                 ("Glow in full screen", "fullScreen", options.fullScreen)] {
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
        print("full screen: \(MenuBar.look(top, glow.window)), rings shown \(rings.window.isVisible), glow shown \(glow.window.isVisible) at level \(glow.window.level.rawValue)")
        print("load: cpu \(Int(load.cpu)), gpu \(Int(load.gpu)), memory \(Int(load.memory)), pressure \(load.pressure)")
        func text(_ u: Usage?) -> String { u.map { "session \($0.session?.percent ?? -1), week \($0.week?.percent ?? -1)" } ?? "none" }
        print("claude: \(text(usage.claude)) | antigravity: \(text(usage.antigravity)) | fresh \(usage.fresh)")
        fflush(stdout)
        NSApp.terminate(nil)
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
