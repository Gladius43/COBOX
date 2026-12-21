import XCTest
@testable import COBOX

final class TimeBoxBatteryTests: XCTestCase {
    func testLabelShownOnlyOnConfirmedBatteryPower() {
        XCTAssertEqual(BatterySnapshot(percent: 73, power: .battery).label, "73%")
        XCTAssertEqual(BatterySnapshot(percent: 73, power: .external).label, "")
        XCTAssertEqual(BatterySnapshot(percent: 73, power: .unknown).label, "")
        XCTAssertEqual(BatterySnapshot.unknown.label, "")
    }

    func testMissingAndOutOfRangeLevelsAreHidden() {
        for percent in [Int?.none, -1, 101] {
            let snapshot = BatterySnapshot(percent: percent, power: .battery)
            XCTAssertNil(snapshot.percent)
            XCTAssertEqual(snapshot.label, "")
        }
    }

    func testManualPreferenceAppliesOnlyToUnknownPower() {
        let unknown = BatterySnapshot(percent: 73, power: .unknown)
        XCTAssertEqual(BatteryPowerPreference.automatic.resolve(unknown).label, "")
        XCTAssertEqual(BatteryPowerPreference.usb.resolve(unknown).label, "")
        XCTAssertEqual(BatteryPowerPreference.battery.resolve(unknown).label, "73%")
        let wired = BatterySnapshot(percent: 73, power: .external)
        XCTAssertEqual(BatteryPowerPreference.battery.resolve(wired).label, "")
        let battery = BatterySnapshot(percent: 73, power: .battery)
        XCTAssertEqual(BatteryPowerPreference.usb.resolve(battery).label, "73%")
    }

    func testValidRangeIncludesEmptyAndFullBattery() {
        XCTAssertEqual(BatterySnapshot(percent: 0, power: .battery).label, "0%")
        XCTAssertEqual(BatterySnapshot(percent: 100, power: .battery).label, "100%")
    }
}
