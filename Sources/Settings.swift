import ServiceManagement
import SwiftUI

/// What can be chosen in the menu and in Settings. macOS keeps it between starts.
struct Options: Equatable {
    /// How the AI usage is shown beside the notch: one or the other.
    enum Style: String, CaseIterable { case rings = "Rings", corner = "Corner glow" }
    enum Strength: String, CaseIterable {
        case soft = "Soft", normal = "Normal", strong = "Strong"
        var factor: Double { self == .soft ? 0.6 : self == .normal ? 1 : 1.4 }
    }
    /// How far the fans' waves go to each side and down, where the notch is 38 high. The menu bar
    /// is hardly higher than that, so the two large ones fade out towards its lower end.
    enum Waves: String, CaseIterable {
        case small = "Small", medium = "Medium", large = "Large", huge = "Huge"
        var wide: Double { self == .small ? 74 : self == .medium ? 104 : self == .large ? 150 : 210 }
        var high: Double { self == .small ? 37 : self == .medium ? 50 : self == .large ? 74 : 104 }
        var fades: Bool { self == .large || self == .huge }
    }
    /// From which temperature the warm glow is there. Its colours stay the same: gold is always 55 degrees, red 100.
    enum From: String, CaseIterable {
        case warm = "55 °C", warmer = "65 °C", hot = "75 °C", hotter = "85 °C"
        var degrees: Double { self == .warm ? 55 : self == .warmer ? 65 : self == .hot ? 75 : 85 }
    }
    enum Wait: String, CaseIterable {
        case none = "Right away", short = "After a moment", long = "After a second"
        var seconds: Double { self == .none ? 0.12 : self == .short ? 0.45 : 1 }
    }

    var icon: Bool
    var usage, claude, antigravity: Bool, style: Style
    var rings: Bool { usage && style == .rings }
    var corner: Bool { usage && style == .corner }
    var glow, cpu, gpu, memory: Bool, strength: Strength
    var fans, heat: Bool, from: From, waves: Waves
    var panel: Bool, widgets: [String], wait: Wait   // the widgets by their names in the page

    /// Up to 0.2 the app had another name inside, and macOS kept the choices under that.
    static func bring(from old: String = "com.agentterrarium.notch", to store: UserDefaults = .standard) {
        let kept = store.persistentDomain(forName: old) ?? [:]
        for key in switches + ["style", "strength", "from", "waves", "wait"] where store.object(forKey: key) == nil {
            if let value = kept[key] { store.set(value, forKey: key) }
        }
    }

    static let switches = ["icon", "rings", "claudeRing", "antigravityRing", "glow", "cpu", "gpu", "memory", "fans", "heat",
                           "panel", "claudeWidget", "macWidget", "antigravityWidget"]

    init(_ store: UserDefaults = .standard) {
        // a switch never touched is on. (Registering that as a default would announce a change
        // each time, and the app reads this again at every change.)
        func on(_ key: String) -> Bool { store.object(forKey: key) == nil || store.bool(forKey: key) }
        icon = on("icon")
        usage = on("rings")   // the names are from when there were only rings
        claude = on("claudeRing")
        antigravity = on("antigravityRing")
        style = Style(rawValue: store.string(forKey: "style") ?? "") ?? .rings
        glow = on("glow")
        cpu = on("cpu")
        gpu = on("gpu")
        memory = on("memory")
        fans = on("fans")
        heat = on("heat")
        from = From(rawValue: store.string(forKey: "from") ?? "") ?? .warm
        waves = Waves(rawValue: store.string(forKey: "waves") ?? "") ?? .medium
        strength = Strength(rawValue: store.string(forKey: "strength") ?? "") ?? .normal
        panel = on("panel")
        widgets = ["claude", "mac", "antigravity"].filter { on($0 + "Widget") }
        wait = Wait(rawValue: store.string(forKey: "wait") ?? "") ?? .none
    }
}

/// Starting with the Mac, through macOS's own list of login items.
enum Login {
    static var on: Bool { SMAppService.mainApp.status == .enabled }
    static var blocked: Bool { SMAppService.mainApp.status == .requiresApproval }
    /// False when macOS refuses.
    @discardableResult static func set(_ on: Bool) -> Bool {
        do { on ? try SMAppService.mainApp.register() : try SMAppService.mainApp.unregister() }
        catch { NSLog("start at login: %@", "\(error)") }
        return on ? Login.on || blocked : !Login.on
    }
}

struct SettingsView: View {
    static let tryFans = Notification.Name("tryFans")
    private static let controller = Fans(), hasFans = controller.count > 0, canFeel = controller.canFeel
    var high = SettingsView.room
    @State private var login = Login.on
    @State private var blocked = Login.blocked
    @State private var refused = false
    @AppStorage("icon") private var icon = true
    @AppStorage("rings") private var usage = true
    @AppStorage("claudeRing") private var claude = true
    @AppStorage("antigravityRing") private var antigravity = true
    @AppStorage("style") private var style = Options.Style.rings
    @AppStorage("glow") private var glow = true
    @AppStorage("cpu") private var cpu = true
    @AppStorage("gpu") private var gpu = true
    @AppStorage("memory") private var memory = true
    @AppStorage("fans") private var fans = true
    @AppStorage("heat") private var heat = true
    @AppStorage("from") private var from = Options.From.warm
    @AppStorage("waves") private var waves = Options.Waves.medium
    @AppStorage("strength") private var strength = Options.Strength.normal
    @AppStorage("panel") private var panel = true
    @AppStorage("claudeWidget") private var claudeWidget = true
    @AppStorage("macWidget") private var macWidget = true
    @AppStorage("antigravityWidget") private var antigravityWidget = true
    @AppStorage("wait") private var wait = Options.Wait.none

    var body: some View {
        Form {
            Section {
                Toggle("Start at login", isOn: Binding(get: { login }, set: { refused = !Login.set($0); look() }))
                if blocked {
                    HStack {
                        Text("macOS is waiting for your OK in Login Items.").foregroundStyle(.secondary)
                        Spacer()
                        Button("Open") { SMAppService.openSystemSettingsLoginItems() }
                    }
                }
                if refused {
                    Text("macOS did not allow this. Move Notcharium to the Applications folder, open it from there, and try again.").foregroundStyle(.secondary)
                }
                Toggle("Show the icon in the menu bar", isOn: $icon)
            } footer: {
                if !icon {
                    Text((panel ? "To come back here, click the gear in the widgets, or open" : "To come back here, open") + " Notcharium again.")
                        .foregroundStyle(.secondary)
                }
            }
            Section {
                Toggle("Show the colour", isOn: $glow)
                Group {
                    Toggle("CPU, from the left", isOn: $cpu)
                    Toggle("GPU, from the right", isOn: $gpu)
                    Toggle("Memory, from the notch", isOn: $memory)
                }.disabled(!glow)
                Picker("Strength", selection: $strength) { ForEach(Options.Strength.allCases, id: \.self) { Text($0.rawValue) } }
                    .pickerStyle(.segmented)
                    .disabled(!glow && !seen)
            } header: { Text("Colour along the menu bar") } footer: {
                if SettingsView.hasFans || SettingsView.canFeel { Text("The strength counts for the fans and the warmth too.").foregroundStyle(.secondary) }
            }
            Section {
                Toggle("Soft waves while a fan is on", isOn: $fans).disabled(!SettingsView.hasFans)
                Toggle("Warm glow when the chip is warm", isOn: $heat).disabled(!SettingsView.canFeel)
                Picker("Glow from", selection: $from) { ForEach(Options.From.allCases, id: \.self) { Text($0.rawValue) } }
                    .pickerStyle(.segmented)
                    .disabled(!heat || !SettingsView.canFeel)
                Picker("Size", selection: $waves) { ForEach(Options.Waves.allCases, id: \.self) { Text($0.rawValue) } }
                    .pickerStyle(.segmented)
                    .disabled(!seen)
                    .onChange(of: waves) { tryIt() }   // so the new size can be seen while the Mac is cool
                HStack { Spacer(); Button("Try it", action: tryIt).disabled(!seen) }
            } header: { Text("Fans and temperature") } footer: {
                Text(SettingsView.hasFans ? "Gold is 55 °C, red is 100 °C. A faster fan sends more waves, and they carry the warmth away."
                                          : "This Mac has no fans. Gold is 55 °C, red is 100 °C.").foregroundStyle(.secondary)
            }
            Section {
                Toggle("Show the usage", isOn: $usage)
                Group {
                    Picker("Shown as", selection: $style) { ForEach(Options.Style.allCases, id: \.self) { Text($0.rawValue) } }
                        .pickerStyle(.segmented)
                    Toggle("Claude, on the left", isOn: $claude)
                    Toggle("Antigravity, on the right", isOn: $antigravity)
                }.disabled(!usage)
            } header: { Text("AI usage beside the notch") } footer: {
                Text(style == .rings ? "The week outside, the 5-hour limit inside." : "The 5-hour limit only.").foregroundStyle(.secondary)
            }
            Section("Widgets when you hover") {
                Toggle("Open the widgets", isOn: $panel)
                Group {
                    Toggle("Claude", isOn: $claudeWidget)
                    Toggle("Mac", isOn: $macWidget)
                    Toggle("Antigravity", isOn: $antigravityWidget)
                    Picker("Open", selection: $wait) { ForEach(Options.Wait.allCases, id: \.self) { Text($0.rawValue) } }
                }.disabled(!panel)
            }
            Section {
                HStack { Spacer(); Button("Quit Notcharium") { NSApp.terminate(nil) } }
            }
        }
        .formStyle(.grouped)
        .controlSize(.small)
        .frame(width: 400, height: high)   // it scrolls where the screen is too low for all of it
        .fixedSize()
        // it can also be changed in System Settings
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in look() }
    }
    /// Nothing where all of it fits.
    private static var room: CGFloat? {
        let high = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame.height ?? 0
        return high < 1060 ? max(400, high - 60) : nil
    }
    /// Whether anything is to be seen where the fans are.
    private var seen: Bool { fans && SettingsView.hasFans || heat && SettingsView.canFeel }
    private func tryIt() { NotificationCenter.default.post(name: SettingsView.tryFans, object: nil) }
    private func look() { login = Login.on; blocked = Login.blocked }
}

/// The one ordinary window of this app.
final class SettingsWindow {
    private lazy var window: NSWindow = {
        let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView().toggleStyle(.switch)))
        window.title = "Notcharium"
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]   // where the user is now
        window.center()
        return window
    }()
    var isOpen: Bool { window.isVisible }

    func show() {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
    func close() { window.close() }
}
