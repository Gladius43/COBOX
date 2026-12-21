import AppKit
import Foundation

// A tiny pixel terminal in the same colors as the physical meter.
let root = URL(fileURLWithPath:CommandLine.arguments[1])
for size in [16,32,128,256,512] {
    for scale in [1,2] {
        let px = size * scale
        let rep = NSBitmapImageRep(bitmapDataPlanes:nil, pixelsWide:px, pixelsHigh:px,
                                   bitsPerSample:8, samplesPerPixel:4, hasAlpha:true,
                                   isPlanar:false, colorSpaceName:.deviceRGB, bytesPerRow:0, bitsPerPixel:0)!
        NSGraphicsContext.saveGraphicsState()
        let context = NSGraphicsContext(bitmapImageRep:rep)!
        NSGraphicsContext.current = context
        context.cgContext.scaleBy(x:CGFloat(px)/1024, y:CGFloat(px)/1024)
        let shape = NSBezierPath(roundedRect:NSRect(x:82,y:82,width:860,height:860), xRadius:194,yRadius:194)
        let start = NSColor(srgbRed:0.16, green:0.21, blue:0.26, alpha:1)
        let end = NSColor(srgbRed:0.027, green:0.045, blue:0.08, alpha:1)
        NSGradient(starting:start, ending:end)!.draw(in:shape, angle:-90)
        NSColor.white.withAlphaComponent(0.2).setStroke()
        shape.lineWidth = 8
        shape.stroke()
        let art = [".........",".X.....o.","..X......","...X.....","....X....","...X.....","..X......",".X...XXX.","........."]
        for (y,line) in art.enumerated() {
            for (x,cell) in line.enumerated() {
                switch cell {
                case "X": NSColor(srgbRed:0.18, green:0.97, blue:0.76, alpha:1).setFill()
                case "o": NSColor(srgbRed:1,green:0.42,blue:0.30,alpha:1).setFill()
                default: NSColor.white.withAlphaComponent(0.046).setFill()
                }
                let r = NSRect(x: 148+x*82, y:148+(8-y)*82, width:72, height:72)
                NSBezierPath(roundedRect:r, xRadius:13,yRadius:13).fill()
            }
        }
        NSGraphicsContext.restoreGraphicsState()
        let name = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
        try rep.representation(using:.png,properties:[:])!.write(to:root.appendingPathComponent(name))
    }
}
