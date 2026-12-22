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
