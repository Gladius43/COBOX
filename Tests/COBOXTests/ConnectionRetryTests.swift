import XCTest
@testable import COBOX

final class ConnectionRetryTests: XCTestCase {
    func testRetriesBackOffAndCap() {
        var policy = ConnectionRetry()
        XCTAssertTrue(policy.canAttempt(at: 0))
        policy.failed(at: 10)
        XCTAssertFalse(policy.canAttempt(at: 24.9))
        XCTAssertTrue(policy.canAttempt(at: 25))
        policy.failed(at: 25)
        XCTAssertFalse(policy.canAttempt(at: 54.9))
        XCTAssertTrue(policy.canAttempt(at: 55))
        policy.failed(at: 55)
        XCTAssertEqual(policy.earliestAttempt, 115)
        policy.failed(at: 115)
        XCTAssertEqual(policy.earliestAttempt, 175)
    }

    func testManualRetryAndReset() {
        var policy = ConnectionRetry()
        policy.failed(at: 20)
        XCTAssertTrue(policy.canAttempt(at: 21, manual: true))
        XCTAssertFalse(policy.canAttempt(at: 21))
        policy.reset()
        XCTAssertTrue(policy.canAttempt(at: 21))
        policy.failed(at: 21)
        XCTAssertEqual(policy.earliestAttempt, 36)
    }
}
