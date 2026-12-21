import Foundation
import XCTest
@testable import COBOX

final class QuotaTests: XCTestCase {
    private func parse(_ result: String) throws -> QuotaSnapshot {
        try QuotaProvider.parse(Data("{\"id\":2,\"result\":\(result)}".utf8))
    }

    func testWeeklyOnlyInPrimary() throws {
        let snapshot = try parse("""
        {"rateLimitsByLimitId":{"codex":{"limitId":"codex",
          "primary":{"windowDurationMins":10080,"usedPercent":27,"resetsAt":1800000000},"secondary":null}}}
        """)
        XCTAssertEqual(snapshot.weekly?.remaining, 73)
        XCTAssertEqual(snapshot.weekly?.resetsAt?.timeIntervalSince1970, 1800000000)
        XCTAssertNil(snapshot.fiveHour)
    }

    func testPrefersStandardCodexBucketAndIdentifiesDurations() throws {
        let snapshot = try parse("""
        {"rateLimits":{"limitId":"other","primary":{"windowDurationMins":10080,"usedPercent":75}},
         "rateLimitsByLimitId":{"codex":{"limitId":"codex",
           "primary":{"windowDurationMins":300,"usedPercent":0,"resetsAt":null},
           "secondary":{"windowDurationMins":10080,"usedPercent":100}}}}
        """)
        XCTAssertEqual(snapshot.weekly?.remaining, 0)
        XCTAssertEqual(snapshot.fiveHour?.remaining, 100)
        XCTAssertNil(snapshot.fiveHour?.resetsAt)
    }

    func testLegacySingleBucket() throws {
        let snapshot = try parse(#"{"rateLimits":{"primary":{"windowDurationMins":300,"usedPercent":45}}}"#)
        XCTAssertNil(snapshot.weekly)
        XCTAssertEqual(snapshot.fiveHour?.remaining, 55)
    }

    func testUnrelatedOrMissingDataDoesNotBecomeAQuota() {
        for result in [
            #"{"rateLimits":{"limitId":"other","primary":{"windowDurationMins":10080,"usedPercent":10}}}"#,
            #"{"rateLimits":{"primary":{"windowDurationMins":null,"usedPercent":0}}}"#,
            #"{"rateLimits":{"primary":{"windowDurationMins":60,"usedPercent":50}}}"#,
            #"{"rateLimits":{"primary":{"windowDurationMins":300,"usedPercent":-1}}}"#,
            #"{"rateLimitsByLimitId":{"other":{"primary":{"windowDurationMins":300,"usedPercent":10}}}}"#,
            "{}"
        ] {
            XCTAssertThrowsError(try parse(result))
        }
    }
}
