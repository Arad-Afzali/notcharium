import Foundation

/// One usage window: how much is used, in percent, and when it starts again.
struct Window: Equatable {
    var percent: Double, resets: Double?

    /// Once a window has reset it starts again from zero.
    init?(_ json: Any?, now: Double) {
        guard let json = json as? [String: Any], let percent = (json["pct"] as? NSNumber)?.doubleValue else { return nil }
        resets = (json["resets"] as? NSNumber)?.doubleValue
        let over = resets.map { $0 < now } ?? false
        self.percent = over ? 0 : min(100, max(0, percent))
        if over { resets = nil }
    }
}

enum Mood { case green, amber, red }

struct Usage: Equatable {
    var session: Window?, week: Window?

    init?(_ json: Any?, now: Double) {
        guard let json = json as? [String: Any] else { return nil }
        session = Window(json["five_hour"], now: now)
        week = Window(json["seven_day"], now: now)
        if session == nil && week == nil { return nil }
    }

    /// The widgets' own limits: as below, but red only when all of it is used.
    func widgetMood(now: Double) -> Mood { mood(now: now, red: 100) }

    /// The phone page's colours: red from 95%, amber when more is used than an even pace would.
    func mood(now: Double, red: Double = 95) -> Mood {
        guard let session else { return .green }
        if session.percent >= red { return .red }
        guard let resets = session.resets else { return session.percent >= 80 ? .amber : .green }
        let even = min(100, max(0, 100 * (1 - (resets - now) / (5 * 3600))))
        return session.percent > even + 5 ? .amber : .green
    }
}

/// What Agent Terrarium last saved on this Mac. The app only reads the file, and takes
/// nothing from it but the usages and the Mac's own state: no chats, no calendar, no place.
struct Terrarium: Equatable {
    var claude: Usage?, antigravity: Usage?
    var fresh = false   // false once Terrarium has stopped saving

    static let file = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".agent-terrarium/state.json")
    static let quiet = 60.0   // it saves at least every 15 seconds while it runs

    init() {}
    init(_ data: Data, now: Double) {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        claude = Usage(json["usage"], now: now)
        antigravity = Usage(json["antigravity"], now: now)
        fresh = now - ((json["updated"] as? NSNumber)?.doubleValue ?? 0) < Terrarium.quiet
    }
    static func read() -> Terrarium {
        guard let data = try? Data(contentsOf: file) else { return Terrarium() }
        return Terrarium(data, now: Date().timeIntervalSince1970)
    }

    // ---------- for the panel ----------
    static let settings = file.deletingLastPathComponent().appendingPathComponent("config.json")

    /// What the three widgets show, in the form the web page expects. CPU, GPU and memory are
    /// the app's own reads, so the panel and the bar always agree.
    static func panel(_ data: Data?, settings: Data?, load: Load?, now: Double) -> [String: Any] {
        func object(_ data: Data?) -> [String: Any] {
            data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
        }
        func usage(_ json: Any?) -> [String: Any]? {
            guard var usage = json as? [String: Any] else { return nil }
            for name in ["five_hour", "seven_day"] {
                if let window = usage[name] as? [String: Any], let resets = (window["resets"] as? NSNumber)?.doubleValue, resets < now {
                    usage[name] = ["pct": 0]
                }
            }
            return usage
        }
        let saved = object(data)
        var state: [String: Any] = ["updated": saved["updated"] ?? 0]
        state["usage"] = usage(saved["usage"])
        state["antigravity"] = usage(saved["antigravity"])
        state["history"] = saved["history"]
        state["workdays"] = object(settings)["workdays"]
        var mac = saved["mac"] as? [String: Any] ?? [:]
        if now - ((mac["t"] as? NSNumber)?.doubleValue ?? 0) > quiet { mac = [:] }
        if let load {
            mac["cpu"] = load.cpu.rounded()
            mac["gpu"] = load.gpu.rounded()
            mac["mem"] = load.memory.rounded()
            mac["squeeze"] = load.pressure
            mac["t"] = now
        }
        state["mac"] = mac.isEmpty ? nil : mac
        return state
    }
    static func readPanel(_ load: Load?) -> [String: Any] {
        panel(try? Data(contentsOf: file), settings: try? Data(contentsOf: settings), load: load, now: Date().timeIntervalSince1970)
    }
}
