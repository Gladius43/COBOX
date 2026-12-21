import Foundation

enum Timebox {
    static let clock: [UInt8] = [0x45, 0, 1]
    static let temperature: [UInt8] = [0x45, 1, 0]

    static func packet(_ command: [UInt8]) -> [UInt8] {
        func little(_ n: Int) -> [UInt8] { [UInt8(n & 255), UInt8((n >> 8) & 255)] }
        let body = little(command.count + 2) + command
        var wire: [UInt8] = [1]
        for byte in body + little(body.reduce(0) { $0 + Int($1) }) {
            if (1...3).contains(byte) { wire += [3, byte + 3] }
            else { wire.append(byte) }
        }
        wire.append(2)
        return wire
    }

    /// Bluetooth can split or coalesce responses, including inside escape sequences.
    struct Decoder {
        private var inside = false, escape = false
        private var bytes: [UInt8] = []

        mutating func feed(_ incoming: [UInt8]) -> [[UInt8]] {
            var messages: [[UInt8]] = []
            for b in incoming {
                if b == 1 { bytes.removeAll(keepingCapacity: true); inside = true; escape = false; continue }
                guard inside else { continue } // includes the initial unframed HELLO
                if b == 2 {
                    inside = false
                    let n = bytes.count - 2
                    guard !escape, n >= 3, Int(bytes[0]) + 256 * Int(bytes[1]) == n,
                          bytes.prefix(n).reduce(0, { $0 + Int($1) }) & 65535 ==
                          Int(bytes[n]) + 256 * Int(bytes[n+1]) else { continue }
                    messages.append(Array(bytes[2..<n]))
                } else if escape {
                    guard (4...6).contains(b) else { inside = false; continue }
                    escape = false
                    bytes.append(b - 3)
                } else if b == 3 { escape = true }
                else { bytes.append(b) }
                if bytes.count > 1024 { inside = false }
            }
            return messages
        }
    }
}
