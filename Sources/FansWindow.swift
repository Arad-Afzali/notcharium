import AppKit
import IOKit

/// The fans, read from the Mac's own controller (AppleSMC). It only asks; it never writes.
final class Fans {
    private var connection: io_connect_t = 0
    private var fans: [(key: String, top: Double)] = []

    init() {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return }
        defer { IOObjectRelease(service) }
        guard IOServiceOpen(service, mach_task_self_, 0, &connection) == KERN_SUCCESS else { connection = 0; return }
        fans = (0..<min(2, Int(number("FNum") ?? 0))).compactMap { i in
            number("F\(i)Mx").flatMap { $0 > 0 ? ("F\(i)Ac", $0) : nil }
        }
    }
    deinit { if connection != 0 { IOServiceClose(connection) } }

    var count: Int { fans.count }
    /// How fast each fan turns, from 0 (off) to 1; the left one first.
    func read() -> [Double] { fans.map { min(1, max(0, (number($0.key) ?? 0) / $0.top)) } }

    /// The driver takes and gives 80 bytes: the name at 0, the value's size at 28 and its type at
    /// 32, the result at 40, the command at 42 (9 asks for size and type, 5 for the value), the value at 48.
    private func number(_ name: String) -> Double? {
        func call(_ ask: [UInt8]) -> [UInt8]? {
            var answer = [UInt8](repeating: 0, count: 80), size = 80
            return IOConnectCallStructMethod(connection, 2, ask, 80, &answer, &size) == KERN_SUCCESS && answer[40] == 0 ? answer : nil
        }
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
        default: return nil
        }
    }
}

/// While a fan is on, soft discs of light spread from one point on the top edge, like a stone
/// dropped in water. The left fan's point is between CPU and memory, the right one's between
/// memory and GPU. A faster fan sends them more quickly.
///
/// macOS moves a finished picture by itself, so this app does nothing between two reads.
final class Ripples {
    let window = ClearWindow(level: 26)
    private let sides = [CALayer(), CALayer()]
    private var top: Top?, size = Options.Waves.medium, light: Bool?, still = false, speeds = [0.0, 0.0], opacity: Float = 0

    static let aside = 28.0                 // the point's place, from where CPU or GPU ends towards the notch
    private static let waves = 3
    /// How strong the waves are at most; on a light bar they need more to be seen.
    static func opacity(_ strength: Options.Strength, light: Bool) -> Float { Float(0.42 * strength.factor * (light ? 1.35 : 1)) }

    init() {
        let view = NSView()
        view.layer = CALayer()
        view.wantsLayer = true
        for side in sides { side.opacity = 0; view.layer!.addSublayer(side) }
        window.contentView = view
    }

    /// Where the two points are, from the screen's left edge.
    static func points(_ top: Top) -> [CGFloat] {
        let x = top.frame.width / 4 + aside * top.scale
        return [x, top.frame.width - x]
    }

    func place(_ top: Top, _ size: Options.Waves = .medium) {
        guard top != self.top || size != self.size else { return }
        (self.top, self.size) = (top, size)
        window.setFrame(CGRect(x: top.frame.minX, y: top.frame.maxY - top.bar, width: top.frame.width, height: top.bar), display: true)
        light = nil
    }

    /// `new` is how fast each fan turns, 0 to 1. A Mac with one fan shows it on the left.
    func show(_ new: [Double], light: Bool, strength: Options.Strength = .normal) {
        guard let top else { return }
        // standing still where the user asked for less motion, or macOS is saving the battery
        let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || ProcessInfo.processInfo.isLowPowerModeEnabled
        if light != self.light || still != self.still {
            (self.light, self.still) = (light, still)
            speeds = [0, 0]
            for (side, x) in zip(sides, Ripples.points(top)) { fill(side, x, top) }
        }
        let full = Ripples.opacity(strength, light: light), restrength = full != opacity
        opacity = full
        for (i, side) in sides.enumerated() {
            let speed = i < new.count ? new[i] : 0, old = speeds[i]
            if restrength && speed > 0 && old > 0 { side.opacity = full }
            guard (speed > 0) != (old > 0) || abs(speed - old) >= 0.03 else { continue }
            speeds[i] = speed
            if speed > 0 {
                if old == 0 { start(side) }
                pace(side, Ripples.pace(speed))
            }
            guard (speed > 0) != (old > 0) else { continue }
            CATransaction.begin()
            CATransaction.setAnimationDuration(1.2)
            // once it is gone nothing may move any more, or macOS would go on drawing it
            CATransaction.setCompletionBlock { [weak self] in
                guard let self, self.speeds[i] == 0 else { return }
                side.sublayers?.forEach { $0.removeAllAnimations() }
            }
            side.opacity = speed > 0 ? full : 0
            CATransaction.commit()
        }
    }

    // ---------- the movement ----------
    /// Waves a second.
    static func pace(_ speed: Double) -> Double { 0.35 + 0.85 * speed }
    /// How large a wave is after that part of its way, and how strong: it slows down and dissolves.
    static func wave(at u: Double) -> (size: Double, strength: Double) {
        let t = min(1, u * 6)
        return (0.16 + 0.84 * (1 - pow(1 - u, 1.35)), t * t * (3 - 2 * t) * pow(1 - u, 1.2))
    }

    private func fill(_ side: CALayer, _ x: CGFloat, _ top: Top) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        side.sublayers?.forEach { $0.removeFromSuperlayer() }
        side.opacity = 0
        let far = size.wide * top.scale
        side.frame = CGRect(x: x - far, y: 0, width: 2 * far, height: top.bar)
        side.mask = nil
        if size.fades {
            let fade = CAGradientLayer()
            fade.frame = side.bounds
            (fade.startPoint, fade.endPoint) = (CGPoint(x: 0.5, y: 1), CGPoint(x: 0.5, y: 0))
            fade.colors = [1, 1, 0.5, 0].map { CGColor(gray: 0, alpha: $0) }
            fade.locations = [0, 0.4, 0.72, 1]
            side.mask = fade
        }
        let color = Tone.color(light == true ? 0x3a82cc : 0x74c0ff), whole = CGSize(width: 2 * far, height: 2 * size.high * top.scale)
        func add(_ picture: CGImage?, _ part: Double, _ opacity: Double) {
            let layer = CALayer()
            layer.contents = picture
            layer.bounds = CGRect(origin: .zero, size: whole)
            layer.position = CGPoint(x: far, y: top.bar)   // the very top; the upper half is off the screen
            layer.setAffineTransform(CGAffineTransform(scaleX: part, y: part))
            layer.opacity = Float(opacity)
            side.addSublayer(layer)
        }
        add(Ripples.picture(color, Ripples.source), 0.3, 0.55)   // the point itself
        let disc = Ripples.picture(color, Ripples.disc)
        for i in 0..<Ripples.waves {   // without motion one wave stands there
            let (part, opacity) = Ripples.wave(at: 0.35)
            add(disc, part, still && i == 0 ? opacity : 0)
        }
        CATransaction.commit()
    }

    private func start(_ side: CALayer) {
        guard !still, let waves = side.sublayers?.dropFirst() else { return }
        side.speed = 1
        side.timeOffset = 0
        side.beginTime = 0
        let now = side.convertTime(CACurrentMediaTime(), from: nil), steps = (0...30).map { Double($0) / 30 }
        for (i, layer) in waves.enumerated() {
            let size = CAKeyframeAnimation(keyPath: "transform.scale"), strength = CAKeyframeAnimation(keyPath: "opacity")
            size.values = steps.map { Ripples.wave(at: $0).size }
            strength.values = steps.map { Ripples.wave(at: $0).strength }
            let both = CAAnimationGroup()
            both.animations = [size, strength]
            both.duration = Double(Ripples.waves)   // at pace 1, one wave starts each second
            both.beginTime = now + Double(i)
            both.repeatCount = .infinity
            both.isRemovedOnCompletion = false
            // so slow and soft a movement needs no more pictures than this
            for animation in [size, strength, both] { animation.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30) }
            size.duration = both.duration
            strength.duration = both.duration
            layer.add(both, forKey: "wave")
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
    var moving: Bool { sides.contains { $0.sublayers?.contains { $0.animation(forKey: "wave") != nil } ?? false } }

    // ---------- the pictures: how strong at a distance from the middle, 0 to 1 ----------
    /// A pale disc that ends in one soft ring.
    static func disc(_ away: Double) -> Double {
        let t = min(1, max(0, (away - 0.3) / 0.5)), ring = max(0, 1 - pow((away - 0.68) / 0.31, 2))
        return 0.34 * (1 - t * t * (3 - 2 * t)) + 0.66 * ring * ring
    }
    static func source(_ away: Double) -> Double { pow(max(0, 1 - away * away), 2.4) }

    private static func picture(_ color: CGColor, _ shape: (Double) -> Double) -> CGImage? {
        let n = 256, tone = color.components!.prefix(3).map { Double($0) }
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

    /// For the pictures: the waves as they are at one moment.
    func still(_ moment: Double, light: Bool, strength: Options.Strength = .normal) -> CALayer {
        show([1, 1], light: light, strength: strength)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for side in sides {
            side.removeAllAnimations()
            side.opacity = opacity
            for (i, layer) in side.sublayers!.dropFirst().enumerated() {
                let (part, strength) = Ripples.wave(at: (moment + Double(i) / Double(Ripples.waves)).truncatingRemainder(dividingBy: 1))
                layer.removeAllAnimations()
                layer.setAffineTransform(CGAffineTransform(scaleX: part, y: part))
                layer.opacity = Float(strength)
            }
        }
        CATransaction.commit()
        return window.contentView!.layer!
    }
}
