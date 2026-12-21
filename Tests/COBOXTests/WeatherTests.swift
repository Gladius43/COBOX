import Foundation
import XCTest
@testable import COBOX

final class WeatherTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1767311100) // 23:45 UTC
    func testNextFullHourUsesDateRatherThanListIndex() throws {
        let iso = ISO8601DateFormatter()
        let target = iso.string(from: Date(timeIntervalSince1970: 1767312000))
        let fixture = """
        \(iso.string(from: now))|4 °C|Хмарно
        \(target)|−2,6 °C|Невеликий сніг
        """
        let next = try WeatherProvider.parse(fixture, now: now)
        XCTAssertEqual(next.time.timeIntervalSince1970, 1767312000)
        XCTAssertEqual(next.celsius, -3)
        XCTAssertEqual(next.kind, .snow)
        XCTAssertThrowsError(try WeatherProvider.parse(fixture, now: next.time))
    }
    func testLocalizedUnitAndZone() throws {
        let date = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-17T10:50:00Z"))
        let value = try WeatherProvider.parse("2026-12-17T13:00:00+02:00|39.2 °F|Mostly Cloudy", now: date)
        XCTAssertEqual(value.celsius, 4)
        XCTAssertEqual(value.kind, .cloud)
        XCTAssertThrowsError(try WeatherProvider.parse("2026-12-17T13:00:00+02:00||Дощ", now: date))
        XCTAssertThrowsError(try WeatherProvider.parse("", now: date))
    }
    func testWeatherInputLimits() throws {
        let time = "2026-01-02T00:00:00Z"
        let stamp = ISO8601DateFormatter().string(from: WeatherProvider.nextHour(after: now))
        XCTAssertEqual(stamp, time)
        let valid = try WeatherProvider.parse("\(stamp)|4 °C|Хмарно", now: now)
        XCTAssertEqual(valid.kind, .cloud)
        for temp in ["0x1", "9 8", "38 days", "20°C 0", "100°C"] {
            XCTAssertThrowsError(try WeatherProvider.parse("\(stamp)|\(temp)|Дощ", now: now))
        }
        XCTAssertThrowsError(try WeatherProvider.parse("\(stamp)|4 °C|" + String(repeating: "x", count: 80), now: now))
        XCTAssertThrowsError(try WeatherProvider.parse(String(repeating: "0", count: 70000), now: now))
    }
    func testConditionsAndPixels() {
        XCTAssertEqual(WeatherKind("Злива", hour: 10), .rain)
        XCTAssertEqual(WeatherKind("Гроза з дощем", hour: 10), .storm)
        XCTAssertEqual(WeatherKind("Туман", hour: 10), .fog)
        XCTAssertEqual(WeatherKind("Ясно", hour: 23), .moon)
        XCTAssertEqual(WeatherKind("Мінлива хмарність", hour: 10), .partlyCloudy)
        XCTAssertEqual(WeatherKind("Unknown", hour: 10), .unknown)
        for kind in WeatherKind.allCases {
            for t in [-99,-10,-5,0,1,11,99] {
                let f = Frame.weather(Forecast(celsius:t,kind:kind,time:now,title:kind.rawValue))
                XCTAssertFalse(f.pixels.prefix(55).allSatisfy { $0 == 0 })
                XCTAssertTrue(f.pixels[55..<66].allSatisfy { $0 == 0 })
                XCTAssertFalse(f.pixels.suffix(55).allSatisfy { $0 == 0 })
                XCTAssertEqual(f.command.count, 187)
            }
        }
    }
}
