import XCTest
@testable import COBOX

final class CobyTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_900_000_000)
    private func item(_ key: String, script: Bool = false, age: Double = 100) -> WorkItem {
        WorkItem(id: .init(origin: script ? .script : .chat, key: key, run: "run-\(key)"),
                 name: key, started: now.addingTimeInterval(-age))
    }

    func testOnlyPinnedRunCanInterruptAndPinExpires() {
        var a = Activity()
        var chat = item("chat"), job = item("job", script: true), other = item("other", script: true)
        XCTAssertNil(a.update([chat,job,other], now: now))
        XCTAssertEqual(a.chatCount,1)
        XCTAssertNil(a.pinned)
        a.select(job.id)
        job.percent = 68
        chat.question = 1
        other.phase = .failed
        XCTAssertNil(a.update([chat,job,other], now: now))
        XCTAssertEqual(a.pinned?.percent,68)
        job.phase = .review
        job.issues = 3
        XCTAssertEqual(a.update([job,chat],now: now), Notice(signal: .review, issues: 3))
        XCTAssertNil(a.pin)
        XCTAssertNil(a.update([job,chat],now: now))
        a.select(chat.id)
        XCTAssertNil(a.update([],now: now))
        XCTAssertNil(a.update([],now: now.addingTimeInterval(11)))
        XCTAssertNil(a.pin)
    }

    func testChatGroupOnlyLastAnswerChimesAndQuestionsDoNotRepeat() {
        var a = Activity()
        var first = item("a"), second = item("b")
        XCTAssertNil(a.update([first,second], now: now))
        XCTAssertEqual(a.chatCount,2)
        first.phase = .finished
        XCTAssertNil(a.update([first,second], now: now))
        second.question = 5
        XCTAssertEqual(a.update([second],now: now)?.signal, .question)
        XCTAssertNil(a.update([second],now: now))
        second.phase = .finished
        XCTAssertEqual(a.update([second],now: now), Notice(signal: .reply))
        XCTAssertNil(a.update([second],now: now))
    }

    func testShortChatSilentAndInterruptedOrUnpinnedJobsNeverSucceed() {
        var a = Activity()
        var short = item("a", age: 20), job = item("b", script: true)
        XCTAssertNil(a.update([short,job], now: now))
        job.phase = .finished
        XCTAssertNil(a.update([short,job],now: now))
        short.phase = .finished
        XCTAssertEqual(a.update([short],now: now), Notice(signal: .reply, audible: false))
        short.phase = .running
        XCTAssertNil(a.update([short],now: now))
        short.phase = .interrupted
        XCTAssertNil(a.update([short],now: now))
    }

    func testPinnedChatCompletesWhileOthersRun() {
        var a = Activity()
        var first = item("first")
        let second = item("second")
        XCTAssertNil(a.update([first,second],now: now))
        a.select(first.id)
        first.phase = .finished
        XCTAssertEqual(a.update([first,second],now: now)?.signal,.reply)
        XCTAssertNil(a.pin)
        XCTAssertEqual(a.chatCount,1)
    }

    func testEveryCobyFrameFitsAndPaletteIsDistinct() {
        var signatures = Set<[UInt16]>()
        for mood in Frame.Mood.allCases {
            let f = Frame.coby(mood,tick: 0)
            XCTAssertTrue(signatures.insert(f.pixels).inserted)
            for t in 0..<12 { XCTAssertEqual(Frame.coby(mood,tick:t).command.count,187) }
        }
        for s in Signal.allCases {
            let f = Frame.signal(Notice(signal:s, issues:99),tick:0)
            XCTAssertEqual(f.command.count,187)
            XCTAssertTrue(f.pixels.contains { $0 > 0 })
        }
        XCTAssertEqual(Frame.weekly(nil,timeFraction:0.5),.unavailable)
        XCTAssertEqual(Frame.weekly(35,timeFraction:nil),.quota(35))
        let f = Frame.weekly(36,timeFraction:4.0/7)
        XCTAssertEqual(f.pixels.suffix(11).filter { $0 == 0x59F }.count,6)
        XCTAssertEqual(f.pixels.prefix(110), Frame.quota(36).pixels.prefix(110))
    }

    func testQuietHoursAndPCM() throws {
        var settings = CobySettings()
        XCTAssertEqual(settings.access,.off)
        XCTAssertTrue(settings.silent(hour:22))
        XCTAssertTrue(settings.silent(hour:7))
        XCTAssertFalse(settings.silent(hour:8))
        settings.fromHour = 9
        settings.untilHour = 12
        XCTAssertTrue(settings.silent(hour:10))
        XCTAssertFalse(settings.silent(hour:15))
        settings[.reply].sound = false
        let roundTrip = try JSONDecoder().decode(CobySettings.self, from: JSONEncoder().encode(settings))
        XCTAssertFalse(roundTrip[.reply].sound)
        XCTAssertTrue(roundTrip[.question].sound)
        for signal in Signal.allCases {
            let samples = Chime.samples(signal, volume:100)
            XCTAssertTrue(samples.prefix(8000).allSatisfy { $0 == 0 })
            XCTAssertGreaterThan(samples.max()!, 1000)
            XCTAssertLessThan(samples.max()!, 16000)
            XCTAssertEqual(Chime.samples(signal,volume:0).max(),0)
        }
    }

    func testPaceTracksOnlyObservedIntervalsAndResets() throws {
        var pace = QuotaPace()
        let end = now.addingTimeInterval(86400*4+3600)
        for minute in 0...60 {
            let w = QuotaWindow(remaining: 40 - minute/15, resetsAt: end)
            XCTAssertFalse(pace.record(w, at: now.addingTimeInterval(60*Double(minute)), active: 120))
        }
        let estimate = try XCTUnwrap(pace.estimate(at:now.addingTimeInterval(3600)))
        XCTAssertEqual(estimate.dailyBudget,9,accuracy:0.01)
        XCTAssertEqual(estimate.activeHours,9)
        XCTAssertEqual(estimate.onTrack,false)
        XCTAssertEqual(pace.activeSeconds,3600)
        XCTAssertFalse(pace.record(.init(remaining:3,resetsAt:end),at:end.addingTimeInterval(-10),active:300))
        XCTAssertEqual(pace.spent,4)
        XCTAssertTrue(pace.record(.init(remaining:100,resetsAt:end.addingTimeInterval(604800)),at:end,active:60))
        XCTAssertNil(pace.estimate(at:end)?.activeHours)
        XCTAssertEqual(pace.spent,0)
        XCTAssertNil(QuotaPace.fraction(until: end, at: end))
        XCTAssertNil(QuotaPace.fraction(until: nil, at: now))
    }

    func testReportsRejectMalformedInputsAndExpire() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let r = TaskReporter(folder:folder)
        defer { try? FileManager.default.removeItem(at: folder) }
        let id = try r.run(["start","Sample"],now:now)
        XCTAssertThrowsError(try r.run(["start",""],now:now))
        XCTAssertThrowsError(try r.run(["update","../x","1","2"],now:now))
        XCTAssertThrowsError(try r.run(["update",id,"10","0"],now:now))
        XCTAssertThrowsError(try r.run(["update",id,"11","10"],now:now))
        _ = try r.run(["update",id,"680","1000"],now:now)
        XCTAssertEqual(r.current(at:now).first?.percent,68)
        XCTAssertTrue(r.current(at:now.addingTimeInterval(901)).isEmpty)
        _ = try r.run(["review",id,"3"],now:now)
        XCTAssertEqual(r.current(at:now).first?.issues,3)
        XCTAssertThrowsError(try r.run(["finish",id],now:now))
        XCTAssertTrue(r.current(at:now.addingTimeInterval(31)).isEmpty)
    }
}
