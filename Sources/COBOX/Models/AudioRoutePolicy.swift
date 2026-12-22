import Foundation

enum AudioRoute: String, CaseIterable {
    case output
    case systemOutput

    var preferenceKey: String { "audioGuardLastRoute.\(rawValue)" }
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
    let canBeDefaultOutput: Bool
    let canBeDefaultSystemOutput: Bool

    var hasTimeBoxName: Bool {
        ["timebox-audio", "timebox"].contains(name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
    }

    var isTimeBox: Bool { hasTimeBoxName && transport == .bluetooth }

    func isEligible(for route: AudioRoute) -> Bool {
        guard alive, !uid.isEmpty else { return false }
        switch route {
        case .output: return canBeDefaultOutput
        case .systemOutput: return canBeDefaultSystemOutput
        }
    }

    func isSafeAlternative(for route: AudioRoute) -> Bool {
        isEligible(for: route) && !isTimeBox &&
            !(hasTimeBoxName && transport == .unknown)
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

    /// Prefer the last independently selected route, then the Mac's built-in speaker.
    /// If there is no eligible replacement, keep the current route.
    static func replacement(for route: AudioRoute, current: AudioRouteDevice,
                            rememberedUID: String?, available: [AudioRouteDevice]) -> AudioRouteDevice? {
        guard current.isTimeBox else { return nil }
        let alternatives = available.filter { $0.isSafeAlternative(for: route) && $0.id != current.id }
        if let rememberedUID, let remembered = alternatives.first(where: { $0.uid == rememberedUID }) {
            return remembered
        }
        return alternatives.first(where: \.isBuiltInSpeaker) ??
            alternatives.first(where: { $0.transport == .builtIn })
    }
}
