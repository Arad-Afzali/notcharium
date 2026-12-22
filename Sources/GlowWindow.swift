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
    private var width = 0, height = 0, quarter = 0, notch = 0..<0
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

    func place(_ top: Top) {
        // half a pixel row for each point is plenty for something this soft
        width = Int(top.frame.width) / 2
        height = Int(top.bar)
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
        let timer = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] timer in
            guard let self else { return timer.invalidate() }
            let part = min(1, (CACurrentMediaTime() - self.began) / 0.55)
            self.shown = self.from.toward(self.goal, 1 - pow(1 - part, 3))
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

    /// The strip as blue, green, red and cover, one byte each.
    private func picture() -> [UInt32] {
        // whole numbers up to 65535, since this runs for every frame of a glide
        var column = [(b: UInt32, g: UInt32, r: UInt32, a: UInt32)](repeating: (0, 0, 0, 0), count: width)
        func fill(_ item: Int, _ range: Range<Int>, fromRight: Bool) {
            let c = shown.colors[item], n = Double(range.count)
            for x in range {
                let along = (Double(fromRight ? range.upperBound - x : x - range.lowerBound) - (fromRight ? 0.5 : -0.5)) / n
                let s = Glow.strength(at: along, percent: shown.values[item])
                column[x] = (UInt32(c[2] * s * 65535), UInt32(c[1] * s * 65535), UInt32(c[0] * s * 65535), UInt32(s * cover * 65535))
            }
        }
        fill(0, 0..<quarter, fromRight: false)
        fill(1, (width - quarter)..<width, fromRight: true)
        fill(2, quarter..<notch.lowerBound, fromRight: true)
        fill(2, notch.upperBound..<(width - quarter), fromRight: false)
        var pixels = [UInt32](repeating: 0, count: width * height)
        for y in 0..<height {
            let fade = UInt32(Glow.fade(at: (Double(y) + 0.5) / Double(height)) * 255), half: UInt32 = 32768
            for x in 0..<width where column[x].a > 0 {
                let c = column[x]
                let b = (c.b * fade + half) >> 16, g = (c.g * fade + half) >> 16
                let r = (c.r * fade + half) >> 16, a = (c.a * fade + half) >> 16
                pixels[y * width + x] = b | g << 8 | r << 16 | a << 24
            }
        }
        return pixels
    }

    /// Strongest along the top edge.
    static func fade(at y: Double) -> Double { y < 0.45 ? 1 - 0.73 * y / 0.45 : 0.27 - 0.258 * (y - 0.45) / 0.55 }

    /// Strong for most of its length, then a soft end over the last fifth (never less
    /// than 12 of the 100 percent) that reaches zero exactly at the number.
    static func strength(at x: Double, percent: Double) -> Double {
        let p = min(100, max(0, percent)), end = p / 100, soft = min(end, max(0.12, end * 0.22))
        guard end > 0, x >= 0, x < end else { return 0 }
        let places = [0, end - soft, end - soft * 0.62, end - soft * 0.3, end], shares = [1, 0.92, 0.68, 0.24, 0]
        let i = places.lastIndex { $0 <= x }!
        let part = (x - places[i]) / (places[i + 1] - places[i])
        return min(1, p / 5) * 0.66 * (shares[i] + (shares[i + 1] - shares[i]) * part)
    }
}
