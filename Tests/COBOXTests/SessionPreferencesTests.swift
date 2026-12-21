import Foundation
import XCTest
@testable import COBOX

final class SessionPreferencesTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func withPreferences(_ test: (UserDefaults) -> Void) {
        let suite = "COBOXTests.SessionPreferences.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        test(defaults)
    }

    func testRestoresLegacyDisplayModes() {
        withPreferences { defaults in
            XCTAssertEqual(SessionPreferences.load(from: defaults, at: now, weatherEnabled: true).mode, .cycle)
            for mode in Display.allCases where mode != .focus {
                defaults.set(mode.rawValue, forKey: "mode")
                XCTAssertEqual(SessionPreferences.load(from: defaults, at: now, weatherEnabled: true).mode, mode)
            }
            defaults.set("nonexistent", forKey: "mode")
            XCTAssertEqual(SessionPreferences.load(from: defaults, at: now, weatherEnabled: true).mode, .cycle)
            defaults.set(Display.weather.rawValue, forKey: "mode")
            XCTAssertEqual(SessionPreferences.load(from: defaults, at: now, weatherEnabled: false).mode, .weekly)
        }
    }

    func testActiveFocusDeadlineSurvivesRelaunch() {
        withPreferences { defaults in
            let until = now.addingTimeInterval(300)
            SessionPreferences.save(mode: .focus, focusUntil: until, duration: 300, to: defaults)
            let session = SessionPreferences.load(from: defaults, at: now.addingTimeInterval(90), weatherEnabled: false)
            XCTAssertEqual(session.mode, .focus)
            XCTAssertEqual(session.focusUntil, until)
            XCTAssertEqual(session.duration, 300)

            let completed = SessionPreferences.load(from: defaults, at: until, weatherEnabled: false)
            XCTAssertEqual(completed.mode, .weekly)
            XCTAssertNil(completed.focusUntil)
        }
    }

    func testInvalidFocusAndStaleDeadline() {
        withPreferences { defaults in
            defaults.set(Display.focus.rawValue, forKey: "mode")
            XCTAssertEqual(SessionPreferences.load(from: defaults, at: now, weatherEnabled: false).mode, .weekly)

            SessionPreferences.save(mode: .focus, focusUntil: now.addingTimeInterval(400), duration: 300, to: defaults)
            let session = SessionPreferences.load(from: defaults, at: now, weatherEnabled: false)
            XCTAssertEqual(session.focusUntil, now.addingTimeInterval(300))

            SessionPreferences.save(mode: .art, focusUntil: session.focusUntil, duration: 300, to: defaults)
            XCTAssertNil(defaults.object(forKey: "focusUntil"))
            XCTAssertEqual(SessionPreferences.load(from: defaults, at: now, weatherEnabled: false).mode, .art)
        }
    }
}
