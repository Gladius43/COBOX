import Foundation

enum AudioRoute: String, CaseIterable {
    case input
    case output
    case systemOutput

    // Input always targets the Mac microphone. Never store a previous microphone.
    var preferenceKey: String? { self == .input ? nil : "audioGuardLastRoute.\(rawValue)" }
}

struct AudioRouteDevice {
    enum Transport {
        case bluetooth
        case builtIn
        case other
        case unknown
    }

    let id: UInt32
    let uid: String
    let name: String
    let transport: Transport
    let alive: Bool
    let canBeDefaultInput: Bool
    let inputSource: UInt32?
    let canBeDefaultOutput: Bool
    let canBeDefaultSystemOutput: Bool

    var hasTimeBoxName: Bool {
        ["timebox-audio", "timebox"].contains(name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
    }

    var isTimeBox: Bool { hasTimeBoxName && transport == .bluetooth }

    func isEligible(for route: AudioRoute) -> Bool {
        guard alive, !uid.isEmpty else { return false }
        switch route {
        case .input: return canBeDefaultInput
        case .output: return canBeDefaultOutput
        case .systemOutput: return canBeDefaultSystemOutput
        }
    }

    func isSafeAlternative(for route: AudioRoute) -> Bool {
        if route == .input { return isBuiltInMicrophone }
        return isEligible(for: route) && !isTimeBox &&
            !(hasTimeBoxName && transport == .unknown)
    }

    var isBuiltInMicrophone: Bool {
        guard transport == .builtIn, isEligible(for: .input) else { return false }
        // Core Audio can label a headset jack or line input as built-in too.
        // Prefer the active 'imic' source. Dedicated mics may lack a source selector.
        if let inputSource { return inputSource == 0x696D6963 }
        return uid == "BuiltInMicrophoneDevice"
    }

    func requiresCorrection(for route: AudioRoute) -> Bool {
        route == .input ? !isBuiltInMicrophone : isTimeBox
    }

    var isBuiltInSpeaker: Bool {
        transport == .builtIn && uid.lowercased().contains("speaker")
    }
}

enum AudioRoutePolicy {
    static func soundTarget(in devices: [AudioRouteDevice]) -> AudioRouteDevice? {
        let outputs = devices.filter { $0.isTimeBox && $0.isEligible(for: .output) }
        return outputs.count == 1 ? outputs.first : nil
    }

    /// For outputs, prefer the last independent selection, then the built-in speaker.
    /// For input, only the internal microphone is eligible.
    static func replacement(for route: AudioRoute, current: AudioRouteDevice,
                            rememberedUID: String?, available: [AudioRouteDevice]) -> AudioRouteDevice? {
        guard current.requiresCorrection(for: route) else { return nil }
        let alternatives = available.filter { $0.isSafeAlternative(for: route) && $0.id != current.id }
        if route == .input { return alternatives.first }
        if let rememberedUID, let remembered = alternatives.first(where: { $0.uid == rememberedUID }) {
            return remembered
        }
        return alternatives.first(where: \.isBuiltInSpeaker) ??
            alternatives.first(where: { $0.transport == .builtIn })
    }
}
