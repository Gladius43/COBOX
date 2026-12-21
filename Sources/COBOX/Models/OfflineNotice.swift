import Foundation

/// Show one guide after a short outage. Reconnection or intentional pause clears the gate.
struct OfflineNotice {
    private var disconnectedAt: Date?
    private var shown = false

    mutating func reset() {
        disconnectedAt = nil
        shown = false
    }

    mutating func shouldPresent(at date: Date, connected: Bool, paused: Bool) -> Bool {
        if connected || paused {
            reset()
            return false
        }
        if disconnectedAt == nil {
            disconnectedAt = date
        }
        guard !shown, let start = disconnectedAt,
              date.timeIntervalSince(start) >= 12 else { return false }
        shown = true
        return true
    }
}
