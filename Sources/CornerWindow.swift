import AppKit

/// The 5-hour limit as one soft light bent around the corner between the notch and the top of
/// the screen: Claude's on the left, Antigravity's on the right. It starts where the
/// notch's rounded bottom corner ends, climbs its side, and runs out along the top edge as more is used.
///
/// Its colours and limits are those of the session ring in the widgets. It lies over the memory
/// light, and is shown instead of the rings.
final class Corner {
    let window = ClearWindow(level: 27)
    private let claude = CALayer(), antigravity = CALayer()
    private var top: Top?, drawn: [AnyHashable] = []

    init() {
        let view = NSView()
        view.layer = CALayer()
        view.wantsLayer = true
        for side in [claude, antigravity] { view.layer!.addSublayer(side) }
        window.contentView = view
    }

    static let reach = 72.0   // how far beside the notch it can be seen, where the notch is 38 high
    private static let behind = 12.0   // and how far it goes on behind the notch: its rounded corner, so no gap can show

    func place(_ top: Top) {
        self.top = top
        let wide = Corner.reach * top.scale, under = Corner.behind * top.scale, notch = top.notch.upperBound - top.notch.lowerBound
        window.setFrame(CGRect(x: top.frame.minX + top.notch.lowerBound - wide, y: top.frame.maxY - top.depth, width: notch + 2 * wide, height: top.depth), display: true)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (side, x) in [(claude, 0), (antigravity, notch + wide - under)] {
            side.setAffineTransform(.identity)
            side.frame = CGRect(x: x, y: 0, width: wide + under, height: top.depth)
        }
        claude.setAffineTransform(CGAffineTransform(scaleX: -1, y: 1))   // the same picture, mirrored
        CATransaction.commit()
        drawn = []
    }

    func show(_ t: Terrarium, light: Bool, options: Options) {
        guard let top else { return }
        let now = Date().timeIntervalSince1970
        let sides = [(claude, options.claude ? t.claude : nil), (antigravity, options.antigravity ? t.antigravity : nil)]
        // drawing the same again would still make macOS redraw this part of the screen
        var new: [AnyHashable] = [t.fresh, light]
        for (_, usage) in sides { new += [(usage?.session?.percent ?? 0).rounded(), usage?.widgetMood(now: now) ?? Mood.green] as [AnyHashable] }
        guard new != drawn else { return }
        drawn = new
        CATransaction.begin()
        CATransaction.setAnimationDuration(0.6)   // one picture melts into the next
        CATransaction.setDisableActions(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
        for (side, usage) in sides {
            let color: CGColor
            switch usage?.widgetMood(now: now) ?? .green {
            case .red: color = Tone.red
            case .amber: color = Tone.amber
            case .green: color = Tone.green
            }
            side.contents = Corner.picture((usage?.session?.percent ?? 0).rounded(), color, light: light, top)
            side.opacity = t.fresh ? 1 : 0.45   // as faint as the widget's when the numbers are old
        }
        CATransaction.commit()
    }

    // ---------- the drawing, in points beside a notch 38 high ----------
    /// The line the light follows: up beside the notch, round the corner, out along the top.
    /// How far a point is from it, and how far along it: 0 is where the
    /// notch's rounded bottom corner ends, 11 above its bottom, and 74 the far end. Below 0 it
    /// follows that corner's curve.
    static func line(_ x: Double, _ y: Double) -> (away: Double, along: Double) {
        let up = (away: abs(x - 2), along: 27 - y), out = (away: abs(y - 3), along: 15 + 4.5 * .pi + x - 11)
        if y > 27 && x < 11 { return (abs(hypot(x + 11, y - 27) - 13), -13 * atan2(y - 27, x + 11)) }
        if x < 11 && y < 12 { return (abs(hypot(11 - x, 12 - y) - 9), 15 + 9 * atan2(12 - y, 11 - x)) }
        return x < 11 ? up : y < 12 ? out : up.away < out.away ? up : out
    }
    /// How much of the light is left there: full for the first half, then softer to its end.
    /// The thin line starts at 0; the glow around it fades out below that, so it has no hard end.
    static func share(_ along: Double, percent: Double, glow: Bool = true) -> Double {
        guard percent > 0 else { return 0 }
        func smooth(_ v: Double) -> Double { let t = min(1, max(0, v)); return t * t * (3 - 2 * t) }
        let end = 0.74 * min(100, percent)
        return (glow ? smooth((along + 9) / 13) : smooth(along / 5)) * (1 - smooth((along - end / 2) / (end / 2 + 4)))
    }
    /// A soft stroke of that width, as strong as it still is that far from its middle.
    private static func stroke(_ away: Double, width: Double, blur: Double) -> Double {
        (erf((width / 2 - away) / (blur * 2.squareRoot())) + erf((width / 2 + away) / (blur * 2.squareRoot()))) / 2
    }

    /// The right side's picture, two pixels a point.
    private static func picture(_ percent: Double, _ color: CGColor, light: Bool, _ top: Top) -> CGImage? {
        guard percent > 0 else { return nil }
        let k = Double(top.scale), width = Int((reach + behind) * k * 2), height = Int(top.depth * 2)
        let tone = color.components!.prefix(3).map { Double($0) }
        let under = light ? [1, 1, 1, 0.6] : [0.01, 0.035, 0.06, 0.5]   // keeps it readable on any wallpaper
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        for row in 0..<height {
            for column in 0..<width {
                let (away, along) = line((Double(column) + 0.5) / 2 / k - behind, (Double(row) + 0.5) / 2 / k)
                let glow = share(along, percent: percent), thin = share(along, percent: percent, glow: false)
                guard glow > 0 else { continue }
                var out = [0.0, 0, 0, 0]
                for (c, a) in [(under, glow * under[3] * stroke(away, width: 13, blur: 3.6)), (tone, glow * 0.62 * stroke(away, width: 11, blur: 3.6)),
                                      (tone, thin * 0.7 * stroke(away, width: 1.8, blur: 0.35))] {
                    for i in 0..<3 { out[i] = c[i] * a + out[i] * (1 - a) }
                    out[3] = a + out[3] * (1 - a)
                }
                for i in 0..<4 { pixels[(row * width + column) * 4 + i] = UInt8((out[i] * 255).rounded()) }
            }
        }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: CGDataProvider(data: Data(pixels) as CFData)!,
                       decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}
