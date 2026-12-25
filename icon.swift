// Draws every icon in Resources (app, menu bar, disk list): swift icon.swift
// build.sh draws the symbols for Control Center with it: swift icon.swift symbols <folder.xcassets>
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

/// The bolt, drawn upright and turned so that its tips lie on the 45 degree line, and all that lies left and right of it.
func boltParts() -> (bolt: CGPath, left: CGPath, right: CGPath) {
    let length: CGFloat = 335, width: CGFloat = 84, notch: CGFloat = 24, tip: CGFloat = 52, far: CGFloat = 2000
    let turn = CGAffineTransform(rotationAngle: -.pi / 4 + atan(tip / length))
    func turned(_ points: [CGPoint]) -> CGPath { polygon(points.map { $0.applying(turn) }) }
    return (turned([p(tip, length), p(-width, -notch), p(-4, -notch), p(-tip, -length), p(width, notch), p(4, notch)]),
            turned([p(tip, far), p(tip, length), p(-width, -notch), p(-4, -notch), p(-tip, -length), p(-tip, -far), p(-far, -far), p(-far, far)]),
            turned([p(tip, far), p(tip, length), p(4, notch), p(width, notch), p(-tip, -length), p(-tip, -far), p(far, -far), p(far, far)]))
}

/// The disk, 620 wide, with its middle at 0,0.
func drawDisk(_ c: CGContext, _ look: Look = .split, line: CGFloat, disk diskColor: CGColor, bolt boltColor: CGColor) {
    let i = line / 2
    let disk = [p(-232, 165), p(232, 165), p(310, -15), p(310, -175), p(-310, -175), p(-310, -15)]
    // The same shape moved in by half a line, so that its outline ends at the disk's edge.
    let outline = [p(-232 + i * 0.7, 165 - i), p(232 - i * 0.7, 165 - i), p(310 - i, -15 - i * 0.2),
                   p(310 - i, -175 + i), p(-310 + i, -175 + i), p(-310 + i, -15 - i * 0.2)]

    let light = CGRect(x: 212, y: -122, width: 46, height: 46)
    let (bolt, left, right) = boltParts()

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

/// The same disk as one path, for a symbol: the only kind of icon that Control Center takes.
func diskPath(isOn: Bool) -> CGPath {
    let line: CGFloat = 42, i = line / 2
    let light = CGPath(ellipseIn: CGRect(x: 212, y: -122, width: 46, height: 46), transform: nil)
    let edge = CGMutablePath()
    edge.addLines(between: isOn ? [p(-320, -22), p(320, -22)] : [p(-295, -22), p(295, -22)])
    if isOn {
        let disk = rounded([p(-232, 165), p(232, 165), p(310, -15), p(310, -175), p(-310, -175), p(-310, -15)], radius: 60)
        return disk.subtracting(edge.copy(strokingWithWidth: line * 0.7, lineCap: .butt, lineJoin: .miter, miterLimit: 10)).subtracting(light)
    } else {
        let outline = rounded([p(-232 + i * 0.7, 165 - i), p(232 - i * 0.7, 165 - i), p(310 - i, -15 - i * 0.2),
                               p(310 - i, -175 + i), p(-310 + i, -175 + i), p(-310 + i, -15 - i * 0.2)], radius: 46)
        return outline.copy(strokingWithWidth: line, lineCap: .butt, lineJoin: .miter, miterLimit: 10)
            .union(edge.copy(strokingWithWidth: line, lineCap: .butt, lineJoin: .miter, miterLimit: 10)).union(light)
    }
}

/// A disk still switching: half off, half on, with room for the bolt between them, as in the menu bar.
func switchingDisk() -> CGPath {
    let (bolt, left, right) = boltParts()
    let gap = bolt.copy(strokingWithWidth: 48, lineCap: .butt, lineJoin: .miter, miterLimit: 10).union(bolt)
    return diskPath(isOn: false).intersection(left).union(diskPath(isOn: true).intersection(right)).subtracting(gap)
}

/// The bolt cut across into parts, the top one first: a symbol can light them up one after another. Each part
/// reaches a little into the one below; parts that only touch leave a thin line between them in the small size.
func boltSteps(_ count: Int) -> [CGPath] {
    let bolt = boltParts().bolt, box = bolt.boundingBoxOfPath, height = box.height / CGFloat(count), into: CGFloat = 6
    return (1...count).map {
        let bottom = box.maxY - CGFloat($0) * height - ($0 < count ? into : 0)
        return bolt.intersection(CGPath(rect: CGRect(x: box.minX, y: bottom, width: box.width, height: box.maxY - CGFloat($0 - 1) * height - bottom), transform: nil))
    }
}

/// Letters stand on the disk: the small size of a control shows no name. With steps the symbol is a variable one:
/// the steps are parts of their own, and the last of them is the first to light up.
func saveSymbol(_ name: String, disk: CGPath, letters: String, steps: [CGPath] = [], size: CGFloat? = nil, in assets: URL) throws {
    let shape = CGMutablePath()
    shape.addPath(disk)
    if !letters.isEmpty { shape.addPath(letterPath(letters)) }
    let whole = shape.mutableCopy()!
    steps.forEach { whole.addPath($0) }
    // Middle at 0,-35 (half the height of a capital letter); SVG counts down.
    let box = whole.boundingBoxOfPath, size = size ?? (letters.isEmpty ? 100 / 620 : 0.18)
    var place = CGAffineTransform(translationX: 0, y: -box.midY)
        .concatenating(CGAffineTransform(scaleX: size, y: -size)).concatenating(CGAffineTransform(translationX: 0, y: -35))
    func drawn(_ path: CGPath) -> String {
        var d = ""
        path.copy(using: &place)!.applyWithBlock { e in
            let q = e.pointee.points
            func t(_ n: Int) -> String { (0..<n).map { String(format: "%.1f %.1f", q[$0].x, q[$0].y) }.joined(separator: " ") }
            switch e.pointee.type {
            case .moveToPoint: d += "M" + t(1)
            case .addLineToPoint: d += "L" + t(1)
            case .addQuadCurveToPoint: d += "Q" + t(2)
            case .addCurveToPoint: d += "C" + t(3)
            default: d += "Z"
            }
        }
        return d
    }
    // Apple's notes for a variable symbol ("Annotating custom SF Symbols"): every part is a layer in each way of
    // drawing, and a layer that takes part says from which value on it is lit.
    var styles = "", paths = "<path d=\"\(drawn(shape))\"/>"
    if !steps.isEmpty {
        let layers = steps + [shape]
        for mode in ["monochrome-%d", "multicolor-%d:tintColor", "hierarchical-%d:primary"] {
            for n in layers.indices {
                let from = steps.count - 1 - n
                let lit = n < steps.count ? String(format: "-sfsymbols-variable-threshold:%.2f", from == 0 ? 0 : Double(from) / Double(steps.count) + 0.01) : ""
                styles += ".\(String(format: mode, n)) {\(lit)}\n"
            }
        }
        styles = "<style>\n\(styles)</style>\n"
        paths = layers.indices.map { "<path class=\"monochrome-\($0) multicolor-\($0):tintColor hierarchical-\($0):primary\" d=\"\(drawn(layers[$0]))\"/>" }.joined()
    }
    let line2 = { (id: String, y: Int) in "<line id=\"\(id)\" x1=\"0\" x2=\"3300\" y1=\"\(y)\" y2=\"\(y)\" stroke=\"black\"/>" }
    let guides = line2("Baseline-S", 700) + line2("Capline-S", 630) + line2("Baseline-M", 1130) + line2("Capline-M", 1060)
        + line2("Baseline-L", 1560) + line2("Capline-L", 1490)
        + "<line id=\"left-margin-Regular-M\" x1=\"1390\" x2=\"1390\" y1=\"1030\" y2=\"1150\" stroke=\"black\"/>"
        + "<line id=\"right-margin-Regular-M\" x1=\"1510\" x2=\"1510\" y1=\"1030\" y2=\"1150\" stroke=\"black\"/>"
    let svg = """
        <?xml version="1.0" encoding="UTF-8"?>
        <svg version="1.1" xmlns="http://www.w3.org/2000/svg" width="3300" height="2200">
        \(styles)<g id="Notes"><rect width="3300" height="2200" fill="white"/><text id="template-version" x="3036" y="1933">Template v.\(steps.isEmpty ? "3.0" : "4.0")</text></g>
        <g id="Guides">\(guides)</g>
        <g id="Symbols"><g id="Regular-M" transform="matrix(1 0 0 1 1450 1130)">\(paths)</g></g>
        </svg>

        """
    let folder = assets.appendingPathComponent("\(name).symbolset")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try svg.write(to: folder.appendingPathComponent("\(name).svg"), atomically: true, encoding: .utf8)
    try "{\"info\":{\"author\":\"xcode\",\"version\":1},\"symbols\":[{\"filename\":\"\(name).svg\",\"idiom\":\"universal\"}]}\n"
        .write(to: folder.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)
}

let letterFont = CTFontCreateWithName("ArialRoundedMTBold" as CFString, 480, nil)

/// At most 760 wide, above the middle of the disk.
func letterPath(_ letters: String) -> CGPath {
    let row = CGMutablePath()
    for character in letters.uppercased().utf16 {
        var character = character, glyph = CGGlyph()
        CTFontGetGlyphsForCharacters(letterFont, &character, &glyph, 1)
        let letter = CTFontCreatePathForGlyph(letterFont, glyph, nil)!
        let left = row.isEmpty ? 0 : row.boundingBoxOfPath.maxX + 45
        row.addPath(letter, transform: CGAffineTransform(translationX: left - letter.boundingBoxOfPath.minX, y: 0))
    }
    let box = row.boundingBoxOfPath, narrow = min(1, 760 / box.width)
    var place = CGAffineTransform(translationX: -box.midX, y: -min(0, box.minY))
        .concatenating(CGAffineTransform(scaleX: narrow, y: 1)).concatenating(CGAffineTransform(translationX: 0, y: 225))
    return row.copy(using: &place)!
}

if CommandLine.arguments.count == 3, CommandLine.arguments[1] == "symbols" {
    let assets = URL(fileURLWithPath: CommandLine.arguments[2])
    let letters = "abcdefghijklmnopqrstuvwxyz0123456789".map(String.init)
    for (name, disk) in [("disk.on", diskPath(isOn: true)), ("disk.off", diskPath(isOn: false))] {
        try saveSymbol(name, disk: disk, letters: "", in: assets)
        for one in letters {
            for text in [one] + letters.map({ one + $0 }) {
                try saveSymbol("\(name).\(text)", disk: disk, letters: text, in: assets)
            }
        }
    }
    // As wide as a disk with its letters: the small size has to tell it apart at a glance.
    try saveSymbol("disk.switching", disk: switchingDisk(), letters: "", steps: boltSteps(4), size: 0.22, in: assets)
    try "{\"info\":{\"author\":\"xcode\",\"version\":1}}\n"
        .write(to: assets.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)
    exit(0)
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
