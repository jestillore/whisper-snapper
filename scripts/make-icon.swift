// Draws the Whisper Snapper logo: a red snapper snapping up a whisper (sound-wave bars)
// on a deep-navy macOS squircle.
//
// Usage: swift scripts/make-icon.swift <AppIcon.appiconset dir> <logo.png>
// Writes the app icon PNGs and Contents.json, plus a 1024 px logo.

import AppKit

let canvas: CGFloat = 1024

// MARK: - Palette

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

let backgroundTop = rgb(0x243B7A)
let backgroundBottom = rgb(0x0B1230)
let fishLight = rgb(0xFF8A65)
let fishDark = rgb(0xE53950)
let finColor = rgb(0xFF6F61)
let waveColor = rgb(0xE8F1FF)

// MARK: - Shapes (1024-point canvas, y up)

/// macOS app icon grid: 824 pt body centred on the canvas, ~185 pt corner radius.
let bodyRect = CGRect(x: 100, y: 100, width: 824, height: 824)

func squircle() -> CGPath {
    CGPath(roundedRect: bodyRect, cornerWidth: 185, cornerHeight: 185, transform: nil)
}

/// Fish facing left with its jaws open towards the sound waves.
func fishBody() -> CGPath {
    let p = CGMutablePath()
    p.move(to: CGPoint(x: 318, y: 556))                                   // upper jaw tip
    p.addCurve(to: CGPoint(x: 560, y: 700), control1: CGPoint(x: 372, y: 660), control2: CGPoint(x: 462, y: 708))
    p.addCurve(to: CGPoint(x: 728, y: 566), control1: CGPoint(x: 652, y: 694), control2: CGPoint(x: 704, y: 620))
    p.addLine(to: CGPoint(x: 838, y: 660))                                // tail, top lobe
    p.addQuadCurve(to: CGPoint(x: 796, y: 512), control: CGPoint(x: 800, y: 590))
    p.addQuadCurve(to: CGPoint(x: 838, y: 364), control: CGPoint(x: 800, y: 434))
    p.addLine(to: CGPoint(x: 728, y: 458))                                // tail, bottom lobe
    p.addCurve(to: CGPoint(x: 560, y: 330), control1: CGPoint(x: 704, y: 400), control2: CGPoint(x: 652, y: 334))
    p.addCurve(to: CGPoint(x: 326, y: 458), control1: CGPoint(x: 462, y: 326), control2: CGPoint(x: 368, y: 372))
    p.addLine(to: CGPoint(x: 420, y: 508))                                // corner of the mouth
    p.closeSubpath()
    return p
}

func dorsalFin() -> CGPath {
    let p = CGMutablePath()
    p.move(to: CGPoint(x: 470, y: 676))
    p.addCurve(to: CGPoint(x: 640, y: 770), control1: CGPoint(x: 520, y: 750), control2: CGPoint(x: 590, y: 780))
    p.addCurve(to: CGPoint(x: 668, y: 662), control1: CGPoint(x: 660, y: 740), control2: CGPoint(x: 668, y: 700))
    p.closeSubpath()
    return p
}

func pectoralFin() -> CGPath {
    let p = CGMutablePath()
    p.move(to: CGPoint(x: 520, y: 470))
    p.addQuadCurve(to: CGPoint(x: 610, y: 400), control: CGPoint(x: 560, y: 400))
    p.addQuadCurve(to: CGPoint(x: 560, y: 488), control: CGPoint(x: 600, y: 460))
    p.closeSubpath()
    return p
}

/// Sound-wave bars in front of the mouth, fading as they get further away (a whisper).
let waveBars: [(x: CGFloat, height: CGFloat, alpha: CGFloat)] = [
    (172, 96, 0.45),
    (222, 196, 0.75),
    (272, 132, 1.0),
]

// MARK: - Drawing

func draw(in ctx: CGContext) {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!

    // Drop shadow under the squircle, as on other macOS icons.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 28, color: rgb(0x000000, 0.35))
    ctx.addPath(squircle())
    ctx.setFillColor(backgroundBottom)
    ctx.fillPath()
    ctx.restoreGState()

    // Background gradient + soft highlight.
    ctx.saveGState()
    ctx.addPath(squircle())
    ctx.clip()
    let bg = CGGradient(colorsSpace: space, colors: [backgroundTop, backgroundBottom] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(bg, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
    let glow = CGGradient(colorsSpace: space, colors: [rgb(0x5B8CFF, 0.35), rgb(0x5B8CFF, 0)] as CFArray, locations: [0, 1])!
    ctx.drawRadialGradient(glow, startCenter: CGPoint(x: 380, y: 620), startRadius: 0,
                           endCenter: CGPoint(x: 380, y: 620), endRadius: 460, options: [])
    ctx.restoreGState()

    // Sound waves.
    for bar in waveBars {
        let rect = CGRect(x: bar.x, y: 508 - bar.height / 2, width: 30, height: bar.height)
        ctx.addPath(CGPath(roundedRect: rect, cornerWidth: 15, cornerHeight: 15, transform: nil))
        ctx.setFillColor(waveColor.copy(alpha: bar.alpha)!)
        ctx.fillPath()
    }

    // Fins behind the body.
    ctx.addPath(dorsalFin())
    ctx.setFillColor(finColor)
    ctx.fillPath()

    // Body with a top-to-bottom coral gradient and a faint shadow for depth.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -8), blur: 18, color: rgb(0x000000, 0.35))
    ctx.addPath(fishBody())
    ctx.setFillColor(fishDark)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(fishBody())
    ctx.clip()
    let body = CGGradient(colorsSpace: space, colors: [fishLight, fishDark] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(body, start: CGPoint(x: 512, y: 700), end: CGPoint(x: 512, y: 330), options: [])
    // Gill line.
    let gill = CGMutablePath()
    gill.move(to: CGPoint(x: 492, y: 640))
    gill.addQuadCurve(to: CGPoint(x: 492, y: 392), control: CGPoint(x: 540, y: 516))
    ctx.addPath(gill)
    ctx.setStrokeColor(rgb(0xB0203A, 0.55))
    ctx.setLineWidth(14)
    ctx.setLineCap(.round)
    ctx.strokePath()
    ctx.restoreGState()

    ctx.addPath(pectoralFin())
    ctx.setFillColor(rgb(0xFFB199, 0.9))
    ctx.fillPath()

    // Eye.
    ctx.setFillColor(rgb(0xFFFFFF))
    ctx.fillEllipse(in: CGRect(x: 398, y: 574, width: 58, height: 58))
    ctx.setFillColor(rgb(0x0B1230))
    ctx.fillEllipse(in: CGRect(x: 414, y: 586, width: 32, height: 32))
    ctx.setFillColor(rgb(0xFFFFFF))
    ctx.fillEllipse(in: CGRect(x: 428, y: 604, width: 10, height: 10))
}

func renderPNG(pixels: Int, to url: URL) throws {
    guard let ctx = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                              space: CGColorSpace(name: CGColorSpace.sRGB)!,
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
        throw NSError(domain: "make-icon", code: 1)
    }
    ctx.interpolationQuality = .high
    ctx.setAllowsAntialiasing(true)
    ctx.scaleBy(x: CGFloat(pixels) / canvas, y: CGFloat(pixels) / canvas)
    draw(in: ctx)
    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    try rep.representation(using: .png, properties: [:])!.write(to: url)
}

// MARK: - Main

let args = CommandLine.arguments
guard args.count == 3 else {
    FileHandle.standardError.write("usage: swift make-icon.swift <AppIcon.appiconset dir> <logo.png>\n".data(using: .utf8)!)
    exit(2)
}
let outDir = URL(fileURLWithPath: args[1], isDirectory: true)
try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

var images: [[String: String]] = []
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        try renderPNG(pixels: points * scale, to: outDir.appendingPathComponent(name))
        images.append(["idiom": "mac", "size": "\(points)x\(points)", "scale": "\(scale)x", "filename": name])
    }
}
let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
let json = try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
try json.write(to: outDir.appendingPathComponent("Contents.json"))

let logoURL = URL(fileURLWithPath: args[2])
try FileManager.default.createDirectory(at: logoURL.deletingLastPathComponent(), withIntermediateDirectories: true)
try renderPNG(pixels: 1024, to: logoURL)
print("Wrote \(images.count) icon images to \(outDir.path) and \(logoURL.path)")
