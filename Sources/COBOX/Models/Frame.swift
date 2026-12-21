import Foundation

/// 11 × 11 pixels, row-major. Each color is 0xRGB using four bits per channel.
struct Frame: Equatable {
    private(set) var pixels = [UInt16](repeating: 0, count: 121)
    init() {}
    init?(saved: [Int]) {
        guard saved.count == 121, saved.allSatisfy({ (0...4095).contains($0) }) else { return nil }
        pixels = saved.map(UInt16.init)
    }

    subscript(x: Int, y: Int) -> UInt16 {
        get { pixels[y * 11 + x] }
        set { pixels[y * 11 + x] = newValue & 0xfff }
    }

    func dimmed(_ percent: Int) -> Frame {
        var output = self
        func scale(_ part: UInt16) -> UInt16 {
            let value = Int(part & 15)
            return value == 0 ? 0 : UInt16(min(15, max(1, (value * percent + 50) / 100)))
        }
        output.pixels = pixels.map { scale($0 >> 8) << 8 | scale($0 >> 4) << 4 | scale($0) }
        return output
    }

    var command: [UInt8] {
        var result: [UInt8] = [0x44, 0, 10, 10, 4]
        var low: UInt8?
        for rgb in pixels {
            for nibble in [UInt8(rgb >> 8), UInt8((rgb >> 4) & 15), UInt8(rgb & 15)] {
                if let first = low { result.append(first | (nibble << 4)); low = nil }
                else { low = nibble }
            }
        }
        if let low { result.append(low) }
        return result
    }

    private static let digits = [
        [7,5,5,5,5,5,7], [2,6,2,2,2,2,7], [7,1,1,7,4,4,7],
        [7,1,1,7,1,1,7], [5,5,5,7,1,1,1], [7,4,4,7,1,1,7],
        [7,4,4,7,5,5,7], [7,1,1,2,2,2,2], [7,5,5,7,5,5,7],
        [7,5,5,7,1,1,7]
    ]

    static func number(_ value: Int, color: UInt16, fraction: Double) -> Frame {
        var frame = Frame()
        let values = String(min(100, max(0, value))).compactMap(\.wholeNumberValue)
        for (i, digit) in values.enumerated() {
            let left = 6 - 2 * values.count + 4 * i
            for (row, mask) in digits[digit].enumerated() {
                for x in 0..<3 where mask & (4 >> x) != 0 { frame[left+x, row+1] = color }
            }
        }
        // Eleven LEDs show full segments only. Keep a single LED for a nonzero remainder.
        let lit = fraction <= 0 ? 0 : max(1, min(11, Int(11 * fraction)))
        for x in 0..<lit { frame[x,9] = color }
        return frame
    }

    static func quota(_ remaining: Int?) -> Frame {
        guard let n = remaining else { return unavailable }
        return number(n, color: n <= 10 ? 0xF22 : (n <= 25 ? 0xFA0 : 0x0FA),
                      fraction: Double(n) / 100)
    }

    static var unavailable: Frame {
        var frame = Frame()
        for x in [2,3,4,6,7,8] { frame[x,5] = 0xFA0 }
        return frame
    }

    enum Art: String, CaseIterable {
        case smile = "Smile", heart = "Heart", busy = "Busy", lamp = "Lamp"
        var title: String { T(rawValue) }
    }
    static func art(_ art: Art) -> Frame {
        var frame = Frame()
        switch art {
        case .smile:
            for y in 2...4 { frame[3,y] = 0xFC0; frame[7,y] = 0xFC0 }
            for x in 3...7 { frame[x,8] = 0xFC0 }
            for x in [2,8] { frame[x,7] = 0xFC0 }
            for x in [1,9] { frame[x,6] = 0xFC0 }
        case .heart:
            let rows = ["011000110","111101111","111111111","111111111",
                        "011111110","001111100","000111000","000010000"]
            for (y,row) in rows.enumerated() {
                for (x,c) in row.enumerated() where c == "1" { frame[x+1,y+2] = 0xF15 }
            }
            frame[2,3] = 0xFA9
        case .busy:
            for y in 0..<11 {
                for x in 0..<11 where (x-5)*(x-5) + (y-5)*(y-5) <= 25 {
                    frame[x,y] = y == 5 && (2...8).contains(x) ? 0xFFF : 0xD10
                }
            }
        case .lamp: frame.pixels = Array(repeating: 0xF83, count: 121)
        }
        return frame
    }
}
