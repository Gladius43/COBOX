import Foundation
import XCTest
@testable import COBOX

final class OfflineNoticeTests: XCTestCase {
    func testShowsOnceAfterGraceAndAgainAfterRecovery() {
        var notice = OfflineNotice()
        let start = Date(timeIntervalSince1970: 1000)
        XCTAssertFalse(notice.shouldPresent(at: start, connected: false, paused: false))
        XCTAssertFalse(notice.shouldPresent(at: start.addingTimeInterval(11), connected: false, paused: false))
        XCTAssertTrue(notice.shouldPresent(at: start.addingTimeInterval(12), connected: false, paused: false))
        XCTAssertFalse(notice.shouldPresent(at: start.addingTimeInterval(90), connected: false, paused: false))
        XCTAssertFalse(notice.shouldPresent(at: start.addingTimeInterval(91), connected: true, paused: false))
        XCTAssertFalse(notice.shouldPresent(at: start.addingTimeInterval(100), connected: false, paused: false))
        XCTAssertTrue(notice.shouldPresent(at: start.addingTimeInterval(112), connected: false, paused: false))
    }

    func testPauseResetsGracePeriod() {
        var notice = OfflineNotice()
        let start = Date(timeIntervalSince1970: 1000)
        XCTAssertFalse(notice.shouldPresent(at: start, connected: false, paused: false))
        XCTAssertFalse(notice.shouldPresent(at: start.addingTimeInterval(40), connected: false, paused: true))
        XCTAssertFalse(notice.shouldPresent(at: start.addingTimeInterval(50), connected: false, paused: false))
        XCTAssertTrue(notice.shouldPresent(at: start.addingTimeInterval(62), connected: false, paused: false))
    }
}
