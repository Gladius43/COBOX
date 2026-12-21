import XCTest
@testable import COBOX

final class TimeBoxMenuIconTests: XCTestCase {
    func testConnectionStatePriority() {
        XCTAssertEqual(TimeBoxConnectionState(connected: true, connecting: false, paused: false), .connected)
        XCTAssertEqual(TimeBoxConnectionState(connected: false, connecting: true, paused: false), .connecting)
        XCTAssertEqual(TimeBoxConnectionState(connected: false, connecting: false, paused: false), .offline)
        XCTAssertEqual(TimeBoxConnectionState(connected: true, connecting: true, paused: true), .paused)
    }

    @MainActor
    func testEveryStateHasAMenuTemplate() {
        for state in TimeBoxConnectionState.allCases {
            let image = TimeBoxMenuIcon.image(for: state)
            XCTAssertTrue(image.isTemplate)
            XCTAssertEqual(image.size.width, 18)
            XCTAssertEqual(image.size.height, 18)
        }
    }
}
