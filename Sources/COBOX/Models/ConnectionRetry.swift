import Foundation

/// Back off after an unavailable device, while allowing an explicit retry.
struct ConnectionRetry {
    private(set) var earliestAttempt: TimeInterval = 0
    private var failures = 0

    func canAttempt(at now: TimeInterval, manual: Bool = false) -> Bool {
        manual || now >= earliestAttempt
    }

    mutating func failed(at now: TimeInterval) {
        failures = min(failures + 1, 3)
        earliestAttempt = now + [15.0, 30.0, 60.0][failures - 1]
    }

    mutating func reset() {
        failures = 0
        earliestAttempt = 0
    }
}
