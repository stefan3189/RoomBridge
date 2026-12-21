// Draws the RoomBridge icon from scratch: three speakers standing on one bridge.
// Original artwork; no SF Symbols, fonts, stock images or third-party logos.
// Usage: swift scripts/make-icon.swift <output.iconset>

import AppKit

var shadowScale: CGFloat = 1
let space = CGColorSpace(name: CGColorSpace.sRGB)!
func hex(_ v: Int, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: space, components: [CGFloat(v >> 16 & 255)/255, CGFloat(v >> 8 & 255)/255, CGFloat(v & 255)/255, a])!
}
func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
let tilePath = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 186, cornerHeight: 186, transform: nil)

extension CGContext {
    func saved(_ f: () -> Void) { saveGState(); f(); restoreGState() }
    func linear(_ c: [CGColor], _ a: CGPoint, _ b: CGPoint) {
        drawLinearGradient(CGGradient(colorsSpace: space, colors: c as CFArray, locations: nil)!, start: a, end: b,
                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }
    func radial(_ c: [CGColor], _ p: CGPoint, _ r: CGFloat) {
        drawRadialGradient(CGGradient(colorsSpace: space, colors: c as CFArray, locations: nil)!, startCenter: p, startRadius: 0,
                           endCenter: p, endRadius: r, options: [])
    }
    func fill(_ p: CGPath, _ c: [CGColor], _ a: CGPoint, _ b: CGPoint, shadow: CGFloat = 0) {
        if shadow > 0 { saved { setShadow(offset: CGSize(width: 0, height: -shadow * 0.4 * shadowScale), blur: shadow * shadowScale, color: hex(0, 0.35)); addPath(p); setFillColor(c[0]); fillPath() } }
        saved { addPath(p); clip(); linear(c, a, b) }
    }
}
func door(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGPath {
    let p = CGMutablePath()
    p.move(to: pt(x - w/2, y)); p.addLine(to: pt(x - w/2, y + h - w/2))
    p.addArc(center: pt(x, y + h - w/2), radius: w/2, startAngle: .pi, endAngle: 0, clockwise: true)
    p.addLine(to: pt(x + w/2, y)); p.closeSubpath()
    return p
}
func circle(_ c: CGPoint, _ r: CGFloat) -> CGPath { CGPath(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2*r, height: 2*r), transform: nil) }

func drawIcon(_ c: CGContext, small: Bool) {
    c.linear([hex(0xFF9466), hex(0xE0335F)], pt(300, 924), pt(724, 100))
    let cream = [hex(0xFFFFFF), hex(0xFFDCD2)]
    for (x, w, h) in [(268.0, 172.0, 262.0), (756.0, 172.0, 262.0), (512.0, 232.0, 400.0)] {
        let box = CGPath(roundedRect: CGRect(x: x - w/2, y: 400, width: w, height: h), cornerWidth: w * 0.22, cornerHeight: w * 0.22, transform: nil)
        let woofer = pt(x, 400 + h * (small ? 0.5 : 0.40)), tweeter = pt(x, 400 + h * 0.79)
        c.fill(box, cream, pt(x, 400 + h), pt(x, 400), shadow: 28)
        c.fill(circle(woofer, w * (small ? 0.36 : 0.33)), [hex(0x5A1238), hex(0x8E1D4B)], pt(x, woofer.y + w/3), pt(x, woofer.y - w/3))
        if small { continue }   // these details blur at 16 and 32 pixels
        c.fill(circle(woofer, w * 0.13), [hex(0xFF9466), hex(0xE0335F)], pt(x, woofer.y + 30), pt(x, woofer.y - 30))
        c.fill(circle(tweeter, w * 0.12), [hex(0x5A1238), hex(0x8E1D4B)], pt(x, tweeter.y + 28), pt(x, tweeter.y - 28))
    }
    let b = CGMutablePath()
    b.addRect(CGRect(x: 100, y: 100, width: 824, height: 318))
    for x in [268.0, 512.0, 756.0] { b.addPath(door(x, 100, 180, 250)) }
    c.saved {
        c.setShadow(offset: CGSize(width: 0, height: 8 * shadowScale), blur: 24 * shadowScale, color: hex(0, 0.3))
        c.beginTransparencyLayer(auxiliaryInfo: nil)
        c.addPath(b); c.clip(using: .evenOdd); c.linear(cream, pt(512, 418), pt(512, 100))
        c.endTransparencyLayer()
    }
}

func png(_ px: Int) -> Data {
    let c = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let scale = CGFloat(px) / 1024
    c.scaleBy(x: scale, y: scale)
    c.saved {
        // Shadows ignore the scale of the context, so scale them here.
        c.setShadow(offset: CGSize(width: 0, height: -10 * scale), blur: 24 * scale, color: hex(0, 0.3))
        c.addPath(tilePath); c.setFillColor(hex(0xE8565F)); c.fillPath()
    }
    c.saved { c.addPath(tilePath); c.clip(); shadowScale = scale; drawIcon(c, small: px <= 32) }
    return NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!
}

let dir = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    try png(size).write(to: dir.appendingPathComponent("icon_\(size)x\(size).png"))
    try png(size * 2).write(to: dir.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
