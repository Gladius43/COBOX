import Foundation
import XCTest
@testable import COBOX

final class LanguageTests: XCTestCase {
    func testLocalizationsAgree() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        func strings(_ language: String) throws -> [String:String] {
            let path = root.appendingPathComponent("Resources/\(language).lproj/Localizable.strings")
            let value = try PropertyListSerialization.propertyList(from: Data(contentsOf: path), format: nil)
            return try XCTUnwrap(value as? [String:String])
        }
        let en = try strings("en"), uk = try strings("uk")
        XCTAssertEqual(Set(en.keys),Set(uk.keys))
        XCTAssertEqual(uk["Cycle"],"По черзі")
        XCTAssertEqual(en["Cycle"],"Cycle")
        let placeholders = try NSRegularExpression(pattern: "%[@d%]")
        func parameters(_ text: String) -> [String] {
            let range = NSRange(text.startIndex..., in: text)
            return placeholders.matches(in:text, range:range).map { (text as NSString).substring(with:$0.range) }
        }
        for (key,value) in en {
            XCTAssertEqual(key,value)
            let translation = try XCTUnwrap(uk[key])
            XCTAssertFalse(translation.isEmpty)
            XCTAssertEqual(parameters(key), parameters(translation))
        }
        let files = FileManager.default.enumerator(at: root.appendingPathComponent("Sources"),
                                                   includingPropertiesForKeys: nil)!
        let calls = try NSRegularExpression(pattern: #"\bT\("([^"]+)"\)"#)
        for case let file as URL in files where file.pathExtension == "swift" {
            let text = try String(contentsOf: file)
            for match in calls.matches(in:text, range:NSRange(text.startIndex...,in:text)) {
                let key = (text as NSString).substring(with: match.range(at: 1))
                XCTAssertNotNil(uk[key], "Missing translation for \(key)")
            }
        }
        for item in Frame.Art.allCases { XCTAssertNotNil(uk[item.rawValue]) }
    }
}
