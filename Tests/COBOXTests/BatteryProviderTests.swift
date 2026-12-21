import Foundation
import XCTest
@testable import COBOX

final class BatteryProviderTests: XCTestCase {
    private func source(name: String = "TimeBox-audio", transport: String = "Bluetooth",
                        type: String = "Accessory Source", current: Any = 100, maximum: Any = 100,
                        state: String = "Battery Power", charging: Any? = nil) -> [String: Any] {
        var source: [String: Any] = [
            "Name": name, "Transport Type": transport, "Type": type,
            "Current Capacity": current, "Max Capacity": maximum, "Power Source State": state
        ]
        source["Is Charging"] = charging
        return source
    }

    private func document(_ root: Any) throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: root, format: .xml, options: 0)
    }

    func testOriginalAccessoryWithoutChargingIndicatorHasUnknownPower() throws {
        XCTAssertEqual(BatteryProvider.parse(try document(source())), BatterySnapshot(percent: 100, power: .unknown))
    }

    func testSeparateBatteryAndPowerValues() throws {
        XCTAssertEqual(BatteryProvider.parse(try document(source(current: 3, maximum: 4, charging: false))),
                       BatterySnapshot(percent: 75, power: .battery))
        XCTAssertEqual(BatteryProvider.parse(try document(source(state: "AC Power"))),
                       BatterySnapshot(percent: 100, power: .external))
        XCTAssertEqual(BatteryProvider.parse(try document(source(current: 3, maximum: 4, charging: true))),
                       BatterySnapshot(percent: 75, power: .external))
        XCTAssertEqual(BatteryProvider.parse(try document(source(charging: 1))),
                       BatterySnapshot(percent: 100, power: .unknown))
        XCTAssertEqual(BatteryProvider.parse(try document(source(state: "Unknown", charging: false))),
                       BatterySnapshot(percent: 100, power: .unknown))
    }

    func testConcatenatedDocumentsIgnoreOtherDevices() throws {
        var data = try document(source(name: "Magic Keyboard", state: "AC Power"))
        data.append(try document(source(name: "TimeBox", current: 60, charging: false)))
        data.append(try document(source(name: "TimeBox-audio", transport: "USB", state: "AC Power")))
        data.append(try document(source(name: "TimeBox-audio", type: "InternalBattery", state: "AC Power")))
        XCTAssertEqual(BatteryProvider.parse(data), BatterySnapshot(percent: 60, power: .battery))
    }

    func testRequiresUniqueExactNameAndTransport() throws {
        for unrelated in [source(name: "Other TimeBox-audio"), source(name: "TimeBox-Mini"), source(transport: "USB"), source(type: "InternalBattery")] {
            XCTAssertEqual(BatteryProvider.parse(try document(unrelated)), .unknown)
        }
        var data = try document(source())
        data.append(try document(source(name: "TimeBox")))
        XCTAssertEqual(BatteryProvider.parse(data), .unknown)
    }

    func testInvalidCapacityDoesNotInvalidateKnownExternalPower() throws {
        let invalid: [[String: Any]] = [source(current: 101, state: "AC Power"), source(current: -1, state: "AC Power"),
                                       source(current: true, state: "AC Power"), source(current: 19.25, state: "AC Power"),
                                       source(current: "20", state: "AC Power"), source(maximum: 0, state: "AC Power")]
        for value in invalid {
            XCTAssertEqual(BatteryProvider.parse(try document(value)), BatterySnapshot(percent: nil, power: .external))
        }
        XCTAssertEqual(BatteryProvider.parse(try document(source(current: 0, charging: false))),
                       BatterySnapshot(percent: 0, power: .battery))
    }

    func testRejectsInvalidOrTruncatedOutput() throws {
        var data = try document(source())
        data.append(Data("<?xml broken".utf8))
        XCTAssertEqual(BatteryProvider.parse(data), .unknown)
        XCTAssertEqual(BatteryProvider.parse(Data(repeating: 0, count: 262_145)), .unknown)
        XCTAssertEqual(BatteryProvider.parse(Data()), .unknown)
    }
}
