// SystemPulse logo generator.
// Usage: swift icon.swift <out-dir>
//   -> <out-dir>/icon_1024.png  (app icon, macOS grid)
//   -> <out-dir>/logo.png       (wordmark banner for README)
import AppKit

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

func gradient(_ colors: [CGColor], _ locs: [CGFloat]? = nil) -> CGGradient {
    CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: locs)!
}

func makeContext(_ w: Int, _ h: Int) -> CGContext {
    CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
              space: CGColorSpace(name: CGColorSpace.sRGB)!,
              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
}

func save(_ ctx: CGContext, _ path: String) {
    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}

/// Draws the SystemPulse icon into a square `r` (r is the full 1024-style canvas; body uses the macOS 824/1024 grid).
func drawIcon(_ ctx: CGContext, _ r: CGRect) {
    let s = r.width / 1024
    func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * s, y: r.minY + y * s) }

    let body = CGRect(x: r.minX + 100 * s, y: r.minY + 100 * s, width: 824 * s, height: 824 * s)
    let shape = CGPath(roundedRect: body, cornerWidth: 185 * s, cornerHeight: 185 * s, transform: nil)

    // Drop shadow
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12 * s), blur: 30 * s, color: rgb(0x000000, 0.45))
    ctx.addPath(shape); ctx.setFillColor(rgb(0x070A14)); ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(shape); ctx.clip()

    // Background: deep navy with aurora glows
    ctx.drawLinearGradient(gradient([rgb(0x141A33), rgb(0x070912)]),
                           start: P(512, 924), end: P(512, 100), options: [])
    ctx.drawRadialGradient(gradient([rgb(0x22E3FF, 0.30), rgb(0x22E3FF, 0)]),
                           startCenter: P(250, 820), startRadius: 0, endCenter: P(250, 820), endRadius: 520 * s, options: [])
    ctx.drawRadialGradient(gradient([rgb(0xA855F7, 0.30), rgb(0xA855F7, 0)]),
                           startCenter: P(820, 200), startRadius: 0, endCenter: P(820, 200), endRadius: 560 * s, options: [])

    // Oscilloscope grid
    ctx.setLineWidth(2 * s)
    ctx.setStrokeColor(rgb(0xFFFFFF, 0.055))
    for i in stride(from: 100 + 103, to: 924, by: 103) {
        ctx.move(to: P(CGFloat(i), 100)); ctx.addLine(to: P(CGFloat(i), 924))
        ctx.move(to: P(100, CGFloat(i))); ctx.addLine(to: P(924, CGFloat(i)))
    }
    ctx.strokePath()

    // Pulse line
    let pts: [(CGFloat, CGFloat)] = [(60, 470), (330, 470), (390, 560), (450, 470), (500, 470),
                                     (560, 790), (640, 230), (700, 540), (735, 470), (964, 470)]
    let line = CGMutablePath()
    line.move(to: P(pts[0].0, pts[0].1))
    for p in pts.dropFirst() { line.addLine(to: P(p.0, p.1)) }
    let stroked = line.copy(strokingWithWidth: 46 * s, lineCap: .round, lineJoin: .round, miterLimit: 10)
    let pulseGrad = gradient([rgb(0x22E3FF), rgb(0x4F7BFF), rgb(0xC06BFF)], [0, 0.55, 1])

    // glow
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: 60 * s, color: rgb(0x38BDF8, 0.95))
    ctx.addPath(stroked); ctx.setFillColor(rgb(0x4F7BFF, 0.9)); ctx.fillPath()
    ctx.restoreGState()
    // gradient stroke
    ctx.saveGState()
    ctx.addPath(stroked); ctx.clip()
    ctx.drawLinearGradient(pulseGrad, start: P(100, 512), end: P(924, 512), options: [])
    ctx.restoreGState()
    // bright core
    ctx.saveGState()
    ctx.addPath(line.copy(strokingWithWidth: 12 * s, lineCap: .round, lineJoin: .round, miterLimit: 10))
    ctx.setFillColor(rgb(0xFFFFFF, 0.55)); ctx.fillPath()
    ctx.restoreGState()

    ctx.restoreGState()

    // Inner rim highlight
    ctx.saveGState()
    ctx.addPath(CGPath(roundedRect: body.insetBy(dx: 2 * s, dy: 2 * s), cornerWidth: 183 * s, cornerHeight: 183 * s, transform: nil))
    ctx.setLineWidth(4 * s); ctx.setStrokeColor(rgb(0xFFFFFF, 0.12)); ctx.strokePath()
    ctx.restoreGState()
}

let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."

// 1) App icon
let iconCtx = makeContext(1024, 1024)
drawIcon(iconCtx, CGRect(x: 0, y: 0, width: 1024, height: 1024))
save(iconCtx, outDir + "/icon_1024.png")

// 2) Wordmark banner
let W = 1600, H = 520
let b = makeContext(W, H)
let banner = CGPath(roundedRect: CGRect(x: 0, y: 0, width: W, height: H), cornerWidth: 48, cornerHeight: 48, transform: nil)
b.addPath(banner); b.clip()
b.drawLinearGradient(gradient([rgb(0x10152A), rgb(0x06080F)]), start: CGPoint(x: 0, y: CGFloat(H)), end: CGPoint(x: CGFloat(W), y: 0), options: [])
b.drawRadialGradient(gradient([rgb(0x22E3FF, 0.16), rgb(0x22E3FF, 0)]), startCenter: CGPoint(x: 260, y: 420), startRadius: 0,
                     endCenter: CGPoint(x: 260, y: 420), endRadius: 600, options: [])
b.drawRadialGradient(gradient([rgb(0xA855F7, 0.16), rgb(0xA855F7, 0)]), startCenter: CGPoint(x: 1400, y: 80), startRadius: 0,
                     endCenter: CGPoint(x: 1400, y: 80), endRadius: 700, options: [])
drawIcon(b, CGRect(x: 40, y: 30, width: 460, height: 460))

NSGraphicsContext.current = NSGraphicsContext(cgContext: b, flipped: false)
func rounded(_ size: CGFloat, _ weight: NSFont.Weight) -> NSFont {
    let f = NSFont.systemFont(ofSize: size, weight: weight)
    return NSFont(descriptor: f.fontDescriptor.withDesign(.rounded) ?? f.fontDescriptor, size: size) ?? f
}
let title = NSMutableAttributedString(string: "System", attributes: [.font: rounded(138, .bold), .foregroundColor: NSColor.white])
title.append(NSAttributedString(string: "Pulse", attributes: [
    .font: rounded(138, .bold),
    .foregroundColor: NSColor(srgbRed: 0x5E / 255, green: 0xC8 / 255, blue: 1, alpha: 1)]))
title.draw(at: CGPoint(x: 540, y: 240))
NSAttributedString(string: "System monitor for macOS", attributes: [
    .font: rounded(52, .medium), .foregroundColor: NSColor(white: 1, alpha: 0.55), .kern: 1.0,
]).draw(at: CGPoint(x: 546, y: 150))
save(b, outDir + "/logo.png")
print("ok")
