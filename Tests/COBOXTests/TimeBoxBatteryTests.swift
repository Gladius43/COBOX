import XCTest
@testable import COBOX

final class TimeBoxBatteryTests: XCTestCase {
    func testValidBatteryLevelHasMenuLabel() {
        XCTAssertEqual(BatterySnapshot(percent: 73).label, "73%")
        XCTAssertEqual(BatterySnapshot(percent: 0).label, "0%")
        XCTAssertEqual(BatterySnapshot(percent: 100).label, "100%")
    }

    func testMissingAndOutOfRangeLevelsAreHidden() {
        for percent in [Int?.none, -1, 101] {
            let snapshot = BatterySnapshot(percent: percent)
            XCTAssertNil(snapshot.percent)
            XCTAssertEqual(snapshot.label, "—")
        }
    }
}
