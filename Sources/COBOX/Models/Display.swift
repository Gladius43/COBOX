import Foundation

enum Display: String, CaseIterable, Identifiable {
    case weekly, weather, cycle, clock, room, focus, art, fiveHours, coby
    var id: Self { self }

    var name: String {
        switch self {
        case .weekly: return T("Codex")
        case .weather: return T("Weather")
        case .cycle: return T("Cycle")
        case .clock: return T("Clock")
        case .room: return T("Room temp.")
        case .focus: return T("Timer")
        case .art: return T("Pixel art")
        case .fiveHours: return T("5 hours")
        case .coby: return "Coby"
        }
    }
    var symbol: String {
        switch self {
        case .weekly: return "terminal"
        case .weather: return "cloud.sun"
        case .cycle: return "arrow.triangle.2.circlepath"
        case .clock: return "clock"
        case .room: return "thermometer.medium"
        case .focus: return "timer"
        case .art: return "paintpalette"
        case .fiveHours: return "hourglass"
        case .coby: return "face.smiling"
        }
    }

    static func cyclePage(seconds: TimeInterval, weather: Bool) -> Display {
        let phase = max(0, Int(seconds)) % 60
        return phase >= 50 && weather ? .weather : .weekly
    }
}

extension QuotaSnapshot {
    func valid(_ window: QuotaWindow?, at date: Date) -> Int? {
        guard let window, (0..<180).contains(date.timeIntervalSince(fetchedAt)),
              window.resetsAt.map({ date < $0 }) ?? true else { return nil }
        return window.remaining
    }
}

extension Date {
    func local(_ format: String, kyiv: Bool = false) -> String {
        let f = DateFormatter()
        f.locale = AppLanguage.locale
        if kyiv { f.timeZone = TimeZone(identifier: "Europe/Kyiv") }
        f.dateFormat = format
        return f.string(from: self)
    }
}
