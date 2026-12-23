import AppKit
import Metal
import QuartzCore

/// CPU, GPU and memory as soft light over the menu bar. CPU comes in from the left corner,
/// GPU from the right, and memory spreads from the notch to both sides.
///
/// It lies above the menu bar's words, so that it never has to move between a desktop and full
/// screen. It is drawn as light: it covers what is below far less than its own brightness, so the
/// bar takes the colour and white words stay white. Only Metal hands macOS pixels like that.
final class Glow {
    let window = ClearWindow(level: 26)
    private let layer = CAMetalLayer()
    private var width = 0, height = 0, quarter = 0, notch = 0..<0, grain: [UInt32] = []
    private var shown = Look(Load()), goal = Look(Load()), from = Look(Load()), began = 0.0, timer: Timer?

    /// Three percentages with their colours, as numbers that can glide.
    struct Look: Equatable {
        var values: [Double], colors: [[Double]]
        init(_ load: Load) {
            values = [load.cpu, load.gpu, load.memory]
            colors = [Tone.cpu(load.cpu), Tone.gpu(load.gpu), Tone.memory(load.pressure)].map { $0.components!.prefix(3).map { Double($0) } }
        }
        func toward(_ to: Look, _ part: Double) -> Look {
            var look = self
            look.values = zip(values, to.values).map { $0 + ($1 - $0) * part }
            look.colors = zip(colors, to.colors).map { zip($0, $1).map { $0 + ($1 - $0) * part } }
            return look
        }
        /// How many pictures a glide to there needs to look smooth. Every one makes macOS draw the
        /// top of the screen again, which costs more than this whole app, so a small step gets few.
        func frames(to: Look) -> Int {
            let moves = zip(values, to.values).map { abs($0 - $1) * (min($0, $1) < 5 ? 3 : 1) }   // near zero the strength changes too
            return colors != to.colors ? 33 : min(33, max(10, Int(moves.max()! * 2.5)))
        }
    }

    init() {
        layer.device = MTLCreateSystemDefaultDevice()
        layer.pixelFormat = .bgra8Unorm
        layer.framebufferOnly = false   // the pixels are written straight into it
        layer.isOpaque = false
        let view = NSView()
        view.layer = layer
        view.wantsLayer = true
        window.contentView = view
    }

    /// How much the light covers what is below it, as a share of its strength. On a dark bar this
    /// is under the colours' own channels, so white stays white. Light cannot be seen on a light
    /// bar, so there it is ordinary colour. Over the black of full screen both look the same.
    var light = false { didSet { if light != oldValue { draw() } } }
    private var cover: Double { light ? 1 : 0.35 }

    /// Which of the three are drawn, and how strong.
    var options = Options()

    func place(_ top: Top) {
        // sideways it is so soft that a quarter of the pixels is plenty; downwards it gets them all
        let size = (Int(top.frame.width) / 2, Int(top.bar) * 2)
        if size != (width, height) { grain = Glow.grain(size.0, size.1) }
        (width, height) = size
        quarter = width / 4
        notch = Int(top.notch.lowerBound / 2)..<Int((top.notch.upperBound / 2).rounded(.up))
        window.setFrame(CGRect(x: top.frame.minX, y: top.frame.maxY - top.bar, width: top.frame.width, height: top.bar), display: true)
        layer.drawableSize = CGSize(width: width, height: height)
        draw()
    }

    func show(_ load: Load) {
        goal = Look(load)
        from = shown
        began = CACurrentMediaTime()
        timer?.invalidate()
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { shown = goal; return draw() }
        let timer = Timer(timeInterval: 0.55 / Double(from.frames(to: goal)), repeats: true) { [weak self] timer in
            guard let self else { return timer.invalidate() }
            let part = min(1, (CACurrentMediaTime() - self.began) / 0.55)
            self.shown = self.from.toward(self.goal, part * part * (3 - 2 * part))   // starts and stops gently
            self.draw()
            if part == 1 { timer.invalidate() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func draw() {
        guard width > 0, window.isVisible, let drawable = layer.nextDrawable(), drawable.texture.width == width else { return }
        let pixels = picture()
        pixels.withUnsafeBytes {
            drawable.texture.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, withBytes: $0.baseAddress!, bytesPerRow: width * 4)
        }
        drawable.present()
    }

    /// For the pictures: the strip for a load, with its width and height.
    func still(_ load: Load) -> ([UInt32], Int, Int) {
        shown = Look(load)
        return (picture(), width, height)
    }

    /// The strip as blue, green, red and cover, one byte each.
    private func picture() -> [UInt32] {
        // Whole numbers, since this runs for every frame of a glide: colours up to 65280, the
        // fade up to 4096. `deep` is the colour it turns to on the way down, richer and darker,
        // so that it stays a colour and does not go grey.
        struct Column { var b: UInt32 = 0, g: UInt32 = 0, r: UInt32 = 0, a: UInt32 = 0, deepB: UInt32 = 0, deepG: UInt32 = 0, deepR: UInt32 = 0, reach: Float = 0 }
        var columns = [Column](repeating: Column(), count: width)
        func fill(_ item: Int, _ range: Range<Int>, fromRight: Bool) {
            let c = shown.colors[item], deep = Glow.deep(c), n = Double(range.count), percent = shown.values[item]
            let full = Glow.strength(at: 0, percent: percent)
            for x in range {
                let along = (Double(fromRight ? range.upperBound - x : x - range.lowerBound) - (fromRight ? 0.5 : -0.5)) / n
                let share = Glow.strength(at: along, percent: percent)
                guard share > 0 else { continue }
                let s = share * options.strength.factor * 65280   // never over 65280
                // the colour also gets shallower towards its end, so it closes in a curve, not a box
                columns[x] = Column(b: UInt32(c[2] * s), g: UInt32(c[1] * s), r: UInt32(c[0] * s), a: UInt32(s * cover),
                                    deepB: UInt32(deep[2] * s), deepG: UInt32(deep[1] * s), deepR: UInt32(deep[0] * s),
                                    reach: Float(1024 / (0.6 + 0.4 * share / full)))
            }
        }
        if options.cpu { fill(0, 0..<quarter, fromRight: false) }
        if options.gpu { fill(1, (width - quarter)..<width, fromRight: true) }
        if options.memory {
            fill(2, quarter..<notch.lowerBound, fromRight: true)
            fill(2, notch.upperBound..<(width - quarter), fromRight: false)
        }
        var pixels = [UInt32](repeating: 0, count: width * height)
        for y in 0..<height {
            let down = (Float(y) + 0.5) / Float(height)
            for x in 0..<width where columns[x].a > 0 {
                let c = columns[x], step = Int(down * c.reach)
                guard step < 1024 else { continue }
                let fade = Glow.fades[step], rest = 4096 - fade, grain = self.grain[y * width + x]
                let b = (((c.b * fade + c.deepB * rest) >> 12) * fade + grain) >> 20
                let g = (((c.g * fade + c.deepG * rest) >> 12) * fade + grain) >> 20
                let r = (((c.r * fade + c.deepR * rest) >> 12) * fade + grain) >> 20
                pixels[y * width + x] = b | g << 8 | r << 16 | ((c.a * fade + grain) >> 20) << 24
            }
        }
        return pixels
    }

    /// Strongest along the top edge, then one smooth curve that arrives at nothing without an edge.
    static func fade(at y: Double) -> Double { pow(1 - min(1, max(0, y)), 2.2) }
    private static let fades = (0..<1024).map { UInt32(fade(at: Double($0) / 1024) * 4096) }

    static func deep(_ color: [Double]) -> [Double] {
        let top = color.max() ?? 0
        return color.map { top > 0 ? 0.92 * top * pow($0 / top, 1.8) : 0 }
    }

    /// A fine fixed pattern that decides which way each pixel is rounded. Without it so soft a
    /// fade would show as bands, since a screen has only 255 steps.
    private static func grain(_ width: Int, _ height: Int) -> [UInt32] {
        func part(_ v: Double) -> Double { v - v.rounded(.down) }
        return (0..<width * height).map { i in
            UInt32(part(52.9829189 * part(0.06711056 * Double(i % width) + 0.00583715 * Double(i / width))) * 1_048_575)
        }
    }

    /// Full for most of its length, then a soft end over the last third (never less than 14 of
    /// the 100 percent) that starts and stops gently and reaches zero exactly at the number.
    static func strength(at x: Double, percent: Double) -> Double {
        let p = min(100, max(0, percent)), end = p / 100, soft = min(end, max(0.14, end * 0.34))
        guard end > 0, x >= 0, x < end else { return 0 }
        let t = max(0, (x - (end - soft)) / soft)
        return min(1, p / 5) * 0.66 * (1 - t * t * t * (t * (t * 6 - 15) + 10))
    }
}
