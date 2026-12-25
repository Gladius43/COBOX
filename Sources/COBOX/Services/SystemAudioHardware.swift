import CoreAudio
import Foundation

@MainActor
protocol AudioRouteHardware: AnyObject {
    func observe(_ routes: [AudioRoute], changed: @escaping @MainActor () -> Void)
    func stopObserving()
    func defaultID(for route: AudioRoute) -> AudioDeviceID?
    func setDefault(_ route: AudioRoute, to id: AudioDeviceID) -> OSStatus
    func devices() -> [AudioRouteDevice]
    func describe(_ id: AudioDeviceID) -> AudioRouteDevice?
}

/// Only reads route metadata and changes system defaults. Never opens an input stream.
@MainActor
final class SystemAudioHardware: AudioRouteHardware {
    private let system = AudioObjectID(kAudioObjectSystemObject)
    private var registeredAddresses: [AudioObjectPropertyAddress] = []
    private var listener: AudioObjectPropertyListenerBlock?

    func stopObserving() {
        if let listener {
            for var address in registeredAddresses {
                AudioObjectRemovePropertyListenerBlock(system, &address, .main, listener)
            }
        }
        registeredAddresses.removeAll()
        listener = nil
    }

    func observe(_ routes: [AudioRoute], changed: @escaping @MainActor () -> Void) {
        let block: AudioObjectPropertyListenerBlock = { _, _ in
            Task { @MainActor in changed() }
        }
        listener = block
        for selector in routes.map(\.selector) + [kAudioHardwarePropertyDevices] {
            var address = Self.address(selector)
            if AudioObjectAddPropertyListenerBlock(system, &address, .main, block) == noErr {
                registeredAddresses.append(address)
            }
        }
    }

    func defaultID(for route: AudioRoute) -> AudioDeviceID? {
        guard let id = unsignedProperty(system, route.selector),
              id != kAudioObjectUnknown else { return nil }
        return id
    }

    func setDefault(_ route: AudioRoute, to id: AudioDeviceID) -> OSStatus {
        var address = Self.address(route.selector)
        var value = id
        return AudioObjectSetPropertyData(system, &address, 0, nil,
            UInt32(MemoryLayout<AudioDeviceID>.size), &value)
    }

    func devices() -> [AudioRouteDevice] {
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

    func describe(_ id: AudioDeviceID) -> AudioRouteDevice? {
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
            canBeDefaultInput: unsignedProperty(id, kAudioDevicePropertyDeviceCanBeDefaultDevice,
                scope: kAudioObjectPropertyScopeInput) == 1,
            inputSource: transport == .builtIn ? unsignedProperty(id, kAudioDevicePropertyDataSource,
                scope: kAudioObjectPropertyScopeInput) : nil,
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
        case .input: return kAudioHardwarePropertyDefaultInputDevice
        case .output: return kAudioHardwarePropertyDefaultOutputDevice
        case .systemOutput: return kAudioHardwarePropertyDefaultSystemOutputDevice
        }
    }
}
