import AppKit

/// One usage ring: the week outside, the session inside, each three quarters of a circle.
final class Ring: CALayer {
    private let tracks = [CAShapeLayer(), CAShapeLayer()], arcs = [CAShapeLayer(), CAShapeLayer()]

    override init() {
        super.init()
        for (i, radius) in [11.8, 7.0].enumerated() {
            let path = CGMutablePath()   // open at the bottom, filled clockwise
            path.addArc(center: CGPoint(x: 14, y: 14), radius: radius, startAngle: .pi * 1.25, endAngle: -.pi * 0.25, clockwise: true)
            for (layer, width) in [(tracks[i], 4.0), (arcs[i], 3.0)] {
                layer.path = path
                layer.fillColor = nil
                layer.lineWidth = width
                layer.lineCap = .round
                addSublayer(layer)
            }
        }
    }
    override init(layer: Any) { super.init(layer: layer) }
    required init?(coder: NSCoder) { fatalError("not used") }

    /// Grey when Terrarium has stopped saving, so an old number never looks like a new one.
    func show(_ usage: Usage?, fresh: Bool, light: Bool, scale: CGFloat) {
        let grey = light ? Tone.color(0x5f6468) : Tone.color(0x9aa0a6)
        let track = light ? Tone.color(0xffffff, 0.86) : Tone.color(0x03090f, 0.7)
        let week = Tone.color(light ? 0x1668b3 : 0x8ccbff), session: CGColor
        switch usage?.mood(now: Date().timeIntervalSince1970) ?? .green {
        case .red: session = Tone.color(light ? 0xc42f27 : 0xff9187)
        case .amber: session = Tone.color(light ? 0xa35c00 : 0xffc95e)
        case .green: session = Tone.color(light ? 0x1c7f35 : 0x7ee488)
        }
        for (i, (window, color)) in [(usage?.week, week), (usage?.session, session)].enumerated() {
            let percent = window?.percent ?? 0
            tracks[i].strokeColor = track
            arcs[i].strokeColor = fresh ? color : grey
            arcs[i].strokeEnd = percent / 100
            arcs[i].isHidden = percent <= 0
            tracks[i].contentsScale = scale
            arcs[i].contentsScale = scale
        }
    }
}

/// Claude's ring on the notch's left and Antigravity's on its right, above the menu bar.
final class Rings {
    let window = ClearWindow(level: 28)
    private let claude = Ring(), antigravity = Ring()
    private var drawn: [AnyHashable] = []

    init() {
        let view = NSView()
        view.layer = CALayer()
        view.wantsLayer = true
        view.layer!.addSublayer(claude)
        view.layer!.addSublayer(antigravity)
        window.contentView = view
    }

    /// Each ring is 28 points, 4 from the notch.
    func place(_ top: Top) {
        let notch = top.notch.upperBound - top.notch.lowerBound
        window.setFrame(CGRect(x: top.frame.minX + top.notch.lowerBound - 36, y: top.frame.maxY - 38,
                               width: notch + 72, height: 38), display: true)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        claude.frame = CGRect(x: 4, y: 5, width: 28, height: 28)
        antigravity.frame = CGRect(x: notch + 40, y: 5, width: 28, height: 28)
        CATransaction.commit()
    }

    func choose(claude: Bool, antigravity: Bool) {
        self.claude.isHidden = !claude
        self.antigravity.isHidden = !antigravity
    }

    /// Gone while the panel is open; back once the black has shrunk to the notch again.
    func hide(_ on: Bool) {
        guard let layer = window.contentView?.layer, layer.opacity != (on ? 0 : 1) else { return }
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = on ? layer.presentation()?.opacity ?? 1 : 0
        fade.duration = on ? 0.08 : 0.2
        fade.beginTime = on ? 0 : CACurrentMediaTime() + 0.2
        fade.fillMode = .backwards
        layer.opacity = on ? 0 : 1
        layer.add(fade, forKey: "hide")
    }

    func show(_ t: Terrarium, light: Bool) {
        // drawing the same again would still make macOS redraw this part of the screen
        let now = Date().timeIntervalSince1970
        var new: [AnyHashable] = [t.fresh, light, window.backingScaleFactor]
        for usage in [t.claude, t.antigravity] {
            let week: Double = usage?.week?.percent ?? -1, session: Double = usage?.session?.percent ?? -1
            new += [week, session, usage?.mood(now: now) ?? Mood.green] as [AnyHashable]
        }
        guard new != drawn else { return }
        drawn = new
        claude.show(t.claude, fresh: t.fresh, light: light, scale: window.backingScaleFactor)
        antigravity.show(t.antigravity, fresh: t.fresh, light: light, scale: window.backingScaleFactor)
    }
}
