import AppKit
import IOKit

/// The fans and the chip's temperature, read from the Mac's own controller (AppleSMC). It only
/// asks; it never writes.
final class Fans {
    private var connection: io_connect_t = 0
    private var fans: [(key: String, top: Double)] = [], sensors: [String] = []

    init() {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return }
        defer { IOObjectRelease(service) }
        guard IOServiceOpen(service, mach_task_self_, 0, &connection) == KERN_SUCCESS else { connection = 0; return }
        fans = (0..<min(2, Int(number("FNum") ?? 0))).compactMap { i in
            number("F\(i)Mx").flatMap { $0 > 0 ? ("F\(i)Ac", $0) : nil }
        }
        // the chip's own sensors have other names in each chip, so it is asked for all of them once
        sensors = (0..<Int(number("#KEY") ?? 0)).compactMap(name).filter { ["Tp", "Te", "Tg"].contains($0.prefix(2)) }
    }
    deinit { if connection != 0 { IOServiceClose(connection) } }

    var count: Int { fans.count }
    /// How fast each fan turns, from 0 (off) to 1; the left one first.
    func read() -> [Double] { fans.map { min(1, max(0, (number($0.key) ?? 0) / $0.top)) } }

    var canFeel: Bool { !sensors.isEmpty }
    /// The chip's temperature in degrees: the hotter of its processor and graphics parts.
    func temperature() -> Double? { Fans.temperature(sensors.map { ($0, number($0) ?? 0) }) }
    /// A part of the chip that sleeps answers with numbers near zero; those do not count.
    static func temperature(_ read: [(String, Double)]) -> Double? {
        Dictionary(grouping: read.filter { $0.1 > 10 && $0.1 < 130 }, by: { $0.0.prefix(2) }).values
            .map { part in part.reduce(0) { $0 + $1.1 } / Double(part.count) }.max()
    }

    private func call(_ ask: [UInt8]) -> [UInt8]? {
        var answer = [UInt8](repeating: 0, count: 80), size = 80
        return IOConnectCallStructMethod(connection, 2, ask, 80, &answer, &size) == KERN_SUCCESS && answer[40] == 0 ? answer : nil
    }
    /// The name at that place in the controller's list (command 8, the place at 44).
    private func name(_ place: Int) -> String? {
        var ask = [UInt8](repeating: 0, count: 80)
        ask[42] = 8
        for i in 0..<4 { ask[44 + i] = UInt8(place >> (8 * i) & 255) }
        return call(ask).map { String(decoding: $0[0..<4].reversed(), as: UTF8.self) }
    }

    /// The driver takes and gives 80 bytes: the name at 0, the value's size at 28 and its type at
    /// 32, the result at 40, the command at 42 (9 asks for size and type, 5 for the value), the value at 48.
    private func number(_ name: String) -> Double? {
        var ask = [UInt8](repeating: 0, count: 80)
        ask.replaceSubrange(0..<4, with: name.utf8.reversed())
        ask[42] = 9
        guard let about = call(ask) else { return nil }
        ask.replaceSubrange(28..<32, with: about[28..<32])
        ask[42] = 5
        return call(ask).flatMap { Fans.number(type: String(decoding: about[32..<36].reversed(), as: UTF8.self), Array($0[48..<52])) }
    }
    /// Apple's own chips give a float, Intel ones a whole number of quarters.
    static func number(type: String, _ b: [UInt8]) -> Double? {
        switch type {
        case "flt ":
            let value = Double(Float(bitPattern: b.enumerated().reduce(0) { $0 | UInt32($1.element) << (8 * UInt32($1.offset)) }))
            return value.isFinite ? value : nil
        case "fpe2": return Double(Int(b[0]) << 8 | Int(b[1])) / 4
        case "ui8 ": return Double(b[0])
        case "ui32": return Double(b.reduce(0) { $0 << 8 | Int($1) })
        default: return nil
        }
    }
}

/// While a fan is on, soft discs of light spread from one point on the top edge, like a stone
/// dropped in water. The left fan's point is in the middle between CPU and memory, the right one's
/// between memory and GPU. A faster fan sends them more quickly.
///
/// When the chip is warm the same point glows, from gold to red. The discs then leave it in that
/// colour and are ice blue again on their way out, as if the fan carried the warmth away.
///
/// macOS moves finished pictures by itself, so this app does nothing between two reads.
final class Ripples {
    let window = ClearWindow(level: 26)
    private let sides = [Side(), Side()]
    private var top: Top?, size = Options.Waves.medium, light: Bool?, still = false, saving = false, speeds = [0.0, 0.0]
    private var strength = Options.Strength.normal, heat = 0.0, from = Options.From.warm

    private static let waves = 3

    /// Everything around one point: the glow, and what the fan blows out of it.
    private final class Side {
        let layer = CALayer(), glow = CALayer(), blow = CALayer(), source = CALayer()
        let cold = (0..<Ripples.waves).map { _ in CALayer() }, warm = (0..<Ripples.waves).map { _ in CALayer() }
        var began = 0.0
        init() {
            blow.opacity = 0
            for part in [source] + cold + warm { blow.addSublayer(part) }
            for part in [glow, blow] { layer.addSublayer(part) }
        }
    }

    init() {
        let view = NSView()
        view.layer = CALayer()
        view.wantsLayer = true
        for side in sides { view.layer!.addSublayer(side.layer) }
        window.contentView = view
    }

    /// Where the two points are, from the screen's left edge: in the middle of the gap the eye sees
    /// between CPU and memory, and between memory and GPU, when all are full. By the numbers they
    /// meet at a quarter. But CPU has more room than memory, so it fades out over a longer way,
    /// and the gap one sees lies a little further out.
    static func points(_ top: Top) -> [CGFloat] {
        let quarter = top.frame.width / 4, longer = quarter - (top.notch.lowerBound - quarter)
        let x = ((quarter - 0.09 * longer) * 2).rounded() / 2
        return [x, top.frame.width - x]
    }

    func place(_ top: Top, _ size: Options.Waves = .medium) {
        guard top != self.top || size != self.size else { return }
        (self.top, self.size) = (top, size)
        window.setFrame(CGRect(x: top.frame.minX, y: top.frame.maxY - top.bar, width: top.frame.width, height: top.bar), display: true)
        light = nil
    }

    /// `new` is how fast each fan turns, 0 to 1. A Mac with one fan shows it on the left.
    /// `heat` is the chip's temperature in degrees, if it is to be seen, and `from` where that begins.
    func show(_ new: [Double], heat: Double? = nil, from: Options.From = .warm, light: Bool, strength: Options.Strength = .normal) {
        guard let top else { return }
        // standing still where the user asked for less motion; in Low Power Mode they go on, with fewer pictures
        let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, saving = ProcessInfo.processInfo.isLowPowerModeEnabled
        let anew = light != self.light || still != self.still
        if anew {
            (self.light, self.still) = (light, still)
            speeds = [0, 0]
            for (side, x) in zip(sides, Ripples.points(top)) { fill(side, x, top) }
        }
        // a degree up or down is not worth new pictures
        let degrees = heat ?? 0, felt = abs(degrees - self.heat) >= 1.5 || (degrees == 0) != (self.heat == 0)
        if anew || felt || strength != self.strength || from != self.from || saving != self.saving {
            (self.strength, self.from, self.saving) = (strength, from, saving)
            if anew || felt { self.heat = degrees }
            sides.forEach { tune($0, slowly: !anew) }
        }
        for (i, side) in sides.enumerated() {
            let speed = i < new.count ? new[i] : 0, old = speeds[i]
            guard (speed > 0) != (old > 0) || abs(speed - old) >= 0.03 else { continue }
            speeds[i] = speed
            if speed > 0 {
                if old == 0 { start(side) }
                pace(side.blow, Ripples.pace(speed))
            }
            guard (speed > 0) != (old > 0) else { continue }
            CATransaction.begin()
            CATransaction.setAnimationDuration(1.2)
            // once it is gone nothing may move any more, or macOS would go on drawing it
            CATransaction.setCompletionBlock { [weak self] in
                guard let self, self.speeds[i] == 0 else { return }
                (side.cold + side.warm).forEach { $0.removeAllAnimations() }
            }
            side.blow.opacity = speed > 0 ? 1 : 0
            CATransaction.commit()
        }
    }

    // ---------- the movement ----------
    /// Waves a second.
    static func pace(_ speed: Double) -> Double { 0.35 + 0.85 * speed }
    /// How large a wave is after that part of its way, and how strong: it slows down and dissolves.
    static func wave(at u: Double) -> (size: Double, strength: Double) { (0.16 + 0.84 * (1 - pow(1 - u, 1.35)), smooth(u * 6) * pow(1 - u, 1.2)) }
    private static func smooth(_ x: Double) -> Double { let t = min(1, max(0, x)); return t * t * (3 - 2 * t) }

    // ---------- the warmth ----------
    /// How warm it looks, 0 to 1, and how much of it is there at all: nothing below where it begins.
    static func warmth(_ degrees: Double, _ from: Options.From) -> (deep: Double, there: Double) { (smooth((degrees - 55) / 45), smooth((degrees - from.degrees) / 7)) }
    /// How much of a wave of that size is still warm.
    static func carried(_ size: Double, _ deep: Double) -> Double { min(1, (1 - smooth((size - 0.2) / (0.38 + 0.42 * deep))) * 1.1) }
    /// Gold, orange, light red and red at 55, 70, 85 and 100 degrees; deeper ones for a light bar.
    static func tone(_ degrees: Double, light: Bool) -> [Double] {
        let tones = (light ? [0xd29a2c, 0xcf7a1c, 0xc95518, 0xc2352b] : [0xffd58a, 0xffb35c, 0xff8548, 0xff5a4a]).map { c in [16, 8, 0].map { Double(c >> $0 & 255) / 255 } }
        let u = min(2.999, max(0, (degrees - 55) / 15)), i = Int(u)
        return zip(tones[i], tones[i + 1]).map { $0 + ($1 - $0) * (u - Double(i)) }
    }
    /// How strong a wave is on that part of its way, in ice blue and in the warm colour.
    static func opacity(at u: Double, heat: Double, from: Options.From = .warm, _ strength: Options.Strength, light: Bool) -> (cold: Double, warm: Double) {
        let (size, there) = wave(at: u), (deep, seen) = warmth(heat, from), part = carried(size, deep) * seen
        // on a light bar they need more to be seen
        return (0.42 * strength.factor * (light ? 1.35 : 1) * there * (1 - part),
                0.82 * strength.factor * (light ? 1.2 : 1) * (0.42 + 0.2 * deep * (1 - size)) * there * part)
    }
    static func glow(heat: Double, from: Options.From = .warm, _ strength: Options.Strength, light: Bool) -> Double {
        let (deep, seen) = warmth(heat, from)
        return 0.82 * strength.factor * (light ? 1.2 : 1) * (0.3 + 0.42 * deep) * seen
    }

    /// The parts of a side that stay as they are.
    private func fill(_ side: Side, _ x: CGFloat, _ top: Top) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let far = size.wide * top.scale, all = CGRect(x: 0, y: 0, width: 2 * far, height: top.bar)
        side.layer.frame = CGRect(x: x - far, y: 0, width: 2 * far, height: top.bar)
        side.layer.mask = nil
        if size.fades {
            let fade = CAGradientLayer()
            fade.frame = all
            (fade.startPoint, fade.endPoint) = (CGPoint(x: 0.5, y: 1), CGPoint(x: 0.5, y: 0))
            fade.colors = [1, 1, 0.5, 0].map { CGColor(gray: 0, alpha: $0) }
            fade.locations = [0, 0.4, 0.72, 1]
            side.layer.mask = fade
        }
        side.blow.opacity = 0
        side.blow.frame = all
        let ice = Tone.color(light == true ? 0x3a82cc : 0x74c0ff).components!.prefix(3).map { Double($0) }
        let disc = Ripples.picture(ice, Ripples.disc)
        side.source.contents = Ripples.picture(ice, Ripples.source)
        for part in [side.glow, side.source] + side.cold + side.warm {
            part.removeAllAnimations()
            part.bounds = CGRect(x: 0, y: 0, width: 2 * far, height: 2 * size.high * top.scale)
            part.position = CGPoint(x: far, y: top.bar)   // the very top; the upper half is off the screen
        }
        side.source.setAffineTransform(CGAffineTransform(scaleX: 0.3, y: 0.3))
        side.cold.forEach { $0.contents = disc }
        CATransaction.commit()
    }

    /// The parts that follow the temperature and the strength.
    private func tune(_ side: Side, slowly: Bool) {
        guard let top else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(!slowly)
        CATransaction.setAnimationDuration(1.5)
        let light = light == true, (deep, seen) = Ripples.warmth(heat, from)
        if seen > 0 {
            let tone = Ripples.tone(heat, light: light), disc = Ripples.picture(tone, Ripples.disc)
            side.glow.contents = Ripples.picture(tone, Ripples.warm)
            side.warm.forEach { $0.contents = disc }
            // larger waves come out of a larger glow, but not in the same measure, or it would be too much
            let grow = (size.wide / Options.Waves.medium.wide).squareRoot() * top.scale
            side.glow.bounds = CGRect(x: 0, y: 0, width: 2 * (26 + 20 * deep) * grow, height: 2 * (17 + 9 * deep) * grow)
        }
        side.glow.opacity = Float(Ripples.glow(heat: heat, from: from, strength, light: light))
        side.source.opacity = Float(0.55 * 0.42 * strength.factor * (light ? 1.35 : 1) * (1 - seen))
        CATransaction.commit()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for i in 0..<Ripples.waves { stand(side, i, at: 0.35, seen: still && i == 0) }   // without motion one wave stands there
        CATransaction.commit()
        if side.cold[0].animation(forKey: "wave") != nil { move(side) }
    }
    private func stand(_ side: Side, _ i: Int, at u: Double, seen: Bool) {
        let part = Ripples.wave(at: u).size, (cold, warm) = Ripples.opacity(at: u, heat: heat, from: from, strength, light: light == true)
        for (layer, opacity) in [(side.cold[i], cold), (side.warm[i], warm)] {
            layer.setAffineTransform(CGAffineTransform(scaleX: part, y: part))
            layer.opacity = seen ? Float(opacity) : 0
        }
    }

    private func start(_ side: Side) {
        guard !still else { return }
        side.blow.speed = 1
        side.blow.timeOffset = 0
        side.blow.beginTime = 0
        side.began = side.blow.convertTime(CACurrentMediaTime(), from: nil)
        move(side)
    }
    /// Again with the same beginning, the waves go on from where they are, in their new colours.
    private func move(_ side: Side) {
        let steps = (0...30).map { Double($0) / 30 }, now = steps.map { Ripples.opacity(at: $0, heat: heat, from: from, strength, light: light == true) }
        for (layers, strengths) in [(side.cold, now.map(\.cold)), (side.warm, now.map(\.warm))] {
            for (i, layer) in layers.enumerated() {
                guard strengths.contains(where: { $0 > 0 }) else { layer.removeAnimation(forKey: "wave"); continue }
                let size = CAKeyframeAnimation(keyPath: "transform.scale"), strength = CAKeyframeAnimation(keyPath: "opacity")
                size.values = steps.map { Ripples.wave(at: $0).size }
                strength.values = strengths
                let both = CAAnimationGroup()
                both.animations = [size, strength]
                both.duration = Double(Ripples.waves)   // at pace 1, one wave starts each second
                both.beginTime = side.began + Double(i)
                both.repeatCount = .infinity
                both.isRemovedOnCompletion = false
                // so slow and soft a movement needs no more pictures than this
                let most: Float = saving ? 15 : 30
                for animation in [size, strength, both] { animation.preferredFrameRateRange = CAFrameRateRange(minimum: most / 2, maximum: most, preferred: most) }
                size.duration = both.duration
                strength.duration = both.duration
                layer.add(both, forKey: "wave")
            }
        }
    }
    /// Faster or slower from where the waves are now, without a jump.
    private func pace(_ side: CALayer, _ pace: Double) {
        let now = CACurrentMediaTime(), there = side.convertTime(now, from: nil)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        side.timeOffset = there
        side.beginTime = side.superlayer?.convertTime(now, from: nil) ?? now
        side.speed = Float(pace)
        CATransaction.commit()
    }
    var moving: Bool { sides.contains { ($0.cold + $0.warm).contains { $0.animation(forKey: "wave") != nil } } }
    /// For the tests: how strong the glow is, and whether everything on each side has one middle.
    var glowing: Float { sides[0].glow.opacity }
    var middles: [Set<CGFloat>] { sides.map { side in Set(([side.glow, side.source] + side.cold + side.warm).map { side.layer.frame.minX + $0.position.x }) } }

    // ---------- the pictures: how strong at a distance from the middle, 0 to 1 ----------
    /// A pale disc that ends in one soft ring.
    static func disc(_ away: Double) -> Double {
        let t = min(1, max(0, (away - 0.3) / 0.5)), ring = max(0, 1 - pow((away - 0.68) / 0.31, 2))
        return 0.34 * (1 - t * t * (3 - 2 * t)) + 0.66 * ring * ring
    }
    static func source(_ away: Double) -> Double { pow(max(0, 1 - away * away), 2.4) }

    static func warm(_ away: Double) -> Double { pow(max(0, 1 - away * away), 2) }

    private static func picture(_ tone: [Double], _ shape: (Double) -> Double) -> CGImage? {
        let n = 256
        var pixels = [UInt8](repeating: 0, count: n * n * 4)
        for y in 0..<n {
            for x in 0..<n {
                let a = shape(hypot(Double(x) + 0.5 - Double(n) / 2, Double(y) + 0.5 - Double(n) / 2) / (Double(n) / 2))
                for (i, c) in (tone + [1]).enumerated() { pixels[(y * n + x) * 4 + i] = UInt8((c * min(1, max(0, a)) * 255).rounded()) }
            }
        }
        return CGImage(width: n, height: n, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: n * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: CGDataProvider(data: Data(pixels) as CFData)!,
                       decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    /// For the pictures: the waves as they are at one moment, or only the warmth.
    func still(_ moment: Double, heat: Double? = nil, blowing: Bool = true, light: Bool, strength: Options.Strength = .normal) -> CALayer {
        show(blowing ? [1, 1] : [0, 0], heat: heat, light: light, strength: strength)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for side in sides {
            for layer in [side.blow, side.glow, side.source] + side.cold + side.warm { layer.removeAllAnimations() }
            side.blow.opacity = blowing ? 1 : 0
            for i in 0..<Ripples.waves { stand(side, i, at: (moment + Double(i) / Double(Ripples.waves)).truncatingRemainder(dividingBy: 1), seen: true) }
        }
        CATransaction.commit()
        return window.contentView!.layer!
    }
}
