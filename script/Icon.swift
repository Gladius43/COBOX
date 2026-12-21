import AppKit
import Foundation

/// Original illustration of the red TimeBox with a square 11 × 11 display.
/// Draw at a common logical size so the shape is consistent across the icon set.
func color(_ hex: UInt32, alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 255) / 255,
            green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255,
            alpha: alpha)
}

func rounded(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat,
             radius: CGFloat) -> NSBezierPath {
    NSBezierPath(roundedRect: NSRect(x: x, y: y, width: width, height: height),
                 xRadius: radius, yRadius: radius)
}

func shade(_ path: NSBezierPath, from light: UInt32, to dark: UInt32,
           angle: CGFloat = -90) {
    NSGradient(starting: color(light), ending: color(dark))!.draw(in: path, angle: angle)
}

func outline(_ path: NSBezierPath, color stroke: NSColor, width: CGFloat) {
    stroke.setStroke()
    path.lineWidth = width
    path.stroke()
}

func silhouette() -> NSBezierPath {
    let path = NSBezierPath()
    path.move(to: NSPoint(x: 177, y: 106))
    path.line(to: NSPoint(x: 804, y: 106))
    path.curve(to: NSPoint(x: 882, y: 141),
               controlPoint1: NSPoint(x: 838, y: 106),
               controlPoint2: NSPoint(x: 866, y: 119))
    path.line(to: NSPoint(x: 926, y: 183))
    path.curve(to: NSPoint(x: 946, y: 232),
               controlPoint1: NSPoint(x: 941, y: 198),
               controlPoint2: NSPoint(x: 946, y: 214))
    path.line(to: NSPoint(x: 946, y: 845))
    path.curve(to: NSPoint(x: 862, y: 929),
               controlPoint1: NSPoint(x: 946, y: 893),
               controlPoint2: NSPoint(x: 908, y: 929))
    path.line(to: NSPoint(x: 248, y: 929))
    path.curve(to: NSPoint(x: 194, y: 908),
               controlPoint1: NSPoint(x: 226, y: 929),
               controlPoint2: NSPoint(x: 209, y: 921))
    path.line(to: NSPoint(x: 131, y: 856))
    path.curve(to: NSPoint(x: 103, y: 799),
               controlPoint1: NSPoint(x: 113, y: 841),
               controlPoint2: NSPoint(x: 103, y: 818))
    path.line(to: NSPoint(x: 103, y: 181))
    path.curve(to: NSPoint(x: 177, y: 106),
               controlPoint1: NSPoint(x: 103, y: 139),
               controlPoint2: NSPoint(x: 136, y: 106))
    path.close()
    return path
}

func drawTimeBox(pixelSize: Int) {
    let device = silhouette()

    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = color(0x17070C, alpha: 0.40)
    shadow.shadowOffset = NSSize(width: 0, height: -23)
    shadow.shadowBlurRadius = 35
    shadow.set()
    color(0xB52C37).setFill()
    device.fill()
    NSGraphicsContext.restoreGraphicsState()

    // Rear plastic and its gently rounded side wall.
    shade(device, from: 0xF76B60, to: 0x841B2C)
    let side = NSBezierPath()
    side.move(to: NSPoint(x: 826, y: 115))
    side.line(to: NSPoint(x: 926, y: 202))
    side.line(to: NSPoint(x: 946, y: 232))
    side.line(to: NSPoint(x: 946, y: 847))
    side.curve(to: NSPoint(x: 923, y: 897),
               controlPoint1: NSPoint(x: 946, y: 865),
               controlPoint2: NSPoint(x: 937, y: 884))
    side.line(to: NSPoint(x: 851, y: 845))
    side.close()
    NSGraphicsContext.saveGraphicsState()
    device.addClip()
    shade(side, from: 0xBE3343, to: 0x6B1628, angle: 15)
    NSGraphicsContext.restoreGraphicsState()

    // Subtle button recesses on the visible top.
    for x in [286.0, 364.0, 442.0, 520.0, 598.0, 676.0] {
        let button = NSBezierPath(ovalIn: NSRect(x: x, y: 895, width: 46, height: 18))
        shade(button, from: 0xA82E39, to: 0xE55C57, angle: 90)
        outline(button, color: color(0x85313B, alpha: 0.58), width: 1.5)
    }

    let face = rounded(103, 106, 790, 790, radius: 78)
    shade(face, from: 0xFF655B, to: 0xB62539)
    outline(face, color: color(0x791C2A, alpha: 0.72), width: 4)
    outline(rounded(112, 115, 772, 772, radius: 71),
            color: color(0xFFC4AE, alpha: 0.40), width: 3)

    // Dark recessed LED panel framed by a narrow matte bevel.
    let bezel = rounded(136, 139, 724, 724, radius: 49)
    shade(bezel, from: 0x902432, to: 0x530D1D)
    outline(bezel, color: color(0xFC9381, alpha: 0.50), width: 3)
    let display = rounded(145, 148, 706, 706, radius: 42)
    shade(display, from: 0x182630, to: 0x070D14)
    outline(display, color: color(0x05090D), width: 5)

    // A terminal prompt picked out on the genuine 121-pixel square grid.
    // The brighter prompt and underline remain legible at menu-size resolutions.
    let art = [
        "...........",
        "...........",
        ".XX........",
        "..XX.......",
        "...XX......",
        "....XX.....",
        "...XX......",
        "..XX.......",
        ".XX...XXXX.",
        "...........",
        "..........."
    ]
    let pitch: CGFloat = 60
    let tile: CGFloat = 54
    for (row, line) in art.enumerated() {
        for (column, mark) in line.enumerated() {
            let x = 171 + CGFloat(column) * pitch
            let y = 174 + CGFloat(10 - row) * pitch
            let cell = rounded(x, y, tile, tile, radius: 9)
            if mark == "X" {
                if pixelSize >= 128 {
                    color(0x19D7A5, alpha: 0.16).setFill()
                    rounded(x - 4, y - 4, tile + 8, tile + 8, radius: 12).fill()
                }
                shade(cell, from: 0x91FFE0, to: 0x09D7A5)
                outline(cell, color: color(0xB8FFE7, alpha: 0.45), width: 2)
            } else {
                shade(cell, from: 0x283944, to: 0x15232C)
                outline(cell, color: color(0x52606A, alpha: 0.22), width: 1.3)
            }
        }
    }

    // A quiet glass highlight along the edge of the diffuser.
    outline(rounded(151, 154, 694, 694, radius: 37),
            color: color(0xC4D9DF, alpha: 0.17), width: 2)
}

let root = URL(fileURLWithPath: CommandLine.arguments[1])
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixelSize = size * scale
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil,
                                      pixelsWide: pixelSize,
                                      pixelsHigh: pixelSize,
                                      bitsPerSample: 8,
                                      samplesPerPixel: 4,
                                      hasAlpha: true,
                                      isPlanar: false,
                                      colorSpaceName: .deviceRGB,
                                      bytesPerRow: 0,
                                      bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        let context = NSGraphicsContext(bitmapImageRep: bitmap)!
        NSGraphicsContext.current = context
        context.cgContext.scaleBy(x: CGFloat(pixelSize) / 1024,
                                   y: CGFloat(pixelSize) / 1024)
        drawTimeBox(pixelSize: pixelSize)
        NSGraphicsContext.restoreGraphicsState()

        let name = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
        try bitmap.representation(using: .png, properties: [:])!.write(
            to: root.appendingPathComponent(name))
    }
}
