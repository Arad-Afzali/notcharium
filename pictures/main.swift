// Makes the pictures in docs/ with the app's own drawing and sample numbers, without showing
// anything on the screen: pictures/make.sh. Also how the other MacBook sizes are looked at.
import AppKit
import WebKit

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
let app = NSApplication.shared
app.setActivationPolicy(.prohibited)

let now = Date().timeIntervalSince1970
struct Sample {
    var load: Load, claude: (Double, Double), antigravity: (Double, Double), heat = 0, degrees = 45.0, fans = [[0, 6800], [0, 6800]], swap = 0.0
    var state: [String: Any] {
        func usage(_ u: (Double, Double), _ session: Double, _ week: Double) -> [String: Any] {
            ["five_hour": ["pct": u.0, "resets": now + session * 3600], "seven_day": ["pct": u.1, "resets": now + week * 86400], "t": now]
        }
        return ["updated": now, "usage": usage(claude, 2.6, 3.4), "antigravity": usage(antigravity, 3.7, 4.2),
                "mac": ["heat": heat, "fans": fans, "swap": swap, "t": now]]
    }
    var data: Data { try! JSONSerialization.data(withJSONObject: state) }
}
let calm = Sample(load: Load(cpu: 34, gpu: 26, memory: 52), claude: (42, 38), antigravity: (18, 27))
let busy = Sample(load: Load(cpu: 88, gpu: 79, memory: 81, pressure: 1), claude: (81, 64), antigravity: (36, 45), heat: 2, degrees: 84, fans: [[3900, 6800], [4100, 6800]], swap: 3.1)
let fast = Sample(load: calm.load, claude: (81, 64), antigravity: (36, 27))

func screen(_ width: CGFloat, _ height: CGFloat, _ notch: CGFloat, _ depth: CGFloat) -> Top {
    Top(frame: CGRect(x: 0, y: 0, width: width, height: height), bar: depth + 1, notch: (width - notch) / 2...(width + notch) / 2, depth: depth)
}

func wait(_ seconds: Double, until done: () -> Bool = { false }) {
    let end = Date() + seconds
    while !done() && Date() < end { RunLoop.main.run(until: Date() + 0.02) }
}

/// The top of a screen, at two pixels a point.
func picture(_ top: Top, _ sample: Sample, open: Bool, high: CGFloat, style: Options.Style = .rings, moment: Double = 0.15) -> NSBitmapImageRep {
    let W = Int(top.frame.width) * 2, H = Int(high) * 2
    let c = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
    c.scaleBy(x: 2, y: 2)
    // a made-up desktop: a dark wallpaper and a few menu words
    let wallpaper = CGGradient(colorsSpace: c.colorSpace!, colors: [Tone.color(0x1b1d33), Tone.color(0x2a2350), Tone.color(0x101321)] as CFArray, locations: [0, 0.55, 1])!
    c.drawLinearGradient(wallpaper, start: CGPoint(x: 0, y: high), end: CGPoint(x: top.frame.width, y: 0), options: [])
    NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
    var x: CGFloat = 22
    for (i, word) in ["Finder", "File", "Edit", "View", "Go", "Window", "Help"].enumerated() {
        let text = NSAttributedString(string: word, attributes: [.font: NSFont.systemFont(ofSize: 13, weight: i == 0 ? .bold : .medium), .foregroundColor: NSColor.white])
        text.draw(at: CGPoint(x: x, y: high - top.bar / 2 - text.size().height / 2))
        x += text.size().width + 20
    }
    let clock = NSAttributedString(string: "Tue 9:41", attributes: [.font: NSFont.systemFont(ofSize: 13, weight: .medium), .foregroundColor: NSColor.white])
    clock.draw(at: CGPoint(x: top.frame.width - clock.size().width - 16, y: high - top.bar / 2 - clock.size().height / 2))
    let icon = Icon.menuBar, white = NSImage(size: icon.size, flipped: false) { icon.draw(in: $0); NSColor.white.set(); $0.fill(using: .sourceAtop); return true }
    white.draw(in: CGRect(x: top.frame.width - clock.size().width - 52, y: high - top.bar / 2 - 9, width: 20, height: 18))

    // the colour is light: added to what is below, as macOS does with it
    let glow = Glow()
    glow.place(top)
    let (pixels, w, h) = glow.still(sample.load)
    let out = c.data!.assumingMemoryBound(to: UInt32.self)
    for y in 0..<min(H, Int(top.bar) * 2) {
        for x in 0..<W {
            let over = pixels[min(h - 1, y * h / (Int(top.bar) * 2)) * w + min(w - 1, x * w / W)], under = out[y * W + x], rest = 255 - (over >> 24)
            var sum: UInt32 = 0xff000000
            for shift: UInt32 in [0, 8, 16] { sum |= min(255, (over >> shift & 255) + (under >> shift & 255) * rest / 255) << shift }
            out[y * W + x] = sum
        }
    }

    if sample.fans[0][0] > 0 && !open {
        let ripples = Ripples()
        ripples.place(top)
        c.saveGState()
        c.translateBy(x: 0, y: high - top.bar)
        c.clip(to: CGRect(x: 0, y: 0, width: top.frame.width, height: top.bar))
        ripples.still(moment, heat: sample.degrees, light: false).render(in: c)
        c.restoreGState()
    }

    func black(_ r: CGRect, _ radius: CGFloat) {
        c.saveGState()
        c.clip(to: CGRect(x: 0, y: 0, width: top.frame.width, height: high))
        if open { c.setShadow(offset: CGSize(width: 0, height: -8), blur: 36, color: Tone.color(0, 0.5)) }
        c.addPath(CGPath(roundedRect: CGRect(x: r.minX, y: r.minY, width: r.width, height: r.height + radius * 2), cornerWidth: radius, cornerHeight: radius, transform: nil))
        c.setFillColor(.black)
        c.fillPath()
        c.restoreGState()
    }
    let up = high - top.frame.maxY   // from the screen's points to the picture's
    if open {
        let panel = Panel(), layout = Panel.Layout(top, widgets: 3)
        panel.place(top, widgets: 3)
        var state = Terrarium.panel(sample.data, settings: nil, load: sample.load, now: now)
        state["show"] = ["claude", "mac", "antigravity"]
        let shot = panel.still(state, wait: { wait($0, until: $1) })
        black(CGRect(x: panel.area.minX, y: high - layout.size.height, width: layout.size.width, height: layout.size.height), 34)
        shot.draw(in: layout.page.offsetBy(dx: panel.area.minX, dy: high - layout.size.height))
        let gear = panel.gear.image!, place = layout.gear.offsetBy(dx: panel.area.minX, dy: high - layout.size.height)
        let tinted = NSImage(size: gear.size, flipped: false) { gear.draw(in: $0); NSColor(cgColor: Tone.color(0x8a857c))!.set(); $0.fill(using: .sourceAtop); return true }
        tinted.draw(in: CGRect(x: place.midX - gear.size.width / 2, y: place.midY - gear.size.height / 2, width: gear.size.width, height: gear.size.height))
    } else {
        let usage = Terrarium(sample.data, now: now), corner = Corner()
        if style == .corner {
            corner.place(top)
            corner.show(usage, light: false, options: Options())
            c.saveGState()
            c.translateBy(x: corner.window.frame.minX, y: corner.window.frame.minY + up)
            corner.window.contentView!.layer!.render(in: c)
            c.restoreGState()
        }
        black(CGRect(x: top.notch.lowerBound, y: high - top.depth, width: top.notch.upperBound - top.notch.lowerBound, height: top.depth), 11 * top.scale)
        if style == .rings {
            let rings = Rings(), place = top.beside()
            rings.place(top)
            rings.show(usage, light: false)
            c.saveGState()
            c.translateBy(x: place.minX, y: place.minY + up)
            rings.window.contentView!.layer!.render(in: c)
            c.restoreGState()
        }
    }
    return NSBitmapImageRep(cgImage: c.makeImage()!)
}

func save(_ rep: NSBitmapImageRep, _ name: String) {
    try! rep.representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent(name + ".png"))
    print(name, rep.pixelsWide, "x", rep.pixelsHigh)
}

let mine = screen(1512, 982, 185, 32)
save(picture(mine, calm, open: false, high: 90), "bar")
save(picture(mine, busy, open: false, high: 90), "busy")
save(picture(mine, fast, open: false, high: 90, style: .corner), "corner")
save(picture(mine, calm, open: true, high: 370), "panel")

// every size under each other, for a look (not for the README)
for (name, top) in [("size-13", screen(1470, 956, 185, 32)), ("size-13-largest-text", screen(1024, 665, 128, 22)), ("size-15", screen(1710, 1107, 190, 32)),
                    ("size-16", screen(1728, 1117, 185, 32)), ("size-16-more-space", screen(2056, 1329, 220, 38))] {
    save(picture(top, calm, open: false, high: 60), name)
    save(picture(top, busy, open: false, high: 60), name + "-busy")
    save(picture(top, busy, open: true, high: 440), name + "-open")
}
