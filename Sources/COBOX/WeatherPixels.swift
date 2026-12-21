extension Frame {
    static func weather(_ forecast: Forecast) -> Frame {
        var frame = Frame()
        // The upper five rows use a shared RGB444 palette. Dots stay unlit.
        let palette: [Character: UInt16] = [
            "Y": 0xFC1, "o": 0xF70, "W": 0xFFF, "w": 0xADF,
            "b": 0x479, "C": 0x2EF, "B": 0x07F, "p": 0x858
        ]
        let icon: [String]
        switch forecast.kind {
        case .sun:
            icon = [
                "..o..Y..o..",
                "....YYY....",
                ".Y..YWY..Y.",
                "....YYY....",
                "..o..Y..o.."
            ]
        case .moon:
            icon = [
                "...WWw..Y..",
                "..Ww...YYY.",
                "..Ww....Y..",
                "..wWw......",
                "...wWWW...."
            ]
        case .partlyCloudy:
            icon = [
                ".o.Y.o.....",
                "..YYY.WWw..",
                ".YoYYWWWWw.",
                "..YoWWWWWWw",
                ".o..wwwwww."
            ]
        case .cloud:
            icon = [
                "....WWw....",
                "..wwWWWw...",
                ".WWWWWWWww.",
                ".wWWWWWWww.",
                "..bbbbbbb.."
            ]
        case .fog:
            icon = [
                "..wwwwwww..",
                "...........",
                ".WWW.WWWWW.",
                "...........",
                "..wwwww.w.."
            ]
        case .rain:
            icon = [
                "....WWw....",
                "..wWWWWWw..",
                ".bwwwwwwwb.",
                "...C..C..C.",
                "..B..B..B.."
            ]
        case .snow:
            icon = [
                "...C.W.C...",
                ".w..CWC....",
                "...WWWWW...",
                "....CWC..w.",
                "...C.W.C..."
            ]
        case .wind:
            icon = [
                "......www..",
                "........w..",
                "..wwwwww...",
                "...........",
                ".CCCCC....."
            ]
        case .unknown:
            icon = [
                "....YYY....",
                "......Y....",
                ".....Y.....",
                "...........",
                ".....Y....."
            ]
        case .storm:
            icon = [
                "....www....",
                "..wwwwYYp..",
                ".ppppYYppp.",
                "...B.YYY.B.",
                "..B...o.B.."
            ]
        }
        for (y, row) in icon.enumerated() {
            for (x, symbol) in row.enumerated() {
                if let color = palette[symbol] { frame[x, y] = color }
            }
        }

        // Each glyph is 3×5. Two negative digits need all eleven columns, so
        // the small degree ring is omitted only for −10 through −99.
        let digits = [
            [7, 5, 5, 5, 7], [2, 6, 2, 2, 7], [7, 1, 7, 4, 7],
            [7, 1, 7, 1, 7], [5, 5, 7, 1, 1], [7, 4, 7, 1, 7],
            [7, 4, 7, 5, 7], [7, 1, 2, 2, 2], [7, 5, 7, 5, 7],
            [7, 5, 7, 1, 7]
        ]
        let value = max(-99, min(99, forecast.celsius))
        let color: UInt16
        switch value {
        case ...0: color = 0x2DF
        case 1...14: color = 0xADF
        case 15...24: color = 0xFFF
        case 25...29: color = 0xFB2
        default: color = 0xF52
        }
        var glyphs: [[Int]] = []
        if value < 0 { glyphs.append([0, 0, 7, 0, 0]) }
        if abs(value) >= 10 { glyphs.append(digits[abs(value) / 10]) }
        glyphs.append(digits[abs(value) % 10])
        if glyphs.count < 3 { glyphs.append([2, 5, 2, 0, 0]) }
        let origin = glyphs.count == 2 ? 2 : 0
        for (index, glyph) in glyphs.enumerated() {
            let left = origin + index * 4
            for (y, bits) in glyph.enumerated() {
                for x in 0..<3 where bits & (4 >> x) != 0 {
                    frame[left + x, y + 6] = color
                }
            }
        }
        return frame
    }
}
