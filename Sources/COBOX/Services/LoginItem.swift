import Foundation
import ServiceManagement

/// The installed app is its own login item. macOS owns registration and approval.
@MainActor
enum LoginItem {
    static var status: SMAppService.Status { SMAppService.mainApp.status }
    static var enabled: Bool { status == .enabled }
    static var needsApproval: Bool { status == .requiresApproval }

    /// A registered item may still require the user's approval in System Settings.
    static var registered: Bool {
        isRegistered(status)
    }

    static func setEnabled(_ enabled: Bool) throws {
        let service = SMAppService.mainApp
        // Preserve explicit choices made in System Settings. A pending approval
        // is already registered, and must be approved there instead of retried.
        guard isRegistered(service.status) != enabled else { return }
        do {
            if enabled {
                try service.register()
            } else {
                try service.unregister()
            }
        } catch {
            // System Settings can change the item's state between the status
            // check and the operation. Treat an already satisfied request as success.
            guard isRegistered(service.status) != enabled else { return }
            throw RegistrationError(enabled: enabled, underlying: error)
        }
    }

    static func openSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    private static func isRegistered(_ status: SMAppService.Status) -> Bool {
        status == .enabled || status == .requiresApproval
    }

    private struct RegistrationError: LocalizedError {
        let enabled: Bool
        let underlying: Error

        var errorDescription: String? {
            let format = enabled
                ? T("Could not enable launch at login. %@")
                : T("Could not disable launch at login. %@")
            return String(format: format, underlying.localizedDescription)
        }
    }
}
