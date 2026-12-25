import XCTest
@testable import COBOX

final class AudioRoutePolicyTests: XCTestCase {
    private func device(_ id: UInt32, _ name: String, _ transport: AudioRouteDevice.Transport,
                        uid: String? = nil, alive: Bool = true,
                        input: Bool = false, source: UInt32? = nil,
                        output: Bool = true, system: Bool = true) -> AudioRouteDevice {
        AudioRouteDevice(id: id, uid: uid ?? "test-\(id)", name: name, transport: transport,
            alive: alive, canBeDefaultInput: input, inputSource: source,
            canBeDefaultOutput: output, canBeDefaultSystemOutput: system)
    }

    func testInputUsesOnlyAnEligibleInternalMic() {
        let box = device(1, "TimeBox-audio", .bluetooth, input: true)
        let usb = device(2, "USB mic", .other, input: true)
        let line = device(3, "Line input", .builtIn, input: true, source: 0x6C696E65)
        let speaker = device(4, "Speakers", .builtIn, source: 0x696D6963)
        let gone = device(5, "Disconnected", .builtIn, alive: false, input: true, source: 0x696D6963)
        let mic = device(6, "Мікрофон MacBook Pro", .builtIn, input: true, source: 0x696D6963, output: false)
        let others = [box,usb,line,speaker,gone]
        XCTAssertNil(AudioRoutePolicy.replacement(for: .input, current: box, rememberedUID: usb.uid, available: others))
        for current in [box,usb,line] {
            XCTAssertEqual(AudioRoutePolicy.replacement(for: .input, current: current,
                rememberedUID: usb.uid, available: others + [mic])?.id, mic.id)
        }
        XCTAssertNil(AudioRoutePolicy.replacement(for: .input, current: mic, rememberedUID: nil, available: others))
        XCTAssertNil(AudioRoute.input.preferenceKey)
    }

    func testBuiltInUIDFallbackCannotOverrideAnExternalSource() {
        let uid = "BuiltInMicrophoneDevice"
        XCTAssertTrue(device(1,"Mic",.builtIn,uid:uid,input:true).isBuiltInMicrophone)
        XCTAssertFalse(device(2,"Mic",.builtIn,uid:uid,input:true,source:0x656D6963).isBuiltInMicrophone)
        XCTAssertFalse(device(3,"Mic",.bluetooth,uid:uid,input:true,source:0x696D6963).isBuiltInMicrophone)
        XCTAssertFalse(device(4,"Mic",.unknown,uid:uid,input:true).isBuiltInMicrophone)
        XCTAssertFalse(device(5,"Mic",.builtIn,uid:"",input:true,source:0x696D6963).isBuiltInMicrophone)
    }

    func testChimesNeverChooseAmbiguousMissingOrUnrelatedDevices() {
        let speaker = device(1, "Speakers", .builtIn)
        let input = device(2, "TimeBox-audio", .bluetooth, output: false)
        let target = device(3, "TimeBox-audio", .bluetooth)
        XCTAssertNil(AudioRoutePolicy.soundTarget(in: [speaker,input]))
        XCTAssertNil(AudioRoutePolicy.soundTarget(in: [target, device(4,"TimeBox",.bluetooth)]))
        XCTAssertEqual(AudioRoutePolicy.soundTarget(in: [speaker,input,target])?.id,3)
    }

    func testOnlyExactBluetoothTimeBoxNamesAreProtected() {
        XCTAssertTrue(device(1, "TimeBox-audio", .bluetooth).isTimeBox)
        XCTAssertTrue(device(2, "TimeBox", .bluetooth).isTimeBox)
        XCTAssertFalse(device(3, "TimeBox", .other).isTimeBox)
        XCTAssertFalse(device(4, "My TimeBox", .bluetooth).isTimeBox)
        XCTAssertFalse(device(5, "TimeBox Mini", .bluetooth).isTimeBox)
        XCTAssertFalse(device(6, "TimeBox", .unknown).isTimeBox)
        XCTAssertFalse(device(7, "TimeBox", .unknown).isSafeAlternative(for: .output))
    }

    func testNeverChangesUnrelatedCurrentDefault() {
        let external = device(1, "USB interface", .other)
        let speaker = device(2, "Speakers", .builtIn, uid: "BuiltInSpeakerDevice")
        XCTAssertNil(AudioRoutePolicy.replacement(for: .output, current: external,
            rememberedUID: speaker.uid, available: [external, speaker]))
    }

    func testPreferredRoutesAreIndependentAndEligible() {
        let timeBox = device(1, "TimeBox-audio", .bluetooth)
        let headphones = device(2, "Other headphones", .bluetooth, system: false)
        let speaker = device(3, "Speakers", .builtIn, uid: "BuiltInSpeakerDevice")
        let mixer = device(4, "Mixer", .other)
        let available = [timeBox, headphones, speaker, mixer]
        XCTAssertEqual(AudioRoutePolicy.replacement(for: .output, current: timeBox,
            rememberedUID: headphones.uid, available: available)?.id, headphones.id)
        XCTAssertEqual(AudioRoutePolicy.replacement(for: .systemOutput, current: timeBox,
            rememberedUID: mixer.uid, available: available)?.id, mixer.id)
        XCTAssertEqual(AudioRoutePolicy.replacement(for: .systemOutput, current: timeBox,
            rememberedUID: headphones.uid, available: available)?.id, speaker.id)
    }

    func testBuiltInSpeakerFallbackAndUnavailableAlternatives() {
        let timeBox = device(1, "TimeBox", .bluetooth)
        let disconnected = device(2, "Old output", .other, alive: false)
        let headphoneJack = device(3, "Headphone jack", .builtIn)
        let speaker = device(4, "Laptop output", .builtIn, uid: "BuiltInSpeakerDevice")
        let external = device(5, "Available external output", .other)
        let available = [timeBox, disconnected, headphoneJack, speaker, external]
        XCTAssertEqual(AudioRoutePolicy.replacement(for: .output, current: timeBox,
            rememberedUID: disconnected.uid, available: available)?.id, speaker.id)
        XCTAssertEqual(AudioRoutePolicy.replacement(for: .output, current: timeBox,
            rememberedUID: nil, available: [headphoneJack])?.id, headphoneJack.id)
        XCTAssertNil(AudioRoutePolicy.replacement(for: .output, current: timeBox,
            rememberedUID: nil, available: [timeBox, disconnected, external]))
    }
}
