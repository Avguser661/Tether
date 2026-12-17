// Draws Tether's minimal app icon: a phone stepping out of a Mac window, in white on green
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

// MARK: - Layout (macOS icon grid: 824 pt body inset 100 pt on a 1024 canvas)
//
// Deliberately minimal: one colour field and one white glyph. macOS builds the
// Dark, Tinted and Clear looks of a flat icon from its brightness, so a bright
// glyph on a mid-tone field is what survives tinting cleanly. Fine detail, small
// coloured parts and several overlapping translucent layers turn to mud.

let body = CGRect(x: 100, y: 100, width: 824, height: 824)
let window = CGRect(x: 180, y: 360, width: 664, height: 440)   // Mac window, drawn as an outline
let phone = CGRect(x: 398, y: 186, width: 228, height: 440)    // phone stepping out of it
let phoneRadius: CGFloat = 58

let bgTop: UInt32 = 0x14B88A
let bgBottom: UInt32 = 0x065F56

func drawIcon(_ ctx: CGContext) {
    let tile = squircle(body)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 26, color: black(0.28))
    ctx.addPath(tile)
    ctx.setFillColor(rgb(bgBottom))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(tile)
    ctx.clip()

    // Background: a quiet vertical gradient with a soft top light, nothing else.
    ctx.drawLinearGradient(gradient([rgb(bgTop), rgb(bgBottom)]),
                           start: CGPoint(x: 0, y: body.maxY), end: CGPoint(x: 0, y: body.minY), options: [])
    ctx.drawRadialGradient(gradient([white(0.22), white(0)]),
                           startCenter: CGPoint(x: 512, y: 960), startRadius: 0,
                           endCenter: CGPoint(x: 512, y: 960), endRadius: 620, options: [])

    // The Mac window: a white outline with its three title-bar dots.
    ctx.addPath(rounded(window.insetBy(dx: 14, dy: 14), 70))
    ctx.setStrokeColor(white(1))
    ctx.setLineWidth(28)
    ctx.strokePath()
    ctx.setFillColor(white(0.9))
    for i in 0..<3 {
        ctx.fillEllipse(in: CGRect(x: window.minX + 62 + CGFloat(i) * 46, y: window.maxY - 86, width: 28, height: 28))
    }

    // The phone: one solid white shape stepping out through the bottom of the window.
    let front = rounded(phone, phoneRadius)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -16), blur: 40, color: rgb(0x04463D, 0.35))
    ctx.addPath(front)
    ctx.setFillColor(white(1))
    ctx.fillPath()
    ctx.restoreGState()
    fill(ctx, front, gradient([white(1), rgb(0xEAF6F2)]),
         from: CGPoint(x: 0, y: phone.maxY), to: CGPoint(x: 0, y: phone.minY))

    // Punch-hole camera and gesture bar, cut in the background colour: just enough to say "phone".
    ctx.setFillColor(rgb(bgBottom, 0.9))
    ctx.fillEllipse(in: CGRect(x: phone.midX - 9, y: phone.maxY - 42, width: 18, height: 18))
    ctx.addPath(rounded(CGRect(x: phone.midX - 38, y: phone.minY + 24, width: 76, height: 10), 5))
    ctx.setFillColor(rgb(bgBottom, 0.35))
    ctx.fillPath()

    ctx.restoreGState()

    ctx.addPath(tile)
    ctx.setStrokeColor(black(0.08))
    ctx.setLineWidth(2)
    ctx.strokePath()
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
