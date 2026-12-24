// Draws every icon in Resources (app, menu bar, disk list): swift icon.swift
// A disk split by a bolt: outline on the left (off), solid on the right (on).
// Own drawing on purpose: Apple's symbols may not be used in app icons.
import AppKit

func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: 1) }
func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

func polygon(_ points: [CGPoint]) -> CGPath {
    let path = CGMutablePath()
    path.addLines(between: points)
    path.closeSubpath()
    return path
}

func rounded(_ points: [CGPoint], radius: CGFloat) -> CGPath {
    let path = CGMutablePath()
    let last = points[points.count - 1]
    path.move(to: p((last.x + points[0].x) / 2, (last.y + points[0].y) / 2))
    for i in points.indices {
        path.addArc(tangent1End: points[i], tangent2End: points[(i + 1) % points.count], radius: radius)
    }
    path.closeSubpath()
    return path
}

func canvas(_ width: Int, _ height: Int) -> (NSBitmapImageRep, CGContext) {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    return (rep, NSGraphicsContext(bitmapImageRep: rep)!.cgContext)
}

func appIcon(_ pixels: Int) -> Data {
    let (rep, c) = canvas(pixels, pixels)
    c.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)

    // Apple's grid: an 824 square in a 1024 canvas.
    c.saveGState()
    c.addPath(CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824), cornerWidth: 186, cornerHeight: 186, transform: nil))
    c.clip()
    let blue = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                          colors: [color(0.32, 0.66, 1), color(0.05, 0.36, 0.93)] as CFArray, locations: [0, 1])!
    c.drawLinearGradient(blue, start: p(0, 924), end: p(0, 100), options: [])
    c.restoreGState()

    c.translateBy(x: 512, y: 512)
    drawDisk(c, line: 38, disk: color(1, 1, 1), bolt: color(1, 0.84, 0.16))
    return rep.representation(using: .png, properties: [:])!
}

/// One color, tinted by macOS for light and dark; saved for normal and Retina screens.
func saveSmallIcon(_ name: String, width: Int, height: Int, look: Look) throws {
    for scale in [1, 2] {
        let (rep, c) = canvas(width * scale, height * scale)
        c.translateBy(x: CGFloat(width * scale) / 2, y: CGFloat(height * scale) / 2)
        let size = CGFloat(width * scale) / 640
        c.scaleBy(x: size, y: size)
        drawDisk(c, look, line: 42, disk: color(0, 0, 0), bolt: color(0, 0, 0))
        let file = "Resources/\(name)\(scale == 1 ? "" : "@2x").png"
        try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: file))
    }
}

/// split: half off, half on, with the bolt; locked: the outline with the bolt.
enum Look { case split, off, on, locked }

/// The disk, 620 wide, with its middle at 0,0.
func drawDisk(_ c: CGContext, _ look: Look = .split, line: CGFloat, disk diskColor: CGColor, bolt boltColor: CGColor) {
    let i = line / 2
    let disk = [p(-232, 165), p(232, 165), p(310, -15), p(310, -175), p(-310, -175), p(-310, -15)]
    // The same shape moved in by half a line, so that its outline ends at the disk's edge.
    let outline = [p(-232 + i * 0.7, 165 - i), p(232 - i * 0.7, 165 - i), p(310 - i, -15 - i * 0.2),
                   p(310 - i, -175 + i), p(-310 + i, -175 + i), p(-310 + i, -15 - i * 0.2)]

    // The bolt, drawn upright and turned so that its tips lie on the 45 degree line.
    let length: CGFloat = 335, width: CGFloat = 84, notch: CGFloat = 24, tip: CGFloat = 52
    let turn = CGAffineTransform(rotationAngle: -.pi / 4 + atan(tip / length))
    func turned(_ points: [CGPoint]) -> CGPath { polygon(points.map { $0.applying(turn) }) }
    let far: CGFloat = 2000
    let light = CGRect(x: 212, y: -122, width: 46, height: 46)
    let bolt = turned([p(tip, length), p(-width, -notch), p(-4, -notch), p(-tip, -length), p(width, notch), p(4, notch)])
    let left = turned([p(tip, far), p(tip, length), p(-width, -notch), p(-4, -notch), p(-tip, -length), p(-tip, -far), p(-far, -far), p(-far, far)])
    let right = turned([p(tip, far), p(tip, length), p(4, notch), p(width, notch), p(-tip, -length), p(-tip, -far), p(far, -far), p(far, far)])

    c.beginTransparencyLayer(auxiliaryInfo: nil)
    c.setFillColor(diskColor)
    c.setStrokeColor(diskColor)
    // Off: an outline.
    if look != .on {
        c.saveGState()
        if look == .split { c.addPath(left); c.clip() }
        c.setLineWidth(line)
        c.addPath(rounded(outline, radius: 46))
        c.strokePath()
        c.move(to: p(-295, -22))
        c.addLine(to: p(295, -22))
        c.strokePath()
        c.fillEllipse(in: light)
        c.restoreGState()
    }
    // On: solid, with the edge and the light cut out.
    if look == .split || look == .on {
        c.saveGState()
        if look == .split { c.addPath(right); c.clip() }
        c.addPath(rounded(disk, radius: 60))
        c.fillPath()
        c.setBlendMode(.clear)
        c.setLineWidth(line * 0.7)
        c.move(to: p(-320, -22))
        c.addLine(to: p(320, -22))
        c.strokePath()
        c.fillEllipse(in: light)
        c.restoreGState()
    }
    let hasBolt = look == .split || look == .locked
    if hasBolt {
        // A gap around the bolt.
        c.setBlendMode(.clear)
        c.setLineWidth(48)
        c.addPath(bolt)
        c.strokePath()
    }
    c.endTransparencyLayer()
    guard hasBolt else { return }

    c.setBlendMode(.normal)
    c.setFillColor(boltColor)
    c.addPath(bolt)
    c.fillPath()
}

let set = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon.iconset")
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    try appIcon(size).write(to: set.appendingPathComponent("icon_\(size)x\(size).png"))
    try appIcon(size * 2).write(to: set.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
try saveSmallIcon("MenuBarIcon", width: 20, height: 16, look: .split)
try saveSmallIcon("DiskOff", width: 18, height: 15, look: .off)
try saveSmallIcon("DiskOn", width: 18, height: 15, look: .on)
try saveSmallIcon("DiskLocked", width: 18, height: 15, look: .locked)
let tool = try Process.run(URL(fileURLWithPath: "/usr/bin/iconutil"),
                           arguments: ["-c", "icns", set.path, "-o", "Resources/AppIcon.icns"])
tool.waitUntilExit()
exit(tool.terminationStatus)
