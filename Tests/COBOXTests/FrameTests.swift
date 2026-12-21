import XCTest
@testable import COBOX

final class FrameTests: XCTestCase {
    func testPacketAndHardwareResponse() {
        XCTAssertEqual(Timebox.packet(Timebox.clock), [1,5,0,0x45,0,3,4,0x4b,0,2])
        var decoder = Timebox.Decoder()
        XCTAssertTrue(decoder.feed([0,5,72,69,76,76,79,0,1,6,0,4,9,85,3]).isEmpty)
        XCTAssertEqual(decoder.feed([5,0x6a,0,2,1,6,0,4,0x44,85,0,0xa3,0,2]),
                       [[4,9,85,2],[4,0x44,85,0]])
        XCTAssertTrue(decoder.feed([1,6,0,4,0x44,85,0,0xa2,0,2]).isEmpty)
    }
    func testRGB444AndLastNibble() {
        var f = Frame()
        f[0,0] = 0x123; f[1,0] = 0x456; f[10,10] = 0xABC
        XCTAssertEqual(Array(f.command.prefix(8)), [0x44,0,10,10,4,0x21,0x43,0x65])
        XCTAssertEqual(Array(f.command.suffix(2)), [0xBA,0x0C])
        var decoder = Timebox.Decoder()
        XCTAssertEqual(decoder.feed(Timebox.packet(f.command)), [f.command])
    }
    func testAllQuotaValues() {
        var forms = Set<[UInt16]>()
        for n in 0...100 {
            let frame = Frame.quota(n).dimmed(70)
            XCTAssertTrue(forms.insert(frame.pixels).inserted)
            XCTAssertEqual(frame.command.count,187)
            XCTAssertEqual(Frame(saved:frame.pixels.map(Int.init)), frame)
        }
        XCTAssertEqual(Frame.quota(92).pixels[99..<110].filter { $0 != 0 }.count,10)
        XCTAssertNotEqual(Frame.quota(nil),Frame.quota(0))
    }
    func testExpiryAndRotation() {
        let date = Date()
        let q = QuotaWindow(remaining: 73, resetsAt: date.addingTimeInterval(110))
        let snap = QuotaSnapshot(weekly:q, fiveHour:nil, fetchedAt:date)
        XCTAssertEqual(snap.valid(q,at:date),73)
        XCTAssertNil(snap.valid(q,at:date.addingTimeInterval(110)))
        XCTAssertNil(snap.valid(.init(remaining:12,resetsAt:nil),at:date.addingTimeInterval(180)))
        XCTAssertEqual(Display.cyclePage(seconds: 39, weather:true), .weekly)
        XCTAssertEqual(Display.cyclePage(seconds: 49, weather:true), .weekly)
        XCTAssertEqual(Display.cyclePage(seconds: 52, weather:false), .weekly)
        XCTAssertEqual(Display.cyclePage(seconds: 50, weather:true), .weather)
        XCTAssertEqual(Display.cyclePage(seconds: 60, weather:true), .weekly)
    }
}
