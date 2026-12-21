import Foundation

/// A battery level and an independently reported source of power.
struct BatterySnapshot: Equatable, Sendable {
    enum Power: Equatable, Sendable {
        case external
        case battery
        case unknown
    }

    let percent: Int?
    let power: Power

    init(percent: Int?, power: Power) {
        self.percent = percent.flatMap { (0...100).contains($0) ? $0 : nil }
        self.power = power
    }

    static let unknown = BatterySnapshot(percent: nil, power: .unknown)

    /// Only show the level when both battery operation and a valid level
    /// have been established. An unknown power source produces no label.
    var label: String {
        guard power == .battery, let percent else { return "" }
        return "\(percent)%"
    }
}

/// The selected source is used only when the accessory does not report one.
enum BatteryPowerPreference: String, CaseIterable, Identifiable {
    case automatic, usb, battery

    var id: Self { self }

    var title: String {
        switch self {
        case .automatic: return T("Automatic")
        case .usb: return T("USB power")
        case .battery: return T("Battery power")
        }
    }

    func resolve(_ snapshot: BatterySnapshot) -> BatterySnapshot {
        guard snapshot.power == .unknown else { return snapshot }
        switch self {
        case .automatic: return snapshot
        case .usb: return BatterySnapshot(percent: snapshot.percent, power: .external)
        case .battery: return BatterySnapshot(percent: snapshot.percent, power: .battery)
        }
    }
}
