// Draws the app's icon into the folder given: the notch in memory's blue, between CPU's green
// and GPU's purple. icon/build.sh turns it into AppIcon.icns.
import AppKit

func color(_ hex: Int, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha)
}
func draw(_ c: CGContext) {   // on 1024 x 1024, from the bottom left
    let body = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 186, cornerHeight: 186, transform: nil)
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: color(0, 0.35))
    c.addPath(body)
    c.setFillColor(color(0x14161c))
    c.fillPath()
    c.restoreGState()
    c.setLineWidth(80)
    c.setLineCap(.round)
    let top: CGFloat = 644
    for (x, hex) in [(212, 0x6cc070), (812, 0xa58ae6)] as [(CGFloat, Int)] {
        c.setStrokeColor(color(hex))
        c.move(to: CGPoint(x: x, y: top))
        c.addLine(to: CGPoint(x: x, y: 502))
        c.strokePath()
    }
    c.setStrokeColor(color(0x6fb6e8))
    c.move(to: CGPoint(x: 392, y: top))
    c.addArc(tangent1End: CGPoint(x: 392, y: 380), tangent2End: CGPoint(x: 512, y: 380), radius: 110)
    c.addArc(tangent1End: CGPoint(x: 632, y: 380), tangent2End: CGPoint(x: 632, y: top), radius: 110)
    c.addLine(to: CGPoint(x: 632, y: top))
    c.strokePath()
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
