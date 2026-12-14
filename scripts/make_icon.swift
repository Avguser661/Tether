// Draws DroidMirror's app icon in the macOS Liquid Glass style (Tahoe / Golden Gate)
// and writes Support/AppIcon-1024.png + Support/AppIcon.icns.
// Usage (from the project root):  swift scripts/make_icon.swift
import AppKit

let canvas: CGFloat = 1024
let outDir = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Support")

// MARK: - Helpers

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha)
}

func white(_ a: CGFloat) -> CGColor { CGColor(srgbRed: 1, green: 1, blue: 1, alpha: a) }
func black(_ a: CGFloat) -> CGColor { CGColor(srgbRed: 0, green: 0, blue: 0, alpha: a) }

func gradient(_ colors: [CGColor], _ locations: [CGFloat]? = nil) -> CGGradient {
    CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: colors as CFArray, locations: locations)!
}

/// Apple-style continuous-corner rounded rectangle: straight edges joined by
/// superellipse corners, so curvature eases in instead of jumping like a circular arc.
func squircle(_ r: CGRect, corner cs: CGFloat = 262, exponent n: CGFloat = 3.1) -> CGPath {
    let path = CGMutablePath()
    // (corner centre, start angle) for each corner, counter-clockwise from bottom-right.
    let corners: [(CGPoint, CGFloat)] = [
        (CGPoint(x: r.maxX - cs, y: r.minY + cs), -.pi / 2),
        (CGPoint(x: r.maxX - cs, y: r.maxY - cs), 0),
        (CGPoint(x: r.minX + cs, y: r.maxY - cs), .pi / 2),
        (CGPoint(x: r.minX + cs, y: r.minY + cs), .pi),
    ]
    let steps = 180
    for (ci, (centre, start)) in corners.enumerated() {
        for i in 0...steps {
            let t = start + CGFloat(i) / CGFloat(steps) * (.pi / 2)
            let c = cos(t), s = sin(t)
            let pt = CGPoint(x: centre.x + cs * copysign(pow(abs(c), 2 / n), c),
                             y: centre.y + cs * copysign(pow(abs(s), 2 / n), s))
            (ci == 0 && i == 0) ? path.move(to: pt) : path.addLine(to: pt)
        }
    }
    path.closeSubpath()
    return path
}

func rounded(_ r: CGRect, _ radius: CGFloat) -> CGPath {
    CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

/// Fills `path` with a linear gradient between two points.
func fill(_ ctx: CGContext, _ path: CGPath, _ g: CGGradient, from a: CGPoint, to b: CGPoint) {
    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    ctx.drawLinearGradient(g, start: a, end: b, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    ctx.restoreGState()
}

/// Liquid Glass rim: a bright specular edge at the top-left fading to a faint one bottom-right.
func glassRim(_ ctx: CGContext, _ path: CGPath, in r: CGRect, width: CGFloat) {
    ctx.saveGState()
    ctx.addPath(path)
    ctx.setLineWidth(width)
    ctx.replacePathWithStrokedPath()
    ctx.clip()
    ctx.drawLinearGradient(
        gradient([white(0.95), white(0.35), white(0.12), white(0.55)], [0, 0.35, 0.7, 1]),
        start: CGPoint(x: r.minX, y: r.maxY), end: CGPoint(x: r.maxX, y: r.minY), options: [])
    ctx.restoreGState()
}

// MARK: - Layout (macOS icon grid: 824 pt body inset 100 pt on a 1024 canvas)

let body = CGRect(x: 100, y: 100, width: 824, height: 824)
let window = CGRect(x: 318, y: 404, width: 504, height: 372)   // Mac window, back layer
let phone = CGRect(x: 206, y: 186, width: 262, height: 520)    // phone, front layer

// Brand palette: Android-ish green into a deep teal-blue.
let bgTop: UInt32 = 0x5EEA9A
let bgMid: UInt32 = 0x17C29A
let bgBottom: UInt32 = 0x0A6E8C

func drawIcon(_ ctx: CGContext) {
    let tile = squircle(body)

    // Tile drop shadow (as macOS draws under every app icon).
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 26, color: black(0.30))
    ctx.addPath(tile)
    ctx.setFillColor(rgb(bgMid))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(tile)
    ctx.clip()

    // Background: bright diagonal gradient + soft top-left light.
    ctx.drawLinearGradient(gradient([rgb(bgTop), rgb(bgMid), rgb(bgBottom)], [0, 0.5, 1]),
                           start: CGPoint(x: body.minX, y: body.maxY),
                           end: CGPoint(x: body.maxX, y: body.minY), options: [])
    ctx.drawRadialGradient(gradient([white(0.38), white(0)]),
                           startCenter: CGPoint(x: 260, y: 860), startRadius: 0,
                           endCenter: CGPoint(x: 260, y: 860), endRadius: 520, options: [])

    drawWindow(ctx)
    drawPhone(ctx)

    ctx.restoreGState()

    // Hairline edge so the tile stays crisp on light backgrounds.
    ctx.addPath(tile)
    ctx.setStrokeColor(black(0.10))
    ctx.setLineWidth(2)
    ctx.strokePath()
}

/// Back layer: a frosted-glass Mac window showing the mirrored phone screen.
func drawWindow(_ ctx: CGContext) {
    let path = rounded(window, 56)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 30, color: rgb(0x053B48, 0.30))
    ctx.addPath(path)
    ctx.setFillColor(white(0.20))
    ctx.fillPath()
    ctx.restoreGState()

    // Frosted body: brighter at the top, like light passing through glass.
    fill(ctx, path, gradient([white(0.42), white(0.16)]),
         from: CGPoint(x: 0, y: window.maxY), to: CGPoint(x: 0, y: window.minY))
    glassRim(ctx, path, in: window, width: 5)

    // Traffic lights.
    let dotY = window.maxY - 46
    for (i, hex) in [UInt32(0xFF6159), 0xFFBD2E, 0x28C941].enumerated() {
        let x = window.minX + 44 + CGFloat(i) * 36
        ctx.setFillColor(rgb(hex, 0.95))
        ctx.fillEllipse(in: CGRect(x: x - 11, y: dotY - 11, width: 22, height: 22))
    }

    // The mirrored phone screen inside the window.
    let mirror = CGRect(x: window.maxX - 196, y: window.minY + 40, width: 140, height: 268)
    let mirrorPath = rounded(mirror, 30)
    fill(ctx, mirrorPath, gradient([white(0.92), white(0.70)]),
         from: CGPoint(x: 0, y: mirror.maxY), to: CGPoint(x: 0, y: mirror.minY))
    screenContent(ctx, in: mirror.insetBy(dx: 10, dy: 10), radius: 22, scale: 0.54)
}

/// Front layer: a glass Android phone.
func drawPhone(_ ctx: CGContext) {
    let frame = rounded(phone, 62)

    // Lift it off the window with a soft, slightly tinted shadow.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -22), blur: 44, color: rgb(0x032A33, 0.45))
    ctx.addPath(frame)
    ctx.setFillColor(white(1))
    ctx.fillPath()
    ctx.restoreGState()

    // Solid glass body.
    fill(ctx, frame, gradient([white(1), rgb(0xE8F4F1)]),
         from: CGPoint(x: phone.minX, y: phone.maxY), to: CGPoint(x: phone.maxX, y: phone.minY))

    // Screen.
    let screen = phone.insetBy(dx: 11, dy: 11)
    screenContent(ctx, in: screen, radius: 52, scale: 1)

    // Punch-hole camera.
    ctx.setFillColor(rgb(0x0B2530))
    ctx.fillEllipse(in: CGRect(x: screen.midX - 10, y: screen.maxY - 40, width: 20, height: 20))
    ctx.setFillColor(white(0.35))
    ctx.fillEllipse(in: CGRect(x: screen.midX - 3, y: screen.maxY - 30, width: 6, height: 6))

    glassRim(ctx, frame, in: phone, width: 6)
}

/// Phone wallpaper: deep gradient, flowing bands, and a glass sheen.
func screenContent(_ ctx: CGContext, in r: CGRect, radius: CGFloat, scale: CGFloat) {
    let path = rounded(r, radius)
    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()

    ctx.drawLinearGradient(gradient([rgb(0x0C3B4A), rgb(0x06202E)]),
                           start: CGPoint(x: 0, y: r.maxY), end: CGPoint(x: 0, y: r.minY), options: [])

    // Three flowing bands, back to front.
    let bands: [(CGFloat, CGFloat, [CGColor])] = [
        (0.70, 0.52, [rgb(0x2AA7FF), rgb(0x5A6CFF)]),
        (0.50, 0.36, [rgb(0x1ED6A0), rgb(0x2AA7FF)]),
        (0.32, 0.20, [rgb(0x8CF5B8), rgb(0x2ED69C)]),
    ]
    for (left, right, colors) in bands {
        let p = CGMutablePath()
        let yL = r.minY + r.height * left
        let yR = r.minY + r.height * right
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.minX, y: yL))
        p.addCurve(to: CGPoint(x: r.maxX, y: yR),
                   control1: CGPoint(x: r.minX + r.width * 0.45, y: yL + 70 * scale),
                   control2: CGPoint(x: r.minX + r.width * 0.55, y: yR - 90 * scale))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        p.closeSubpath()
        fill(ctx, p, gradient(colors), from: CGPoint(x: r.minX, y: r.maxY), to: CGPoint(x: r.maxX, y: r.minY))
    }

    // Glass sheen across the upper half.
    let sheen = CGMutablePath()
    sheen.move(to: CGPoint(x: r.minX, y: r.maxY))
    sheen.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
    sheen.addLine(to: CGPoint(x: r.maxX, y: r.maxY - r.height * 0.18))
    sheen.addLine(to: CGPoint(x: r.minX, y: r.maxY - r.height * 0.42))
    sheen.closeSubpath()
    fill(ctx, sheen, gradient([white(0.16), white(0.02)]),
         from: CGPoint(x: 0, y: r.maxY), to: CGPoint(x: 0, y: r.maxY - r.height * 0.42))

    ctx.restoreGState()
}

// MARK: - Render & export

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(canvas), pixelsHigh: Int(canvas),
                           bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                           colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext
ctx.setShouldAntialias(true)
ctx.interpolationQuality = .high
drawIcon(ctx)
NSGraphicsContext.restoreGraphicsState()

let master = outDir.appendingPathComponent("AppIcon-1024.png")
try! rep.representation(using: .png, properties: [:])!.write(to: master)

let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try! FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

func run(_ path: String, _ args: [String]) {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: path)
    p.arguments = args
    p.standardOutput = FileHandle.nullDevice
    try! p.run()
    p.waitUntilExit()
    precondition(p.terminationStatus == 0, "\(path) failed")
}

for base in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let px = base * scale
        let name = scale == 1 ? "icon_\(base)x\(base).png" : "icon_\(base)x\(base)@2x.png"
        run("/usr/bin/sips", ["-z", "\(px)", "\(px)", master.path, "--out", iconset.appendingPathComponent(name).path])
    }
}
run("/usr/bin/iconutil", ["-c", "icns", iconset.path, "-o", outDir.appendingPathComponent("AppIcon.icns").path])
print("Wrote \(master.path) and AppIcon.icns")
