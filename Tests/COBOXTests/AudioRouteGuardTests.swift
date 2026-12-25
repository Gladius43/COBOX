import CoreAudio
import XCTest
@testable import COBOX

/// Exercise route notifications without switching a real microphone or opening a stream.
@MainActor
private final class FakeAudioHardware: AudioRouteHardware {
    let mic = AudioRouteDevice(id: 1, uid: "BuiltInMicrophoneDevice", name: "Mic", transport: .builtIn,
        alive: true, canBeDefaultInput: true, inputSource: 0x696D6963,
        canBeDefaultOutput: false, canBeDefaultSystemOutput: false)
    let speaker = AudioRouteDevice(id: 2, uid: "BuiltInSpeakerDevice", name: "Speaker", transport: .builtIn,
        alive: true, canBeDefaultInput: false, inputSource: nil,
        canBeDefaultOutput: true, canBeDefaultSystemOutput: true)
    let boxInput = AudioRouteDevice(id: 3, uid: "box-in", name: "TimeBox-audio", transport: .bluetooth,
        alive: true, canBeDefaultInput: true, inputSource: nil,
        canBeDefaultOutput: false, canBeDefaultSystemOutput: false)
    let boxOutput = AudioRouteDevice(id: 4, uid: "box-out", name: "TimeBox-audio", transport: .bluetooth,
        alive: true, canBeDefaultInput: false, inputSource: nil,
        canBeDefaultOutput: true, canBeDefaultSystemOutput: true)
    var defaults: [AudioRoute: AudioDeviceID] = [.input: 1, .output: 2, .systemOutput: 2]
    var writes: [AudioRoute] = []
    var observed: [AudioRoute] = []
    var changed: (@MainActor () -> Void)?
    var hasMic = true
    var duringEnumeration: (() -> Void)?

    func observe(_ routes: [AudioRoute], changed: @escaping @MainActor () -> Void) {
        observed = routes
        self.changed = changed
    }
    func stopObserving() { observed = []; changed = nil }
    func defaultID(for route: AudioRoute) -> AudioDeviceID? { defaults[route] }
    func setDefault(_ route: AudioRoute, to id: AudioDeviceID) -> OSStatus {
        writes.append(route)
        defaults[route] = id
        return noErr
    }
    private var list: [AudioRouteDevice] { [speaker, boxInput, boxOutput] + (hasMic ? [mic] : []) }
    func devices() -> [AudioRouteDevice] {
        let candidates = list
        duringEnumeration?()
        return candidates
    }
    func describe(_ id: AudioDeviceID) -> AudioRouteDevice? { list.first { $0.id == id } }
}

final class AudioRouteGuardTests: XCTestCase {
    @MainActor
    private func withGuard(_ test: (AudioRouteGuard, FakeAudioHardware) -> Void) {
        let suite = "COBOXTests.AudioGuard.\(UUID().uuidString)"
        let prefs = UserDefaults(suiteName: suite)!
        let hw = FakeAudioHardware()
        let guarder = AudioRouteGuard(preferences: prefs, hardware: hw)
        defer { guarder.stop(); prefs.removePersistentDomain(forName: suite) }
        test(guarder, hw)
    }

    @MainActor func testReconnectRepairsAllDefaultsAndKeepsChimesSeparate() async {
        withGuard { guarder, hw in
            guarder.configure(outputs: true, microphone: true)
            XCTAssertTrue(hw.writes.isEmpty)
            XCTAssertEqual(Set(hw.observed),Set(AudioRoute.allCases))
            for _ in 0..<2 {
                hw.defaults = [.input: 3, .output: 4, .systemOutput: 4]
                hw.changed?()
                XCTAssertEqual(hw.defaults,[.input: 1, .output: 2, .systemOutput: 2])
                hw.changed?()
                XCTAssertEqual(hw.writes.count,3)
                hw.writes.removeAll()
            }
            XCTAssertEqual(guarder.timeBoxOutput()?.id,hw.boxOutput.id)
            XCTAssertTrue(hw.writes.isEmpty)
        }
    }

    @MainActor func testMicrophoneOnlyOnLaunchAndWake() async {
        withGuard { guarder, hw in
            hw.defaults = [.input: 3, .output: 4, .systemOutput: 4]
            guarder.configure(outputs: false, microphone: true)
            XCTAssertEqual(hw.observed,[.input])
            XCTAssertEqual(hw.writes,[.input])
            XCTAssertEqual(hw.defaults,[.input: 1, .output: 4, .systemOutput: 4])
            guarder.stop()
            XCTAssertNil(hw.changed)
            hw.defaults[.input] = 3
            guarder.refresh()
            XCTAssertEqual(hw.defaults[.input],3)
            guarder.configure(outputs: false, microphone: true)
            XCTAssertEqual(hw.defaults[.input],1)
            XCTAssertEqual(hw.writes,[.input,.input])
        }
    }

    @MainActor func testOutputProtectionCanRunWithoutMicrophoneProtection() async {
        withGuard { guarder, hw in
            guarder.configure(outputs: true, microphone: true)
            guarder.configure(outputs: true, microphone: false)
            hw.defaults = [.input: 3, .output: 4, .systemOutput: 4]
            hw.changed?()
            XCTAssertFalse(hw.observed.contains(.input))
            XCTAssertEqual(hw.defaults,[.input: 3, .output: 2, .systemOutput: 2])
            guarder.configure(outputs: false, microphone: false)
            XCTAssertNil(hw.changed)
        }
    }

    @MainActor func testMissingOrDisappearingMicNeverFallsBackToAnotherInput() async {
        withGuard { guarder, hw in
            hw.hasMic = false
            hw.defaults[.input] = 3
            guarder.configure(outputs: false, microphone: true)
            XCTAssertTrue(hw.writes.isEmpty)
            hw.hasMic = true
            hw.duringEnumeration = { hw.hasMic = false }
            hw.changed?()
            XCTAssertTrue(hw.writes.isEmpty)
            hw.duringEnumeration = nil
            hw.hasMic = true
            hw.changed?()
            XCTAssertEqual(hw.defaults[.input],1)
        }
    }
}
