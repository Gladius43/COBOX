import Foundation

/// The last valid battery level reported by macOS for the connected TimeBox.
struct BatterySnapshot: Equatable, Sendable {
    let percent: Int?

    init(percent: Int?) {
        self.percent = percent.flatMap { (0...100).contains($0) ? $0 : nil }
    }

    static let unknown = BatterySnapshot(percent: nil)

    var label: String {
        percent.map { "\($0)%" } ?? "—"
    }
}
