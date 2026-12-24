import AppKit

var failed = 0
func check(_ name: String, _ ok: Bool) { print(ok ? "ok    " : "FAILED", name); if !ok { failed += 1 } }
let now = 1_000_000.0
func saved(_ json: String) -> Terrarium { Terrarium(Data(json.utf8), now: now) }

// usage
let day = saved(#"{"updated": 999990, "usage": {"five_hour": {"pct": 42, "resets": 1009000}, "seven_day": {"pct": 31.5, "resets": 1300000}}, "antigravity": null, "sessions": {"x": {"title": "private"}}}"#)
check("reads the session and the week", day.claude?.session?.percent == 42 && day.claude?.week?.percent == 31.5)
check("no Antigravity gives no usage", day.antigravity == nil)
check("a new file is fresh", day.fresh)
check("an old file is not", !saved(#"{"updated": 999900, "usage": {}}"#).fresh)
check("a broken file gives nothing", saved("{ not json") == Terrarium())
check("a window that has reset starts from zero",
      saved(#"{"updated": 999990, "usage": {"five_hour": {"pct": 90, "resets": 999000}}}"#).claude?.session?.percent == 0)
check("a strange number is kept inside 0 to 100",
      saved(#"{"usage": {"five_hour": {"pct": 140}}}"#).claude?.session?.percent == 100)

// the session ring's colour; 9000 seconds left of 18000 is an even pace of 50
func mood(_ percent: Double, _ resets: String = "1009000") -> Mood? {
    saved(#"{"usage": {"five_hour": {"pct": \#(percent), "resets": \#(resets)}}}"#).claude?.mood(now: now)
}
check("green up to 5 over the pace", mood(55) == .green)
check("amber above that", mood(56) == .amber)
check("red from 95", mood(95) == .red)
func widget(_ percent: Double, _ resets: String = "1009000") -> Mood? {
    saved(#"{"usage": {"five_hour": {"pct": \#(percent), "resets": \#(resets)}}}"#).claude?.widgetMood(now: now)
}
check("the corner glow follows the widget: red only at 100", widget(55) == .green && widget(56) == .amber && widget(99) == .amber && widget(100) == .red
    && widget(79, "null") == .green && widget(80, "null") == .amber)
check("without a reset time, amber from 80", mood(79, "null") == .green && mood(80, "null") == .amber)

// what the panel's page gets
let file = Data(#"{"updated": 999990, "usage": {"five_hour": {"pct": 42, "resets": 999000}, "seven_day": {"pct": 31, "resets": 1300000}}, "history": [[1, 2, 3]], "mac": {"cpu": 1, "heat": 2, "fans": [[2300, 6800]], "t": 999990}, "sessions": {"x": {"title": "private"}}, "calendar": [1], "weather": {"place": "x"}, "recent": [1], "days": {}}"#.utf8)
let page = Terrarium.panel(file, settings: Data(#"{"workdays": [1, 2], "weather": {"lat": 1}}"#.utf8), load: Load(cpu: 20.4, gpu: 5, memory: 50), now: now)
check("the page gets nothing private", Set(page.keys) == ["updated", "usage", "history", "mac", "workdays"])
check("a window that has reset is zero there too", ((page["usage"] as? [String: Any])?["five_hour"] as? [String: Any])?["pct"] as? Int == 0)
let mac = page["mac"] as? [String: Any]
check("the Mac's load is the app's own, its heat and fans are the saved ones", mac?["cpu"] as? Double == 20 && mac?["heat"] as? Int == 2 && mac?["fans"] != nil)
let old = Terrarium.panel(file, settings: nil, load: Load(cpu: 20, gpu: 5, memory: 50), now: now + 100)["mac"] as? [String: Any]
check("an old heat is left out", old?["heat"] == nil && old?["cpu"] as? Double == 20)
check("without any file the page still gets the load", Set(Terrarium.panel(nil, settings: nil, load: Load(), now: now).keys) == ["updated", "mac"])

// the colour's fade downwards
let down = (0...100).map { Glow.fade(at: Double($0) / 100) }, steps = zip(down, down.dropFirst()).map { $0 - $1 }
check("the fade starts full and arrives at nothing", down[0] == 1 && down[100] == 0)
check("it only gets softer, and slows down evenly, without a kink", steps.allSatisfy { $0 >= 0 } && zip(steps, steps.dropFirst()).allSatisfy { $0 >= $1 && $0 - $1 < 0.001 })

// the corner glow
let along = stride(from: -5.0, through: 90, by: 0.5)
check("nothing used, no corner glow", along.allSatisfy { Corner.share($0, percent: 0) == 0 })
check("more use only makes it longer", zip([1.0, 20, 50, 80], [20.0, 50, 80, 100]).allSatisfy { less, more in along.allSatisfy { Corner.share($0, percent: less) <= Corner.share($0, percent: more) } })
check("it goes round the corner without a jump", abs(Corner.line(2, 12.001).along - Corner.line(2, 11.999).along) < 0.01 && abs(Corner.line(11.001, 3).along - Corner.line(10.999, 3).along) < 0.01)
check("it is gone at the edges of its window", Corner.share(Corner.line(Corner.reach, 3).along, percent: 100) == 0 && Corner.share(Corner.line(2, 38).along, percent: 100) == 0)
check("its line starts where the notch's rounded corner ends", Corner.share(Corner.line(2, 27).along, percent: 100, glow: false) == 0 && Corner.share(Corner.line(2, 24).along, percent: 100, glow: false) > 0.5)
let below = stride(from: 27.0, through: 38, by: 0.5).map { Corner.share(Corner.line(2, $0).along, percent: 100) }
check("its glow fades out below that", below[0] > 0.5 && below.last! < 0.01 && zip(below, below.dropFirst()).allSatisfy { $0 >= $1 && $0 - $1 < 0.1 })

// the fans and their waves
let parts = (0...200).map { Double($0) / 200 }
check("the fan controller's numbers are read right", Fans.number(type: "flt ", [0x00, 0xA0, 0x11, 0x45]) == 2330 && Fans.number(type: "fpe2", [0x1C, 0x20, 0, 0]) == 1800
    && Fans.number(type: "ui8 ", [2, 0, 0, 0]) == 2 && Fans.number(type: "what", [1, 2, 3, 4]) == nil && Fans.number(type: "flt ", [0, 0, 0xC0, 0x7F]) == nil)
check("a wave only grows, and is gone at both ends of its way", zip(parts, parts.dropFirst()).allSatisfy { Ripples.wave(at: $0).size < Ripples.wave(at: $1).size }
    && Ripples.wave(at: 0).strength == 0 && Ripples.wave(at: 1).strength == 0 && abs(Ripples.wave(at: 1).size - 1) < 0.001)
check("its picture has no edge", Ripples.disc(1) == 0 && Ripples.source(1) == 0 && zip(parts, parts.dropFirst()).allSatisfy { abs(Ripples.disc($0) - Ripples.disc($1)) < 0.03 })
check("a faster fan sends them more quickly", Ripples.pace(1) > 2 * Ripples.pace(0.1))
let ripples = Ripples()
ripples.place(Top(frame: CGRect(x: 0, y: 0, width: 1800, height: 1169), bar: 39, notch: 790...1010, depth: 38))
ripples.show([0, 0], light: false)
check("nothing moves while the fans are off", !ripples.moving)
ripples.show([0.4, 0], light: false)
check("they move while one is on", ripples.moving || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || ProcessInfo.processInfo.isLowPowerModeEnabled)
ripples.show([0, 0], light: false)
RunLoop.main.run(until: Date() + 1.6)
check("and nothing is left moving once it stops", !ripples.moving)

func strong(_ s: Options.Strength) -> Double { Ripples.opacity(at: 0.3, heat: 0, s, light: false).cold }
check("the strength counts for the waves too, and stays within what can be drawn", strong(.soft) < strong(.normal) && strong(.normal) < strong(.strong)
    && parts.allSatisfy { u in [0.0, 60, 100].allSatisfy { Ripples.opacity(at: u, heat: $0, .strong, light: true).cold <= 1 && Ripples.opacity(at: u, heat: $0, .strong, light: true).warm <= 1 } })
ripples.show([0, 0], heat: 80, light: false, strength: .soft)
let soft = ripples.glowing
ripples.show([0, 0], heat: 80, light: false, strength: .strong)
check("a new strength is seen at once", ripples.glowing > soft && soft > 0)

// the warmth
check("a temperature is the hotter part's average, without sensors that sleep", Fans.temperature([("Tp01", 60), ("Tp02", 70), ("Tp03", 5), ("Tg01", 90), ("Tg02", 80), ("Te01", 0)]) == 85
    && Fans.temperature([("Tp01", 3)]) == nil && Fans.temperature([]) == nil && Fans.number(type: "ui32", [0, 0, 9, 125]) == 2429)
check("a cool chip shows nothing, a warmer one always more", Ripples.glow(heat: 0, .normal, light: false) == 0 && Ripples.glow(heat: 55, .strong, light: true) == 0
    && stride(from: 56.0, to: 100, by: 1).allSatisfy { Ripples.glow(heat: $0, .normal, light: false) < Ripples.glow(heat: $0 + 1, .normal, light: false) }
    && parts.allSatisfy { Ripples.opacity(at: $0, heat: 50, .normal, light: false).warm == 0 })
check("it begins where it was chosen to, and the waves with it", Options.From.allCases.allSatisfy { from in
    Ripples.glow(heat: from.degrees, from: from, .strong, light: true) == 0 && Ripples.glow(heat: from.degrees + 2, from: from, .normal, light: false) > 0
        && parts.allSatisfy { Ripples.opacity(at: $0, heat: from.degrees, from: from, .normal, light: false).warm == 0 }
        && Ripples.glow(heat: 95, from: from, .normal, light: false) == Ripples.glow(heat: 95, .normal, light: false)
        && from.rawValue == "\(Int(from.degrees)) °C" })
ripples.show([0, 0], heat: 70, from: .warm, light: false)
let early = ripples.glowing
ripples.show([0, 0], heat: 70, from: .hot, light: false)
check("choosing another beginning is seen at once", early > 0 && ripples.glowing == 0)
check("the waves leave warm and arrive ice blue", [60.0, 75, 90, 105].allSatisfy { heat in
    let early = Ripples.opacity(at: 0.06, heat: heat, .normal, light: false), late = Ripples.opacity(at: 0.8, heat: heat, .normal, light: false)
    return early.warm > early.cold && late.warm < 0.15 * late.cold + 0.001 })
check("the colour goes from gold to red", Ripples.tone(55, light: false)[1] > Ripples.tone(75, light: false)[1] && Ripples.tone(75, light: false)[1] > Ripples.tone(100, light: false)[1]
    && Ripples.tone(20, light: false) == Ripples.tone(55, light: false) && Ripples.tone(130, light: false).allSatisfy { $0 >= 0 && $0 <= 1 })
check("its picture has no edge", Ripples.warm(1) == 0 && zip(parts, parts.dropFirst()).allSatisfy { abs(Ripples.warm($0) - Ripples.warm($1)) < 0.03 })
check("warmth alone moves nothing", !ripples.moving)
ripples.show([0.4, 0.4], heat: 90, light: false)
check("the glow and all waves have one and the same middle", ripples.middles == [[440], [1360]])
ripples.show([0.4, 0.4], light: false)
check("without the temperature the glow is gone", ripples.glowing == 0)
ripples.show([0, 0], light: false)

// a glide costs as many pictures as it needs
func look(_ cpu: Double) -> Glow.Look { Glow.Look(Load(cpu: cpu, gpu: 10, memory: 50)) }
check("a small change takes few pictures, a big one or a new colour all", look(20).frames(to: look(22)) == 10 && look(20).frames(to: look(60)) == 33
    && look(69).frames(to: look(71)) == 33 && look(20).frames(to: look(30)) == 25)

// what is chosen in Settings
let name = "terrarium-notch-tests", store = UserDefaults(suiteName: name)!
store.removePersistentDomain(forName: name)
let first = Options(store)
check("at first everything is on, at normal strength", first.icon && first.rings && first.claude && first.antigravity && first.glow && first.cpu
    && first.gpu && first.memory && first.panel && first.widgets == ["claude", "mac", "antigravity"] && first.strength == .normal && first.wait == .none)
var announced = 0
let ear = NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: nil) { _ in announced += 1 }
_ = Options(store)
check("reading the choices does not announce a change", announced == 0)
NotificationCenter.default.removeObserver(ear)
for key in Options.switches {
    store.set(false, forKey: key)
    check("switching off \(key) is noticed", Options(store) != first)
    store.removeObject(forKey: key)
}
store.set("Strong", forKey: "strength")
store.set("After a second", forKey: "wait")
store.set("Huge", forKey: "waves")
store.set("75 °C", forKey: "from")
check("where the glow begins is kept, and is 55 degrees at first", Options(store).from == .hot && first.from == .warm)
check("the waves' size is kept, and is medium at first", Options(store).waves == .huge && first.waves == .medium)
check("strength and wait are kept", Options(store).strength == .strong && Options(store).wait == .long)
check("the rings are shown until something else is chosen", first.rings && !first.corner)
store.set("Corner glow", forKey: "style")
check("the corner glow takes the rings' place, never both", Options(store).corner && !Options(store).rings)
store.set(false, forKey: "rings")
check("switched off, neither is shown", !Options(store).corner && !Options(store).rings)
store.removeObject(forKey: "rings")
store.set("nonsense", forKey: "strength")
check("an unknown strength is the normal one", Options(store).strength == .normal)
store.removePersistentDomain(forName: name)
let before = name + "-old"
UserDefaults.standard.setPersistentDomain(["gpu": false, "style": "Corner glow", "wait": "After a second"], forName: before)
store.set("Right away", forKey: "wait")
Options.bring(from: before, to: store)
check("the choices of an older version come along, newer ones stay", !Options(store).gpu && Options(store).corner && Options(store).wait == .none)
UserDefaults.standard.removePersistentDomain(forName: before)
store.removePersistentDomain(forName: name)
check("the strongest colour stays within what can be drawn", Options.Strength.strong.factor * Glow.strength(at: 0, percent: 100) <= 1)

// every MacBook with a notch. The notch's size on the others is worked out from the 14-inch one
// (220 x 38 points at 1800 wide); the app itself always asks macOS.
func mac(_ width: CGFloat, _ height: CGFloat, _ notch: CGFloat, _ depth: CGFloat) -> Top {
    Top(frame: CGRect(x: 0, y: 0, width: width, height: height), bar: depth + 1, notch: (width - notch) / 2...(width + notch) / 2, depth: depth)
}
let macs = [("13-inch", mac(1470, 956, 185, 32)), ("13-inch, larger text", mac(1280, 832, 160, 28)), ("13-inch, largest text", mac(1024, 665, 128, 22)),
            ("14-inch", mac(1512, 982, 185, 32)), ("14-inch, more space", mac(1800, 1169, 220, 38)),
            ("15-inch", mac(1710, 1107, 190, 32)), ("15-inch, more space", mac(1920, 1243, 214, 36)),
            ("16-inch", mac(1728, 1117, 185, 32)), ("16-inch, more space", mac(2056, 1329, 220, 38))]
for (name, top) in macs {
    let rings = top.beside(), ring = 28 * top.scale
    check("\(name): the rings fit beside the notch and in the menu bar", ring <= top.depth && rings.minY >= top.frame.maxY - top.bar
        && abs(rings.midX - top.frame.midX) < 1)
    let point = Ripples.points(top)
    // where the eye still sees each light when it is full, a fifth being about the least; the colours
    // move that middle by another two or three points, since red looks darker than blue
    let quarter = top.frame.width / 4, room = top.notch.lowerBound - quarter
    let seen = CGFloat((0...1000).map { Double($0) / 1000 }.last { Glow.strength(at: $0, percent: 100) > 0.2 }!)
    let middle = (quarter * seen + top.notch.lowerBound - room * seen) / 2
    check("\(name): the points are in the middle of the gap one sees, the same on both sides", abs(point[0] - middle) < 4
        && point[0] + point[1] == top.frame.width)
    for size in Options.Waves.allCases {
        let far = size.wide * top.scale
        let cut = parts.map { u in Ripples.disc(top.bar / (size.high * top.scale * Ripples.wave(at: u).size)) * Ripples.wave(at: u).strength * 0.6 }.max()!
        check("\(name): the fans' waves, \(size.rawValue), dissolve inside the menu bar, clear of the notch", (size.fades || cut < 0.025) && point[0] - far > 0
            && point[0] + far < top.notch.lowerBound && point[1] - far > top.notch.upperBound)
    }
    for widgets in 1...3 {
        let panel = Panel.Layout(top, widgets: widgets)
        check("\(name): the panel with \(widgets) fits, below the notch", panel.size.width <= top.frame.width - 20 && panel.size.height < top.frame.height / 2
            && panel.gear.minX > (panel.size.width + top.notch.upperBound - top.notch.lowerBound) / 2 && panel.gear.minY >= panel.page.maxY && panel.gear.maxY <= panel.size.height
            && panel.size.height - panel.page.maxY > top.depth && panel.size.width > top.notch.upperBound - top.notch.lowerBound)
    }
}
check("on the screen it was drawn for nothing changed", Panel.Layout(macs[4].1, widgets: 3).size == CGSize(width: 972, height: 366)
    && macs[4].1.beside() == CGRect(x: 754, y: 1131, width: 292, height: 38))

// load
let mean = Load.average([Load(cpu: 10, gpu: 0, memory: 40), Load(cpu: 20, gpu: 30, memory: 40), Load(cpu: 60, gpu: 0, memory: 43, pressure: 1)])
check("averages the reads and keeps the newest pressure", mean == Load(cpu: 30, gpu: 10, memory: 41, pressure: 1))
check("a change under one point is not redrawn", !mean.differs(from: Load(cpu: 30.9, gpu: 10, memory: 41, pressure: 1)))
check("a pressure change is", mean.differs(from: Load(cpu: 30, gpu: 10, memory: 41, pressure: 0)))
check("colour limits", Tone.cpu(69) == Tone.green && Tone.cpu(70) == Tone.amber && Tone.cpu(85) == Tone.red
      && Tone.gpu(74) == Tone.purple && Tone.gpu(75) == Tone.amber && Tone.gpu(90) == Tone.red && Tone.memory(0) == Tone.blue)
for percent in [0.0, 3, 10, 25, 70, 100] {
    let line = (0...1000).map { Glow.strength(at: Double($0) / 1000, percent: percent) }
    let end = line.lastIndex { $0 > 0 }.map { Double($0) / 10 } ?? 0
    check("the colour ends at \(Int(percent))% and only gets softer", abs(end - percent) <= 0.2 && zip(line, line.dropFirst()).allSatisfy { $0 >= $1 })
}
let meter = Meter()
check("the first read gives no load", meter.read() == nil)
Thread.sleep(forTimeInterval: 1)
let real = meter.read()
check("this Mac's load is inside 0 to 100", real.map { [$0.cpu, $0.gpu, $0.memory].allSatisfy { (0...100).contains($0) } && $0.memory > 0 } ?? false)

// the page draws every state without an error
let panel = Panel()
panel.place(macs[4].1, widgets: 3)
var pressed = 0
panel.gear.press = { pressed += 1 }
panel.gear.performClick(nil)
check("the gear answers a click, also while another app is in front", pressed == 1 && panel.gear.acceptsFirstMouse(for: nil))
func usage(_ session: Double, _ week: Double, left: Double, at: Double) -> [String: Any] {
    ["five_hour": ["pct": session, "resets": at + left], "seven_day": ["pct": week, "resets": at + 86400], "t": at]
}
let clock = Date().timeIntervalSince1970, all = ["claude", "mac", "antigravity"]
let states: [(String, [String: Any])] = [
    ("nothing yet", ["updated": 0]),
    ("calm", ["updated": clock, "usage": usage(10, 20, left: 9000, at: clock), "antigravity": usage(0, 0, left: 9000, at: clock),
              "mac": ["cpu": 5, "gpu": 3, "mem": 40, "squeeze": 0, "heat": 0, "fans": [[0, 6800], [0, 6800]], "swap": 0, "t": clock]]),
    ("busy, fans turning", ["updated": clock, "usage": usage(97, 80, left: 9000, at: clock), "history": (0..<20).map { [clock - 60 * Double(20 - $0), 60 + 2 * Double($0), 80] },
              "workdays": [1, 2, 3, 4, 5], "antigravity": usage(60, 90, left: 100, at: clock),
              "mac": ["cpu": 97, "gpu": 95, "mem": 92, "squeeze": 2, "heat": 3, "fans": [[5200, 6800], [5300, 6800]], "swap": 7.5, "t": clock]]),
    ("one fan, no heat", ["updated": clock, "mac": ["cpu": 50, "gpu": 80, "mem": 70, "squeeze": 1, "fans": [[2300, 6800]], "t": clock]]),
    ("old numbers", ["updated": clock - 4000, "usage": usage(30, 30, left: 9000, at: clock - 4000), "mac": ["cpu": 20, "mem": 50, "t": clock - 4000]])]
for (name, state) in states {
    let image = panel.still(state.merging(["show": all]) { $1 }) { time, done in
        let end = Date() + time
        while !done() && Date() < end { RunLoop.main.run(until: Date() + 0.02) }
    }
    check("the widgets draw: \(name)" + (panel.failed.map { " (" + $0 + ")" } ?? ""), panel.failed == nil && image.size.width > 0)
}

print(failed == 0 ? "all passed" : "\(failed) failed")
exit(failed == 0 ? 0 : 1)
