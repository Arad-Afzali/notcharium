import Foundation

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

// a glide costs as many pictures as it needs
func look(_ cpu: Double) -> Glow.Look { Glow.Look(Load(cpu: cpu, gpu: 10, memory: 50)) }
check("a small change takes few pictures, a big one or a new colour all", look(20).frames(to: look(22)) == 10 && look(20).frames(to: look(60)) == 33
    && look(69).frames(to: look(71)) == 33 && look(20).frames(to: look(30)) == 25)

// what is chosen in Settings
let name = "terrarium-notch-tests", store = UserDefaults(suiteName: name)!
store.removePersistentDomain(forName: name)
let first = Options(store)
check("at first everything is on, at normal strength", first.rings && first.claudeRing && first.antigravityRing && first.glow && first.cpu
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
check("strength and wait are kept", Options(store).strength == .strong && Options(store).wait == .long)
store.set("nonsense", forKey: "strength")
check("an unknown strength is the normal one", Options(store).strength == .normal)
store.removePersistentDomain(forName: name)
check("the strongest colour stays within what can be drawn", Options.Strength.strong.factor * Glow.strength(at: 0, percent: 100) <= 1)
check("the panel is as wide as its widgets", [1, 2, 3].map { Panel.size($0).width } == [336, 654, 972])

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

print(failed == 0 ? "all passed" : "\(failed) failed")
exit(failed == 0 ? 0 : 1)
