// Draws the app's icon into the folder given: a dark screen with the notch, the three colours
// along its top edge, and the two usage rings in one. icon/build.sh turns it into AppIcon.icns.
import AppKit

func color(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha)
}
func draw(_ c: CGContext) {   // on 1024 x 1024, from the bottom left
    let body = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 186, cornerHeight: 186, transform: nil)
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: color(0, 0.35))
    c.addPath(body); c.setFillColor(color(0x14161c)); c.fillPath()
    c.restoreGState()
    c.saveGState()
    c.addPath(body); c.clip()
    c.drawLinearGradient(CGGradient(colorsSpace: space, colors: [color(0x272b36), color(0x0c0d11)] as CFArray, locations: [0, 1])!,
                         start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
    // light from the top: CPU, memory, GPU
    c.setBlendMode(.plusLighter)
    for (x, hex, r) in [(150.0, 0x6cc070, 430.0), (512, 0x6fb6e8, 400), (874, 0xa58ae6, 430)] as [(CGFloat, Int, CGFloat)] {
        let stops = stride(from: 0.0, through: 1, by: 0.1).map { CGFloat($0) }
        let g = CGGradient(colorsSpace: space, colors: stops.map { color(hex, 0.85 * pow(1 - $0, 2.2)) } as CFArray, locations: stops)!
        c.drawRadialGradient(g, startCenter: CGPoint(x: x, y: 940), startRadius: 0, endCenter: CGPoint(x: x, y: 940), endRadius: r, options: [])
    }
    c.setBlendMode(.normal)
    c.addPath(CGPath(roundedRect: CGRect(x: 352, y: 790, width: 320, height: 200), cornerWidth: 52, cornerHeight: 52, transform: nil))
    c.setFillColor(color(0x000000)); c.fillPath()
    // the rings: week outside, session inside, open at the bottom
    c.setLineCap(.round)
    let from = CGFloat.pi * 1.25, sweep = CGFloat.pi * 1.5, middle = CGPoint(x: 512, y: 440)
    for (radius, width, hex, share) in [(218.0, 58.0, 0x6fb6e8, 0.68), (134, 54, 0x6cc070, 0.42)] as [(CGFloat, CGFloat, Int, CGFloat)] {
        c.setLineWidth(width)
        c.setStrokeColor(color(hex, 0.17))
        c.addArc(center: middle, radius: radius, startAngle: from, endAngle: from - sweep, clockwise: true); c.strokePath()
        c.setStrokeColor(color(hex))
        c.addArc(center: middle, radius: radius, startAngle: from, endAngle: from - sweep * share, clockwise: true); c.strokePath()
    }
    c.restoreGState()
}
let folder = URL(fileURLWithPath: CommandLine.arguments[1])
for (points, scale) in [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)] {
    let size = points * scale
    let c = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)
    draw(c)
    let png = NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!
    try! png.write(to: folder.appendingPathComponent("icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"))
}
