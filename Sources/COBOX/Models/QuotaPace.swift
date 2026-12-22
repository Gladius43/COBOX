import Foundation

/// Compact counters for one weekly window. Disconnected intervals do not enter either rate.
struct QuotaPace: Codable, Equatable {
    static let week: TimeInterval = 7 * 86400
    private(set) var reset: Date?
    private(set) var lastDate: Date?
    private(set) var lastRemaining = 0
    private(set) var observedSeconds: Double = 0
    private(set) var activeSeconds: Double = 0
    private(set) var spent = 0
    private(set) var activeSpent = 0

    static func fraction(until reset: Date?, at now: Date) -> Double? {
        guard let reset else { return nil }
        let seconds = reset.timeIntervalSince(now)
        guard seconds > 0, seconds <= week + 60 else { return nil }
        return min(1, seconds / week)
    }

    /// Returns true only on an observed boundary, never on a new installation or after a long absence.
    mutating func record(_ window: QuotaWindow, at now: Date, active: TimeInterval) -> Bool {
        guard let end = window.resetsAt, Self.fraction(until: end, at: now) != nil,
              (0...100).contains(window.remaining) else { return false }
        let gap = lastDate.map { now.timeIntervalSince($0) } ?? .infinity
        var refreshed = false
        if let old = reset, abs(old.timeIntervalSince(end)) > 60 {
            refreshed = old <= now && end > old && gap > 0 && gap <= 180 && window.remaining > lastRemaining
            self = Self()
        }
        if let lastDate, now <= lastDate || window.remaining > lastRemaining {
            self = Self()
        }
        if lastDate != nil, gap > 0, gap <= 150 {
            let delta = lastRemaining - window.remaining
            spent += delta
            observedSeconds += gap
            let working = min(gap, max(0, active))
            if working > 0 {
                activeSeconds += working
                activeSpent += delta
            }
        }
        reset = end
        lastDate = now
        lastRemaining = window.remaining
        return refreshed
    }

    struct Estimate {
        let dailyBudget: Double
        let activeHours: Double?
        let onTrack: Bool?
    }

    func estimate(at now: Date) -> Estimate? {
        guard let reset, Self.fraction(until: reset, at: now) != nil else { return nil }
        let seconds = reset.timeIntervalSince(now)
        let hours = activeSpent >= 2 && activeSeconds >= 1800
            ? Double(lastRemaining) * activeSeconds / Double(activeSpent) / 3600 : nil
        let onTrack = observedSeconds >= 3600 && spent >= 2
            ? Double(spent) * seconds <= observedSeconds * Double(lastRemaining) : nil
        return Estimate(dailyBudget: Double(lastRemaining) / max(1, seconds / 86400),
                        activeHours: hours, onTrack: onTrack)
    }
}
