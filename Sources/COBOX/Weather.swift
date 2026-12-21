import Foundation

enum WeatherKind: String, CaseIterable, Sendable {
    case sun, moon, partlyCloudy, cloud, fog, rain, snow, storm, wind, unknown

    init(_ title: String, hour: Int) {
        let text = title.lowercased()
        func has(_ samples: String...) -> Bool { samples.contains { text.contains($0) } }
        if has("гроз", "блискав", "грім", "thunder", "lightning") { self = .storm }
        else if has("сніг", "сніж", "снег", "снеж", "заметіл", "хуртов", "град", "snow", "sleet", "flurr", "blizzard", "hail", "wintry") { self = .snow }
        else if has("дощ", "злив", "мряк", "дожд", "ливен", "морос", "rain", "shower", "drizz") { self = .rain }
        else if has("туман", "імла", "димк", "мгла", "fog", "mist", "haze", "smok") { self = .fog }
        else if has("мінлив", "прояснен", "частково", "малохмар", "переменн", "малооблач", "partly", "mostly sunny", "mostly clear") { self = .partlyCloudy }
        else if has("хмар", "облач", "пасмур", "cloud", "overcast") { self = .cloud }
        else if has("вітр", "вітер", "ветр", "wind", "breez") { self = .wind }
        else if has("соняч", "солнеч", "sunny") { self = .sun }
        else if has("ясн", "clear") { self = (7..<19).contains(hour) ? .sun : .moon }
        else { self = .unknown }
    }

    // Keep Apple Weather’s detailed text when its language matches the app.
    func localizedTitle(_ original: String) -> String {
        let english = AppLanguage.locale.language.languageCode?.identifier == "en"
        let hasCyrillic = original.range(of: #"\p{Cyrillic}"#, options: .regularExpression) != nil
        if english != hasCyrillic { return original }
        switch self {
        case .sun: return T("Sunny")
        case .moon: return T("Clear night")
        case .partlyCloudy: return T("Partly cloudy")
        case .cloud: return T("Cloudy")
        case .fog: return T("Fog")
        case .rain: return T("Rain")
        case .snow: return T("Snow")
        case .storm: return T("Thunderstorm")
        case .wind: return T("Windy")
        case .unknown: return T("Unknown conditions")
        }
    }
}

struct Forecast: Sendable {
    let celsius: Int
    let kind: WeatherKind
    let time: Date
    let title: String
}

enum WeatherProvider {
    static let name = "COBOX Weather"
    enum Failure: Error, LocalizedError {
        case shortcut, timeout, format, missingHour
        var errorDescription: String? {
            switch self {
            case .shortcut: return T("Add the COBOX Weather shortcut and allow it to fetch the forecast. COBOX will retry automatically.")
            case .timeout: return T("The weather shortcut did not respond within 35 seconds. Check its permissions.")
            case .format: return T("Check the output format of the COBOX Weather shortcut.")
            case .missingHour: return T("Apple Weather did not return a forecast for the next hour.")
            }
        }
    }

    static func nextHour(after now: Date) -> Date {
        Date(timeIntervalSince1970: (floor(now.timeIntervalSince1970 / 3600) + 1) * 3600)
    }
    static func forecast() async throws -> Forecast {
        let process = Process()
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try await withCheckedThrowingContinuation { continuation in
                DispatchQueue.global(qos: .utility).async {
                    do {
                        let raw = try readShortcut(process)
                        continuation.resume(returning: try parse(raw, now: Date()))
                    } catch { continuation.resume(throwing: error as? Failure ?? Failure.shortcut) }
                }
            }
        } onCancel: {
            if process.isRunning { process.terminate() }
        }
    }

    private static func readShortcut(_ process: Process) throws -> String {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("forecast.txt")
        let done = DispatchSemaphore(value: 0)
        process.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
        process.arguments = ["run", name, "--output-type", "public.plain-text", "-o", file.path]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        process.terminationHandler = { _ in done.signal() }
        try process.run()
        if done.wait(timeout: .now() + 35) == .timedOut {
            if process.isRunning { process.terminate() }
            if done.wait(timeout: .now() + 1) == .timedOut && process.isRunning { kill(process.processIdentifier, SIGKILL) }
            throw Failure.timeout
        }
        guard process.terminationStatus == 0 else { throw Failure.shortcut }
        let fd = open(file.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else { throw Failure.format }
        let output = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        defer { try? output.close() }
        var info = stat()
        guard fstat(fd, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG, info.st_size <= 65536,
              let bytes = try output.read(upToCount: 65537), bytes.count <= 65536,
              let text = String(data: bytes, encoding: .utf8) else { throw Failure.format }
        return text
    }

    static func parse(_ result: String, now: Date) throws -> Forecast {
        guard result.utf8.count <= 65536 else { throw Failure.format }
        let iso = ISO8601DateFormatter()
        let target = nextHour(after: now)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier:"Europe/Kyiv") ?? .current
        var sawDate = false
        for row in result.components(separatedBy: .newlines) {
            let fields = row.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            guard fields.count == 3, let time = iso.date(from: fields[0]) else { continue }
            sawDate = true
            guard time == target else { continue }
            let raw = fields[1].replacingOccurrences(of: "−", with: "-").replacingOccurrences(of: ",", with: ".")
            guard raw.range(of: #"^[+-]?[0-9]{1,3}(?:\.[0-9]+)?\s*(?:°\s*[CFС]?|℃|℉|[CFС])?$"#,
                            options: .regularExpression) != nil else { throw Failure.format }
            let value = raw.prefix { $0.isNumber || "+.-".contains($0) }
            guard let n = Double(value), (1...60).contains(fields[2].count),
                  fields[2].rangeOfCharacter(from: .controlCharacters) == nil else { throw Failure.format }
            let converted = raw.uppercased().contains("F") || raw.contains("℉") ? (n-32)*5/9 : n
            guard (-99...99).contains(converted) else { throw Failure.format }
            let kind = WeatherKind(fields[2], hour: calendar.component(.hour, from: time))
            return Forecast(celsius: Int(converted.rounded()), kind: kind, time: time, title: kind.localizedTitle(fields[2]))
        }
        throw sawDate ? Failure.missingHour : Failure.format
    }
}
