import CoreFoundation
import Darwin
import Foundation

enum BatteryProvider {
    private static let outputLimit = 262_144

    static func read() async -> BatterySnapshot {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                continuation.resume(returning: readOutput().map(parse) ?? .unknown)
            }
        }
    }

    private static func readOutput() -> Data? {
        let process = Process()
        let output = Pipe()
        let exited = DispatchSemaphore(value: 0)
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        process.arguments = ["-g", "accps", "-xml"]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        process.terminationHandler = { _ in exited.signal() }

        let reader = output.fileHandleForReading
        defer { try? reader.close() }
        guard fcntl(reader.fileDescriptor, F_SETFL, O_NONBLOCK) == 0 else { return nil }
        let deadline = DispatchTime.now() + 3
        do { try process.run() } catch { return nil }
        defer {
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
        }

        var descriptor = pollfd(fd: reader.fileDescriptor, events: Int16(POLLIN), revents: 0)
        var result = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while true {
            let now = DispatchTime.now().uptimeNanoseconds
            guard now < deadline.uptimeNanoseconds else { return nil }
            let milliseconds = (deadline.uptimeNanoseconds - now + 999_999) / 1_000_000
            let ready = poll(&descriptor, 1, Int32(milliseconds))
            if ready < 0 && errno == EINTR { continue }
            guard ready > 0, descriptor.revents & Int16(POLLIN | POLLHUP) != 0 else { return nil }
            let count = buffer.withUnsafeMutableBytes { bytes in
                Darwin.read(reader.fileDescriptor, bytes.baseAddress, bytes.count)
            }
            if count < 0 && (errno == EINTR || errno == EAGAIN) { continue }
            guard count >= 0, result.count + count <= outputLimit else { return nil }
            if count == 0 { break }
            result.append(contentsOf: buffer.prefix(count))
        }
        guard exited.wait(timeout: deadline) == .success, process.terminationStatus == 0 else { return nil }
        return result
    }

    // pmset writes one XML property list per accessory. Parse the complete
    // bounded output so an ambiguous match produces no device snapshot.
    static func parse(_ data: Data) -> BatterySnapshot {
        guard data.count <= outputLimit, let text = String(data: data, encoding: .utf8) else { return .unknown }
        var remaining = text[...]
        var matches = [[String: Any]]()
        while let first = remaining.firstIndex(where: { !$0.isWhitespace }) {
            remaining = remaining[first...]
            guard remaining.hasPrefix("<?xml") || remaining.hasPrefix("<plist"),
                  let end = remaining.range(of: "</plist>") else { return .unknown }
            let document = Data(remaining[..<end.upperBound].utf8)
            remaining = remaining[end.upperBound...]
            guard let root = try? PropertyListSerialization.propertyList(from: document, options: [], format: nil) else { return .unknown }
            let sources: [[String: Any]]
            if let source = root as? [String: Any] { sources = [source] }
            else if let list = root as? [[String: Any]] { sources = list }
            else { return .unknown }
            for source in sources {
                guard source["Type"] as? String == "Accessory Source",
                      source["Transport Type"] as? String == "Bluetooth",
                      let name = source["Name"] as? String,
                      name == "TimeBox-audio" || name == "TimeBox" else { continue }
                matches.append(source)
                if matches.count > 1 { return .unknown }
            }
        }

        guard let source = matches.first else { return .unknown }
        let state = source["Power Source State"] as? String
        let charging = boolean(source["Is Charging"])
        let power: BatterySnapshot.Power
        if state == "AC Power" || charging == true { power = .external }
        else if state == "Battery Power", charging == false { power = .battery }
        else { power = .unknown }

        var percent: Int?
        if let current = capacity(source["Current Capacity"]), let maximum = capacity(source["Max Capacity"]),
           maximum > 0, current >= 0, current <= maximum {
            percent = Int((current / maximum * 100).rounded())
        }
        return BatterySnapshot(percent: percent, power: power)
    }

    private static func boolean(_ value: Any?) -> Bool? {
        guard let number = value as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() else { return nil }
        return number.boolValue
    }

    private static func capacity(_ value: Any?) -> Double? {
        guard let number = value as? NSNumber, CFGetTypeID(number) == CFNumberGetTypeID(),
              ["c", "s", "i", "l", "q", "C", "S", "I", "L", "Q"].contains(String(cString: number.objCType)) else { return nil }
        return number.doubleValue
    }
}
