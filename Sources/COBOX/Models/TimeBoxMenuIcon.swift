import AppKit

enum TimeBoxConnectionState: CaseIterable {
    case connected, connecting, offline, paused

    init(connected: Bool, connecting: Bool, paused: Bool) {
        if paused { self = .paused }
        else if connected { self = .connected }
        else if connecting { self = .connecting }
        else { self = .offline }
    }

    var title: String {
        switch self {
        case .connected: return T("TimeBox connected")
        case .connecting: return T("Connecting to TimeBox…")
        case .offline: return T("TimeBox is offline")
        case .paused: return T("Display updates paused")
        }
    }
}

/// A template image lets macOS draw the original TimeBox silhouette
/// with suitable contrast on any menu bar background.
@MainActor
enum TimeBoxMenuIcon {
    static func image(for state: TimeBoxConnectionState) -> NSImage {
        images[state]!
    }

    private static let images = Dictionary(uniqueKeysWithValues:
        TimeBoxConnectionState.allCases.map { ($0, makeImage(for: $0)) }
    )

    private static func makeImage(for state: TimeBoxConnectionState) -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { _ in
            NSColor.black.setStroke()
            NSColor.black.setFill()

            // Square speaker casing with softly rounded corners.
            let outline = NSBezierPath(
                roundedRect: NSRect(x: 1.5, y: 1.5, width: 15, height: 15),
                xRadius: 3, yRadius: 3
            )
            outline.lineWidth = 1.4
            outline.stroke()

            switch state {
            case .connected:
                for row in 0..<3 {
                    for column in 0..<3 {
                        pixel(x: 4.6 + CGFloat(column) * 3, y: 4.6 + CGFloat(row) * 3)
                    }
                }
            case .connecting:
                for column in 0..<3 {
                    pixel(x: 4.6 + CGFloat(column) * 3, y: 7.6)
                }
            case .offline:
                let slash = NSBezierPath()
                slash.move(to: NSPoint(x: 5.0, y: 13.0))
                slash.line(to: NSPoint(x: 13.0, y: 5.0))
                slash.lineCapStyle = .round
                slash.lineWidth = 1.8
                slash.stroke()
            case .paused:
                for x in [6.0, 10.0] {
                    NSBezierPath(roundedRect: NSRect(x: x, y: 5, width: 2, height: 8),
                                 xRadius: 0.7, yRadius: 0.7).fill()
                }
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    private static func pixel(x: CGFloat, y: CGFloat) {
        NSBezierPath(roundedRect: NSRect(x: x, y: y, width: 2.8, height: 2.8),
                     xRadius: 0.45, yRadius: 0.45).fill()
    }
}
