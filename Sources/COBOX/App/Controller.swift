import AppKit
import OSLog

@MainActor
final class Controller: NSObject, NSApplicationDelegate, ObservableObject {
    private var statusBar: StatusBarController?
    private let link = BoxLink()
    private let audioGuard = AudioOutputGuard()
    private let logger = Logger(subsystem: "local.cobox.timebox", category: "refresh")
    private let prefs = UserDefaults.standard
    private let connectionGuide = ConnectionGuideWindow()
    private var offlineNotice = OfflineNotice()
    private var nextLoginStatus = Date.distantPast
    private var nextBatteryCheck = Date.distantPast
    private var batteryTask: Task<Void, Never>?
    private var batteryGeneration = 0
    private var timer: Timer?
    private var asleep = false
    private var nextQuota = Date.distantPast, nextWeather = Date.distantPast
    private var weatherFetched = Date.distantPast
    private var cycleStart = Date()
    private var focusUntil: Date?
    private var duration = 1500
    @Published private(set) var mode = Display.cycle
    @Published private(set) var page = Display.weekly
    @Published private(set) var status = T("Looking for TimeBox…")
    @Published private(set) var connected = false
    @Published private(set) var isConnecting = false
    @Published private(set) var loginEnabled = false
    @Published private(set) var loginNeedsApproval = false
    @Published private(set) var loginError: String?
    @Published private(set) var protectAudioOutput = true
    @Published private(set) var batterySnapshot: BatterySnapshot = .unknown
    @Published private(set) var batteryPowerPreference: BatteryPowerPreference = .automatic
    @Published private(set) var snapshot: QuotaSnapshot?
    @Published private(set) var quotaError: String?
    @Published private(set) var refreshing = false
    @Published private(set) var weatherEnabled = false
    @Published private(set) var weather: Forecast?
    @Published private(set) var weatherError: String?
    @Published private(set) var loadingWeather = false
    @Published private(set) var now = Date()
    @Published private(set) var picture = Frame.art(.smile)
    @Published private(set) var brightness = 70
    @Published private(set) var paused = false
    private var weatherTask: Task<Void, Never>?
    private var paintTask: Task<Void, Never>?

    var weekly: Int? { snapshot?.valid(snapshot?.weekly, at: now) }
    var short: Int? { snapshot?.valid(snapshot?.fiveHour, at: now) }
    var barLabel: String { weekly.map { "\($0)%" } ?? "–%" }
    var menuBatteryLabel: String {
        connected ? batteryPowerPreference.resolve(batterySnapshot).label : ""
    }
    var seconds: Int? { focusUntil.map { max(0, Int(ceil($0.timeIntervalSince(now)))) } }
    var currentWeather: Forecast? {
        guard let weather, now.timeIntervalSince(weatherFetched) < 1800 else { return nil }
        return weather.time == WeatherProvider.nextHour(after: now) ? weather : nil
    }

    var frame: Frame? {
        switch page {
        case .weekly: return .quota(weekly)
        case .fiveHours: return .quota(short)
        case .art: return picture
        case .weather: return currentWeather.map(Frame.weather) ?? .unavailable
        case .focus:
            guard let seconds else { return .unavailable }
            if seconds == 0 { return .art(.smile) }
            let number = seconds <= 60 ? seconds : (seconds + 59) / 60
            return .number(number, color: seconds <= 60 ? 0xFC3 : 0x83F,
                           fraction: Double(seconds) / Double(duration))
        case .clock, .room, .cycle: return nil
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        if let value = prefs.object(forKey: "brightness") as? Int { brightness = min(100, max(10,value)) }
        if let raw = prefs.array(forKey: "pixels") as? [Int], let p = Frame(saved: raw) { picture = p }
        weatherEnabled = prefs.bool(forKey: "weatherEnabled")
        paused = prefs.bool(forKey: "paused")
        protectAudioOutput = prefs.object(forKey: "protectAudioOutput") as? Bool ?? true
        batteryPowerPreference = prefs.string(forKey: "batteryPowerPreference")
            .flatMap(BatteryPowerPreference.init(rawValue:)) ?? .automatic
        audioGuard.setEnabled(protectAudioOutput)
        let session = SessionPreferences.load(from: prefs, at: Date(), weatherEnabled: weatherEnabled)
        mode = session.mode
        focusUntil = session.focusUntil
        duration = session.duration
        SessionPreferences.save(mode: mode, focusUntil: focusUntil, duration: duration, to: prefs)
        logger.notice("Restored display mode: \(self.mode.rawValue, privacy: .public)")
        link.report = { [weak self] message, ok in
            guard let self else { return }
            self.status = message
            let previouslyConnected = self.connected
            self.connected = ok
            if ok {
                if !previouslyConnected { self.nextBatteryCheck = .distantPast }
                self.offlineNotice.reset()
                self.connectionGuide.hide()
            } else if previouslyConnected {
                self.clearBattery()
            }
        }
        link.connecting = { [weak self] in self?.isConnecting = $0 }
        if paused { status = T("Display updates paused") }
        if CommandLine.arguments.contains("--enable-login-item") {
            setLoginEnabled(true)
        } else {
            updateLoginStatus()
        }
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(self, selector: #selector(sleep), name: NSWorkspace.willSleepNotification, object: nil)
        center.addObserver(self, selector: #selector(wake), name: NSWorkspace.didWakeNotification, object: nil)
        statusBar = StatusBarController(controller: self)
        DispatchQueue.main.async { [weak self] in self?.tick() }
        timer = Timer.scheduledTimer(timeInterval: 1, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        timer?.tolerance = 0.15
    }

    func applicationWillTerminate(_ notification: Notification) {
        timer?.invalidate()
        audioGuard.stop()
        clearBattery()
        weatherTask?.cancel()
        connectionGuide.hide()
        if !paused { link.restoreClock() }
    }
    @objc private func sleep() {
        asleep = true
        audioGuard.stop()
        clearBattery()
        offlineNotice.reset()
        connectionGuide.hide()
        if !paused { link.restoreClock() }
    }
    @objc private func wake() {
        audioGuard.setEnabled(protectAudioOutput)
        asleep = false
        nextQuota = .distantPast
        nextWeather = .distantPast
        tick()
    }

    @objc private func tick() {
        guard !asleep else { return }
        now = Date()
        audioGuard.refresh()
        if connected, now >= nextBatteryCheck { refreshBattery() }
        if now >= nextLoginStatus { updateLoginStatus() }
        if now >= nextQuota { refreshQuota() }
        if weatherEnabled, now >= nextWeather, !loadingWeather { refreshWeather() }
        if let until = focusUntil, now.timeIntervalSince(until) >= 12 { select(.weekly); return }
        render()
        if !paused { link.maintain() }
        if offlineNotice.shouldPresent(at: now, connected: connected, paused: paused) {
            connectionGuide.show(controller: self)
            logger.notice("TimeBox offline guide presented")
        }
    }

    func retryConnection() {
        guard !paused, !asleep else { return }
        render(force: true)
        link.maintain(manual: true)
    }

    func openBluetoothSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.BluetoothSettings") {
            NSWorkspace.shared.open(url)
        }
    }

    func setLoginEnabled(_ enabled: Bool) {
        do {
            try LoginItem.setEnabled(enabled)
            loginError = nil
        } catch {
            loginError = error.localizedDescription
            logger.error("Login item registration failed")
        }
        updateLoginStatus()
        logger.notice("Login item status: \(LoginItem.status.rawValue, privacy: .public)")
    }

    func setBatteryPowerPreference(_ preference: BatteryPowerPreference) {
        batteryPowerPreference = preference
        prefs.set(preference.rawValue, forKey: "batteryPowerPreference")
    }

    private func refreshBattery() {
        guard batteryTask == nil else { return }
        nextBatteryCheck = Date().addingTimeInterval(15)
        let generation = batteryGeneration
        batteryTask = Task { [weak self] in
            let snapshot = await BatteryProvider.read()
            guard let self, generation == self.batteryGeneration else { return }
            self.batteryTask = nil
            guard !Task.isCancelled, self.connected else { return }
            if snapshot != self.batterySnapshot {
                self.batterySnapshot = snapshot
                self.logger.notice("TimeBox battery report, levelAvailable=\(snapshot.percent != nil, privacy: .public), power=\(String(describing: snapshot.power), privacy: .public)")
            }
        }
    }

    private func clearBattery() {
        batteryGeneration += 1
        batteryTask?.cancel()
        batteryTask = nil
        batterySnapshot = .unknown
        nextBatteryCheck = .distantPast
    }

    func setAudioProtection(_ enabled: Bool) {
        protectAudioOutput = enabled
        prefs.set(enabled, forKey: "protectAudioOutput")
        audioGuard.setEnabled(enabled)
    }

    func openLoginSettings() {
        LoginItem.openSettings()
    }

    private func updateLoginStatus() {
        loginEnabled = LoginItem.enabled
        loginNeedsApproval = LoginItem.needsApproval
        nextLoginStatus = Date().addingTimeInterval(10)
    }

    private func refreshQuota() {
        guard !refreshing else { return }
        refreshing = true
        nextQuota = Date().addingTimeInterval(60)
        Task {
            defer { refreshing = false }
            do {
                let result = try await QuotaProvider.read()
                now = Date()
                snapshot = result
                quotaError = result.weekly == nil ? T("Codex did not return a weekly limit.") : nil
                if let reset = result.weekly?.resetsAt, reset > now {
                    nextQuota = min(nextQuota, reset.addingTimeInterval(1))
                }
                logger.notice("Codex read succeeded, weekly=\(result.weekly != nil, privacy: .public)")
            } catch {
                quotaError = error.localizedDescription
                logger.error("Codex read failed")
            }
            render()
        }
    }

    func toggleWeather() {
        weatherEnabled.toggle()
        prefs.set(weatherEnabled, forKey: "weatherEnabled")
        if weatherEnabled {
            refreshWeather()
        } else {
            weatherTask?.cancel()
            weather = nil
            weatherError = nil
            loadingWeather = false
            if mode == .weather { select(.weekly) }
            render()
        }
    }

    private func refreshWeather() {
        guard weatherEnabled, !loadingWeather else { return }
        loadingWeather = true
        weatherTask = Task {
            do {
                let result = try await WeatherProvider.forecast()
                guard !Task.isCancelled else { return }
                weatherFetched = Date()
                now = weatherFetched
                weather = result
                weatherError = nil
                let hour = floor(now.timeIntervalSince1970 / 3600)
                nextWeather = min(now.addingTimeInterval(900), Date(timeIntervalSince1970: (hour+1)*3600+1))
                logger.notice("Weather read succeeded")
            } catch {
                guard !Task.isCancelled else { return }
                weatherError = error.localizedDescription
                nextWeather = Date().addingTimeInterval(900)
            }
            loadingWeather = false
            render()
        }
    }

    func select(_ choice: Display) {
        now = Date()
        cycleStart = now
        mode = choice
        if mode != .focus { focusUntil = nil }
        if mode == .weather && currentWeather == nil { refreshWeather() }
        SessionPreferences.save(mode: mode, focusUntil: focusUntil, duration: duration, to: prefs)
        render(force: true)
    }

    func focus(_ minutes: Int) {
        duration = minutes * 60
        focusUntil = Date().addingTimeInterval(Double(duration))
        select(.focus)
    }

    func updateArt(_ new: Frame) {
        picture = new
        prefs.set(new.pixels.map(Int.init), forKey: "pixels")
        if mode != .art { select(.art) } else { debounce() }
    }
    func dim(_ value: Int) {
        brightness = min(100, max(10,value))
        prefs.set(brightness, forKey: "brightness")
        debounce()
    }
    private func debounce() {
        paintTask?.cancel()
        paintTask = Task {
            try? await Task.sleep(nanoseconds: 120_000_000)
            if !Task.isCancelled { render() }
        }
    }
    func toggleOutput() {
        paused.toggle()
        prefs.set(paused, forKey: "paused")
        offlineNotice.reset()
        if paused {
            connectionGuide.hide()
            link.restoreClock()
            status = T("Display updates paused")
        } else {
            retryConnection()
        }
    }
    private func render(force: Bool = false) {
        let active = mode == .cycle ? Display.cyclePage(seconds: now.timeIntervalSince(cycleStart), weather: currentWeather != nil) : mode
        if page != active { page = active }
        guard !paused, !asleep else { return }
        if page == .weekly && snapshot == nil && quotaError == nil { return }
        if let frame {
            link.show(frame.dimmed(brightness).command, force: force)
        } else {
            link.show(page == .room ? Timebox.temperature : Timebox.clock, force: force)
        }
    }
}
