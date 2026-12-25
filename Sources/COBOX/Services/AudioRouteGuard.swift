import CoreAudio
import Foundation
import OSLog

/// Keep automatic Bluetooth audio hand-offs away from TimeBox while retaining its RFCOMM display connection.
@MainActor
final class AudioRouteGuard {
    private let preferences: UserDefaults
    private let logger = Logger(subsystem: "local.cobox.timebox", category: "AudioRouteGuard")
    private let hardware: AudioRouteHardware
    private var routes: [AudioRoute] = []
    private var lastRefresh: TimeInterval = -Double.infinity
    private var refreshing = false

    private struct RestoreAttempt {
        let target: AudioDeviceID
        let retryAt: TimeInterval
        let accepted: Bool
    }

    private var pendingRestores: [AudioRoute: RestoreAttempt] = [:]

    init(preferences: UserDefaults = .standard, hardware: AudioRouteHardware? = nil) {
        self.preferences = preferences
        self.hardware = hardware ?? SystemAudioHardware()
    }

    func configure(outputs: Bool, microphone: Bool) {
        let enabled = AudioRoute.allCases.filter { $0 == .input ? microphone : outputs }
        guard enabled != routes else { return }
        stop()
        guard !enabled.isEmpty else { return }
        routes = enabled
        hardware.observe(routes) { [weak self] in self?.refresh(force: true) }
        refresh(force: true)
        if microphone {
            let builtIn = hardware.defaultID(for: .input).flatMap(hardware.describe)?.isBuiltInMicrophone == true
            logger.notice("Microphone protection enabled, builtInDefault=\(builtIn, privacy: .public)")
        }
    }

    func stop() {
        routes = []
        lastRefresh = -Double.infinity
        pendingRestores.removeAll()
        hardware.stopObserving()
    }

    /// Route notifications are primary. Poll too in case a Bluetooth event arrives early.
    func refresh() {
        refresh(force: false)
    }

    private func refresh(force: Bool) {
        let now = ProcessInfo.processInfo.systemUptime
        guard !routes.isEmpty, !refreshing, force || now - lastRefresh >= 2 else { return }
        lastRefresh = now
        refreshing = true
        defer { refreshing = false }

        let current = routes.compactMap { route -> (AudioRoute, AudioRouteDevice)? in
            guard let id = hardware.defaultID(for: route), let device = hardware.describe(id) else { return nil }
            return (route, device)
        }
        // Only outputs keep a previous UID. Input follows the internal mic exclusively.
        for (route, device) in current where device.isSafeAlternative(for: route) {
            if let attempt = pendingRestores.removeValue(forKey: route),
               attempt.accepted, attempt.target == device.id {
                logger.notice("Confirmed protected audio route: \(route.rawValue, privacy: .public)")
            }
            if let key = route.preferenceKey, preferences.string(forKey: key) != device.uid {
                preferences.set(device.uid, forKey: key)
            }
        }

        let blocked = current.filter { $0.1.requiresCorrection(for: $0.0) }
        guard !blocked.isEmpty else { return }
        let available = hardware.devices()
        for (route, device) in blocked {
            if let attempt = pendingRestores[route], now < attempt.retryAt { continue }
            guard let replacement = AudioRoutePolicy.replacement(
                for: route, current: device,
                rememberedUID: route.preferenceKey.flatMap { preferences.string(forKey: $0) }, available: available
            ) else { continue }

            // The user or the OS may have changed this route while devices were enumerated.
            guard hardware.defaultID(for: route) == device.id,
                  hardware.describe(device.id)?.requiresCorrection(for: route) == true,
                  hardware.describe(replacement.id)?.isSafeAlternative(for: route) == true else { continue }
            restore(route, to: replacement.id)
        }
    }

    private func restore(_ route: AudioRoute, to id: AudioDeviceID) {
        let result = hardware.setDefault(route, to: id)
        // HAL can commit property changes asynchronously. Wait for a subsequent
        // observation before declaring success or attempting another write.
        pendingRestores[route] = RestoreAttempt(target: id,
            retryAt: ProcessInfo.processInfo.systemUptime + (result == noErr ? 2 : 5),
            accepted: result == noErr)
        if result == noErr {
            logger.notice("Requested protected audio route: \(route.rawValue, privacy: .public)")
        } else {
            logger.error("Audio route restoration failed: \(route.rawValue, privacy: .public), status=\(result, privacy: .public)")
        }
    }

    func timeBoxOutput() -> AudioRouteDevice? {
        AudioRoutePolicy.soundTarget(in: hardware.devices())
    }
}
