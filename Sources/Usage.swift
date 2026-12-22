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

    /// The phone page's colours: red from 95%, amber when more is used than an even pace would.
    func mood(now: Double) -> Mood {
        guard let session else { return .green }
        if session.percent >= 95 { return .red }
        guard let resets = session.resets else { return session.percent >= 80 ? .amber : .green }
        let even = min(100, max(0, 100 * (1 - (resets - now) / (5 * 3600))))
        return session.percent > even + 5 ? .amber : .green
    }
}

/// What Agent Terrarium last saved on this Mac. The app only reads the file, and takes
/// nothing from it but the two usages: no chats, no calendar, no place.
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
}
