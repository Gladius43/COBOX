import Foundation

extension Frame {
    static func weekly(_ remaining: Int?, timeFraction: Double?) -> Frame {
        var f = quota(remaining)
        if remaining != nil, let timeFraction, (0...1).contains(timeFraction), timeFraction > 0 {
            for x in 0..<max(1, Int(11 * timeFraction)) { f[x,10] = 0x59F }
        }
        return f
    }

    enum Mood: CaseIterable { case working, happy, tired, asleep, rainy, idle, wave }

    static func coby(_ mood: Mood, tick: Int) -> Frame {
        var f = Frame()
        let t = abs(tick % 12)
        let color: UInt16
        switch mood {
        case .tired: color = 0xF63
        case .asleep: color = 0x86E
        case .happy, .wave: color = 0x5F7
        default: color = 0x0FA
        }
        func row(_ start: Int, _ end: Int, _ y: Int, _ rgb: UInt16) {
            for x in start...end { f[x,y] = rgb }
        }
        let offset = mood == .rainy ? 1 : 0
        row(2,8,2+offset,color)
        row(2,8,8+offset,color)
        for x in [1,9] { for y in 3...7 { f[x,y+offset] = color } }
        for x in [0,10] { f[x,5+offset] = color; f[x,6+offset] = color }
        if mood == .rainy {
            row(2,8,1,0x59F)
            row(4,6,0,0x59F)
            f[5,2] = 0x59F
            for x in [0, 10] { f[x,(t+x)%4] = 0x6DF }
        } else {
            f[5,1] = color
            f[5,0] = mood == .asleep ? color : 0xFC2
        }
        for x in [3,7] {
            if mood == .happy || mood == .wave {
                f[x,4] = color; f[x-1,5] = color; f[x+1,5] = color
            } else if mood == .asleep || mood == .tired || t == 7 {
                row(x-1,x,5+offset,color)
            } else {
                let dx = mood == .working ? [0,0,1,1,0,-1][t%6] : 0
                f[x+dx,4+offset] = color; f[x+dx,5+offset] = color
            }
        }
        if mood == .asleep {
            f[5,7] = color
            f[8+t%2,1-t%2] = 0xDAF
        } else {
            row(4,6,7+offset,color)
            if mood == .happy || mood == .wave { f[3,6] = color; f[7,6] = color }
        }
        if mood == .working {
            for i in 0...2 { f[3+2*i,10] = i == t%3 ? color : 0x164 }
        } else if mood == .wave {
            f[10,3] = color; f[10,4] = color
            f[9+t%2,2] = color; f[9+t%2,1] = color
        } else if mood == .happy {
            f[0,t%2+1] = 0xFB2; f[10,2-t%2] = 0xFB2
            f[2+t%2,10] = 0xF49; f[8-t%2,10] = 0xF49
        }
        return f
    }

    static func signal(_ notice: Notice, tick: Int) -> Frame {
        var f = Frame()
        let rows: [String], color: UInt16
        switch notice.signal {
        case .reset: return coby(.happy, tick: tick)
        case .timer: return art(.smile)
        case .success:
            rows = ["","","00000000011","00000000111","00000001110","11000011100","11100111000","01111110000","00111100000","00011000000"]
            color = 0x5F7
        case .reply:
            rows = ["","","11111111111","11000000011","10100000101","10011011001","10001110001","10110001101","11000000011","11111111111"]
            color = 0x5CF
        case .question:
            rows = ["00011111000","00111111100","01100000110","01100000110","00000001100","00000111000","00001100000","00001100000","","00001100000","00001100000"]
            color = tick % 3 == 0 ? 0xD81 : 0xFB2
        case .failed:
            for x in 1...9 { f[x,x] = 0xF22; f[x,10-x] = 0xF22 }
            return f
        case .review:
            if let issues = notice.issues, (1...99).contains(issues) {
                let n = number(issues, color: 0xFB2, fraction: 0)
                for y in 0..<8 { for x in 0...8 { f[x+1,y] = n[x,y] } }
                for y in [1,2,3,4,5,7] { f[0,y] = 0xFB2 }
                return f
            }
            rows = ["00001110000","00001110000","00001110000","00001110000","00001110000","00001110000","00001110000","","","00001110000","00001110000"]
            color = 0xFB2
        }
        for (y,row) in rows.enumerated() {
            for (x,pixel) in row.enumerated() where pixel == "1" { f[x,y] = color }
        }
        return f
    }
}
