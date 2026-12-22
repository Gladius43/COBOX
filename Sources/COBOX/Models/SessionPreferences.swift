import Foundation

/// Records the selected display and the absolute deadline of an active focus timer.
struct SessionPreferences {
    let mode: Display
    let focusUntil: Date?
    let duration: Int

    static func load(from defaults: UserDefaults, at date: Date,
                     weatherEnabled: Bool, afterTimer: Display = .weekly) -> Self {
        let savedMode = defaults.string(forKey: "mode").flatMap(Display.init(rawValue:)) ?? .cycle

        if savedMode == .focus {
            let duration = defaults.integer(forKey: "duration")
            if let until = defaults.object(forKey: "focusUntil") as? Date,
               (1...3600).contains(duration), until > date,
               until.timeIntervalSince(date).isFinite {
                // If the system clock moved backwards, keep the timer within its original duration.
                let deadline = min(until, date.addingTimeInterval(Double(duration)))
                return Self(mode: .focus, focusUntil: deadline, duration: duration)
            }
            return Self(mode: afterTimer, focusUntil: nil, duration: 1500)
        }

        let mode = savedMode == .weather && !weatherEnabled ? .weekly : savedMode
        return Self(mode: mode, focusUntil: nil, duration: 1500)
    }

    static func save(mode: Display, focusUntil: Date?, duration: Int,
                     to defaults: UserDefaults) {
        if mode == .focus, let until = focusUntil, (1...3600).contains(duration) {
            defaults.set(until, forKey: "focusUntil")
            defaults.set(duration, forKey: "duration")
            defaults.set(mode.rawValue, forKey: "mode")
        } else {
            defaults.set((mode == .focus ? Display.weekly : mode).rawValue, forKey: "mode")
            defaults.removeObject(forKey: "focusUntil")
            defaults.removeObject(forKey: "duration")
        }
    }
}
