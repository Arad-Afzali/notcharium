import AppKit

/// CPU, GPU and memory as soft colour behind the menu bar's words. CPU comes in from
/// the left corner, GPU from the right, and memory spreads from the notch to both sides.
final class Glow {
    let window = ClearWindow(level: Glow.behind)
    static let behind = 23    // behind the menu bar and its words
    static let between = 24   // ordered front: before the black of full screen, behind the words
    private let root = CALayer(), fade = CAGradientLayer()
    private let cpu = CAGradientLayer(), gpu = CAGradientLayer(), left = CAGradientLayer(), right = CAGradientLayer()
    private var shown = Load()

    init() {
        let view = NSView()
        view.layer = root
        view.wantsLayer = true
        window.contentView = view
        // strongest along the top edge
        fade.colors = [1, 0.27, 0.012].map { CGColor(gray: 0, alpha: $0) }
        fade.locations = [0, 0.45, 1]
        fade.startPoint = CGPoint(x: 0.5, y: 1)
        fade.endPoint = CGPoint(x: 0.5, y: 0)
        root.mask = fade
        for layer in [cpu, gpu, left, right] { root.addSublayer(layer) }
        for layer in [gpu, left] {   // these two run from right to left
            layer.startPoint = CGPoint(x: 1, y: 0.5)
            layer.endPoint = CGPoint(x: 0, y: 0.5)
        }
        for layer in [cpu, right] {
            layer.startPoint = CGPoint(x: 0, y: 0.5)
            layer.endPoint = CGPoint(x: 1, y: 0.5)
        }
    }

    func place(_ top: Top) {
        let w = top.frame.width, h = top.bar, quarter = w / 4
        window.setFrame(CGRect(x: top.frame.minX, y: top.frame.maxY - h, width: w, height: h), display: true)
        quietly {
            fade.frame = CGRect(x: 0, y: 0, width: w, height: h)
            cpu.frame = CGRect(x: 0, y: 0, width: quarter, height: h)
            gpu.frame = CGRect(x: w - quarter, y: 0, width: quarter, height: h)
            left.frame = CGRect(x: quarter, y: 0, width: top.notch.lowerBound - quarter, height: h)
            right.frame = CGRect(x: top.notch.upperBound, y: 0, width: w - quarter - top.notch.upperBound, height: h)
        }
        show(shown, slowly: false)
    }

    func show(_ load: Load, slowly: Bool = true) {
        shown = load
        for (layer, value, color) in [(cpu, load.cpu, Tone.cpu(load.cpu)), (gpu, load.gpu, Tone.gpu(load.gpu)),
                                      (left, load.memory, Tone.memory(load.pressure)),
                                      (right, load.memory, Tone.memory(load.pressure))] {
            let (locations, colors) = Glow.stops(value, color)
            if slowly && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                for (key, to) in [("locations", locations as Any), ("colors", colors as Any)] {
                    let a = CABasicAnimation(keyPath: key)
                    a.fromValue = layer.presentation()?.value(forKey: key) ?? layer.value(forKey: key)
                    a.toValue = to
                    a.duration = 0.55
                    a.timingFunction = CAMediaTimingFunction(name: .easeOut)
                    layer.add(a, forKey: key)
                }
            }
            quietly { layer.locations = locations; layer.colors = colors }
        }
    }

    /// Strong for most of its length, then a soft end over the last fifth (never less
    /// than 12 of the 100 percent) that reaches zero exactly at the number.
    static func stops(_ percent: Double, _ color: CGColor) -> ([NSNumber], [CGColor]) {
        let p = min(100, max(0, percent)), end = p / 100, soft = min(end, max(0.12, end * 0.22))
        let strength = min(1, p / 5) * 0.66
        let at = [0, end - soft, end - soft * 0.62, end - soft * 0.3, end]
        return (at.map { NSNumber(value: $0) },
                [1, 0.92, 0.68, 0.24, 0].map { color.copy(alpha: strength * $0)! })
    }

    private func quietly(_ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }
}
