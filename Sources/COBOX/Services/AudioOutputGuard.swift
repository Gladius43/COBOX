import CoreAudio
import Foundation
import OSLog

/// Keep automatic Bluetooth audio hand-offs away from TimeBox while retaining its RFCOMM display connection.
@MainActor
final class AudioOutputGuard {
    private let preferences: UserDefaults
    private let logger = Logger(subsystem: "local.cobox.timebox", category: "AudioOutputGuard")
    private let system = AudioObjectID(kAudioObjectSystemObject)
    private var enabled = false
    private var lastRefresh: TimeInterval = -Double.infinity
    private var refreshing = false

    private struct RestoreAttempt {
        let target: AudioDeviceID
        let retryAt: TimeInterval
        let accepted: Bool
    }

    private var pendingRestores: [AudioRoute: RestoreAttempt] = [:]
    private var registeredAddresses: [AudioObjectPropertyAddress] = []
    private var listener: AudioObjectPropertyListenerBlock?

    init(preferences: UserDefaults = .standard) {
        self.preferences = preferences
    }

    func setEnabled(_ enabled: Bool) {
        guard self.enabled != enabled else { return }
        if enabled {
            self.enabled = true
            installListeners()
            // Capture available non-TimeBox routes before the next Bluetooth hand-off.
            refresh(force: true)
        } else {
            stop()
        }
    }

    func stop() {
        enabled = false
        lastRefresh = -Double.infinity
        pendingRestores.removeAll()
        if let listener {
            for var address in registeredAddresses {
                AudioObjectRemovePropertyListenerBlock(system, &address, .main, listener)
            }
        }
        registeredAddresses.removeAll()
        listener = nil
    }

    /// Listen for route changes and poll every two seconds as a fallback.
    func refresh() {
        refresh(force: false)
    }

    private func installListeners() {
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            Task { @MainActor [weak self] in
                self?.refresh(force: true)
            }
        }
        listener = block
        for selector in [kAudioHardwarePropertyDefaultOutputDevice,
                         kAudioHardwarePropertyDefaultSystemOutputDevice,
                         kAudioHardwarePropertyDevices] {
            var address = Self.address(selector)
            if AudioObjectAddPropertyListenerBlock(system, &address, .main, block) == noErr {
                registeredAddresses.append(address)
            }
        }
    }

    private func refresh(force: Bool) {
        let now = ProcessInfo.processInfo.systemUptime
        guard enabled, !refreshing, force || now - lastRefresh >= 2 else { return }
        lastRefresh = now
        refreshing = true
        defer { refreshing = false }

        let current = AudioRoute.allCases.compactMap { route -> (AudioRoute, AudioRouteDevice)? in
            guard let id = defaultID(for: route), let device = describe(id) else { return nil }
            return (route, device)
        }
        // Remember each valid route separately. Only enumerate replacement candidates
        // when either system default actually points to the protected speaker.
        for (route, device) in current where device.isSafeAlternative(for: route) {
            if let attempt = pendingRestores.removeValue(forKey: route),
               attempt.accepted, attempt.target == device.id {
                logger.notice("Confirmed non-TimeBox audio route: \(route.rawValue, privacy: .public)")
            }
            if preferences.string(forKey: route.preferenceKey) != device.uid {
                preferences.set(device.uid, forKey: route.preferenceKey)
            }
        }

        let blocked = current.filter { $0.1.isTimeBox }
        guard !blocked.isEmpty else { return }
        let available = outputDevices()
        for (route, device) in blocked {
            if let attempt = pendingRestores[route], now < attempt.retryAt { continue }
            guard let replacement = AudioRoutePolicy.replacement(
                for: route, current: device,
                rememberedUID: preferences.string(forKey: route.preferenceKey), available: available
            ) else { continue }

            // The user or the OS may have changed this route while devices were enumerated.
            guard defaultID(for: route) == device.id, describe(device.id)?.isTimeBox == true,
                  describe(replacement.id)?.isSafeAlternative(for: route) == true else { continue }
            restore(route, to: replacement.id)
        }
    }

    private func defaultID(for route: AudioRoute) -> AudioDeviceID? {
        guard let id = unsignedProperty(system, route.selector),
              id != kAudioObjectUnknown else { return nil }
        return id
    }

    private func restore(_ route: AudioRoute, to id: AudioDeviceID) {
        var address = Self.address(route.selector)
        var value = id
        let result = AudioObjectSetPropertyData(system, &address, 0, nil,
            UInt32(MemoryLayout<AudioDeviceID>.size), &value)
        // HAL can commit property changes asynchronously. Wait for a subsequent
        // observation before declaring success or attempting another write.
        pendingRestores[route] = RestoreAttempt(target: id,
            retryAt: ProcessInfo.processInfo.systemUptime + (result == noErr ? 2 : 5),
            accepted: result == noErr)
        if result == noErr {
            logger.notice("Requested non-TimeBox audio route: \(route.rawValue, privacy: .public)")
        } else {
            logger.error("Audio route restoration failed: \(route.rawValue, privacy: .public), status=\(result, privacy: .public)")
        }
    }

    func timeBoxOutput() -> AudioRouteDevice? {
        AudioRoutePolicy.soundTarget(in: outputDevices())
    }

    private func outputDevices() -> [AudioRouteDevice] {
        var address = Self.address(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr,
              size >= MemoryLayout<AudioDeviceID>.size,
              Int(size) % MemoryLayout<AudioDeviceID>.stride == 0 else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.stride)
        let result = ids.withUnsafeMutableBytes { buffer in
            AudioObjectGetPropertyData(system, &address, 0, nil, &size, buffer.baseAddress!)
        }
        guard result == noErr else { return [] }
        return ids.prefix(Int(size) / MemoryLayout<AudioDeviceID>.stride).compactMap(describe)
    }

    private func describe(_ id: AudioDeviceID) -> AudioRouteDevice? {
        guard id != kAudioObjectUnknown,
              let uid = stringProperty(id, kAudioDevicePropertyDeviceUID),
              let name = stringProperty(id, kAudioObjectPropertyName) else { return nil }
        let transport: AudioRouteDevice.Transport
        switch unsignedProperty(id, kAudioDevicePropertyTransportType) {
        case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE: transport = .bluetooth
        case kAudioDeviceTransportTypeBuiltIn: transport = .builtIn
        case nil, kAudioDeviceTransportTypeUnknown: transport = .unknown
        default: transport = .other
        }
        return AudioRouteDevice(
            id: id, uid: uid, name: name, transport: transport,
            alive: unsignedProperty(id, kAudioDevicePropertyDeviceIsAlive) == 1,
            canBeDefaultOutput: unsignedProperty(id, kAudioDevicePropertyDeviceCanBeDefaultDevice,
                scope: kAudioObjectPropertyScopeOutput) == 1,
            canBeDefaultSystemOutput: unsignedProperty(id, kAudioDevicePropertyDeviceCanBeDefaultSystemDevice,
                scope: kAudioObjectPropertyScopeOutput) == 1
        )
    }

    private static func address(_ selector: AudioObjectPropertySelector,
                                scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private func unsignedProperty(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector,
                                  scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> UInt32? {
        var address = Self.address(selector, scope: scope)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        let result = AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value)
        return result == noErr && size == MemoryLayout<UInt32>.size ? value : nil
    }

    private func stringProperty(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var address = Self.address(selector)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let result = AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value)
        guard result == noErr, let value else { return nil }
        return value.takeRetainedValue() as String
    }
}

private extension AudioRoute {
    var selector: AudioObjectPropertySelector {
        switch self {
        case .output: return kAudioHardwarePropertyDefaultOutputDevice
        case .systemOutput: return kAudioHardwarePropertyDefaultSystemOutputDevice
        }
    }
}
