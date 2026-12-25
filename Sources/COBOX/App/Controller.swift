import AppKit
import OSLog

@MainActor
final class Controller: NSObject, NSApplicationDelegate, ObservableObject {
    private var statusBar: StatusBarController?
    private let link = BoxLink()
    private let audioGuard = AudioRouteGuard()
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
    @Published private(set) var keepBuiltInMicrophone = true
    @Published private(set) var batterySnapshot: BatterySnapshot = .unknown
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
    private let player = ChimePlayer()
    private var activityTask: Task<Void, Never>?
    private var nextActivity = Date.distantPast
    private var questionSince = Date()
    private var previousTick = Date()
    private var activeTime: TimeInterval = 0
    private var lastWork = Date()
    private var lastSound = Date.distantPast
    private var timerFired = false
    private var lastGreetingDay: Date?
    private var greetingUntil = Date.distantPast
    @Published private(set) var settings = CobySettings()
    @Published private(set) var pace = QuotaPace()
    @Published private(set) var activity = Activity()
    @Published private(set) var activityUnavailable = false
    @Published private(set) var questionsUnavailable = false
    @Published private(set) var soundUnavailable = false
    @Published private(set) var notice: Notice?
    private var noticeUntil = Date.distantPast

    var forecast: QuotaPace.Estimate? {
        guard weekly != nil, pace.reset == snapshot?.weekly?.resetsAt else { return nil }
        return pace.estimate(at: now)
    }

    private var robot: Frame {
        let mood: Frame.Mood
        if activity.working { mood = .working }
        else if now < greetingUntil { mood = .wave }
        else if now.timeIntervalSince(lastWork) >= 600 { mood = .asleep }
        else if let weekly, weekly <= 5 { mood = .tired }
        else if currentWeather?.kind == .rain { mood = .rainy }
        else { mood = .idle }
        return .coby(mood, tick: Int(now.timeIntervalSince1970))
    }

    var weekly: Int? { snapshot?.valid(snapshot?.weekly, at: now) }
    var short: Int? { snapshot?.valid(snapshot?.fiveHour, at: now) }
    var barLabel: String { weekly.map { "\($0)%" } ?? "–%" }
    var seconds: Int? { focusUntil.map { max(0, Int(ceil($0.timeIntervalSince(now)))) } }
    var defaultAfterTimer: Display { activity.pinnedChatKey == nil ? .weekly : .cycle }
    var displayedTask: WorkItem? {
        guard mode != .focus else { return nil }
        // Respect an explicit display choice without losing the selected chat.
        if activity.pinnedChatKey != nil && mode != .cycle && mode != .coby { return nil }
        return activity.pinned
    }
    var currentWeather: Forecast? {
        guard let weather, now.timeIntervalSince(weatherFetched) < 1800 else { return nil }
        return weather.time == WeatherProvider.nextHour(after: now) ? weather : nil
    }

    var frame: Frame? {
        let tick = Int(now.timeIntervalSince1970)
        if let notice, now < noticeUntil { return .signal(notice, tick: tick) }
        if let pin = displayedTask {
            if let value = pin.percent { return .number(value, color: 0xC8F, fraction: Double(value)/100) }
            return robot
        }
        switch page {
        case .coby: return robot
        case .weekly:
            let phase = max(0, Int(now.timeIntervalSince(cycleStart))) % 60
            if activity.pin == nil && settings.character && (15..<19).contains(phase) &&
                (activity.chatCount > 0 || (weekly ?? 100) <= 5) { return robot }
            let time = settings.timeBar ? QuotaPace.fraction(until: snapshot?.weekly?.resetsAt, at: now) : nil
            return .weekly(weekly, timeFraction: time)
        case .fiveHours: return .quota(short)
        case .art: return picture
        case .weather: return currentWeather.map(Frame.weather) ?? .unavailable
        case .focus:
            guard let seconds else { return .unavailable }
            if seconds == 0 { return .quota(weekly) }
            let number = seconds <= 60 ? seconds : (seconds + 59) / 60
            return .number(number, color: seconds <= 60 ? 0xFC3 : 0x83F,
                           fraction: Double(seconds) / Double(duration))
        case .clock, .room, .cycle: return nil
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        if let data = prefs.data(forKey: "cobySettings"),
           let saved = try? JSONDecoder().decode(CobySettings.self, from: data) { settings = saved }
        if CommandLine.arguments.contains("--enable-chat-names") {
            settings.access = .names
            prefs.set(try? JSONEncoder().encode(settings), forKey: "cobySettings")
        }
        if let data = prefs.data(forKey: "quotaPace"),
           let saved = try? JSONDecoder().decode(QuotaPace.self, from: data) { pace = saved }
        if let value = prefs.object(forKey: "brightness") as? Int { brightness = min(100, max(10,value)) }
        if let raw = prefs.array(forKey: "pixels") as? [Int], let p = Frame(saved: raw) { picture = p }
        weatherEnabled = prefs.bool(forKey: "weatherEnabled")
        paused = prefs.bool(forKey: "paused")
        protectAudioOutput = prefs.object(forKey: "protectAudioOutput") as? Bool ?? true
        keepBuiltInMicrophone = prefs.object(forKey: "keepBuiltInMicrophone") as? Bool ?? true
        prefs.removeObject(forKey: "batteryPowerPreference")
        configureAudio()
        activity = Activity.restored(from: prefs)
        let session = SessionPreferences.load(from: prefs, at: Date(), weatherEnabled: weatherEnabled,
                                              afterTimer: defaultAfterTimer)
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
                self.player.stop()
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
        activityTask?.cancel()
        player.stop()
        audioGuard.stop()
        clearBattery()
        weatherTask?.cancel()
        connectionGuide.hide()
        if !paused { link.restoreClock() }
    }
    @objc private func sleep() {
        asleep = true
        player.stop()
        notice = nil
        activityTask?.cancel()
        activityTask = nil
        audioGuard.stop()
        clearBattery()
        offlineNotice.reset()
        connectionGuide.hide()
        if !paused { link.restoreClock() }
    }
    @objc private func wake() {
        asleep = false
        configureAudio()
        nextQuota = .distantPast
        nextWeather = .distantPast
        questionSince = Date()
        nextActivity = .distantPast
        previousTick = Date()
        tick()
    }

    @objc private func tick() {
        guard !asleep else { return }
        now = Date()
        let elapsed = now.timeIntervalSince(previousTick)
        if !activityUnavailable && activity.chatCount > 0 && (0...3).contains(elapsed) { activeTime += elapsed }
        previousTick = now
        if now >= nextActivity { refreshActivity() }
        if now >= noticeUntil, notice != nil { notice = nil }
        let calendar = Calendar.current
        if (6..<11).contains(calendar.component(.hour, from: now)), lastGreetingDay != calendar.startOfDay(for: now) {
            lastGreetingDay = calendar.startOfDay(for: now)
            greetingUntil = now.addingTimeInterval(8)
        }
        audioGuard.refresh()
        if connected, now >= nextBatteryCheck { refreshBattery() }
        if now >= nextLoginStatus { updateLoginStatus() }
        if now >= nextQuota { refreshQuota() }
        if weatherEnabled, now >= nextWeather, !loadingWeather { refreshWeather() }
        if let until = focusUntil, now >= until {
            if !timerFired {
                timerFired = true
                if now.timeIntervalSince(until) < 5 { present(Notice(signal: .timer)) }
            }
            if notice == nil { select(defaultAfterTimer); return }
        }
        render()
        if !paused { link.maintain() }
        if offlineNotice.shouldPresent(at: now, connected: connected, paused: paused) {
            connectionGuide.show(controller: self)
            logger.notice("TimeBox offline guide presented")
        }
    }

    func clearPace() {
        pace = QuotaPace()
        activeTime = 0
        prefs.removeObject(forKey: "quotaPace")
        if let weekly = snapshot?.weekly, self.weekly != nil {
            _ = pace.record(weekly, at: now, active: 0)
        }
    }

    func configure(_ value: CobySettings) {
        let changed = settings.access != value.access
        settings = value
        prefs.set(try? JSONEncoder().encode(settings), forKey: "cobySettings")
        if changed {
            activityTask?.cancel()
            activityTask = nil
            activity = Activity.restored(from: prefs)
            activityUnavailable = false
            questionsUnavailable = false
            questionSince = Date()
            nextActivity = .distantPast
            notice = nil
        }
        render()
    }

    func pin(_ id: WorkItem.ID?) {
        guard mode != .focus || id == nil, activity.select(id) else { return }
        activity.savePin(to: prefs)
        if activity.pinnedChatKey != nil {
            select(.cycle)
            return
        }
        notice = nil
        render(force: true)
    }

    func preview(_ event: Signal, sound: Bool) {
        guard !paused, !asleep, connected else { return }
        if sound {
            play(event)
        } else {
            notice = Notice(signal: event, issues: 3)
            noticeUntil = Date().addingTimeInterval(4)
            render(force: true)
        }
    }

    private func play(_ event: Signal) {
        let played = player.play(event, volume: settings.volume, device: audioGuard.timeBoxOutput())
        soundUnavailable = !played
        if played { lastSound = Date() }
        logger.notice("TimeBox chime started=\(played, privacy: .public)")
    }

    private func present(_ event: Notice) {
        guard connected, !paused, !asleep, mode != .focus || event.signal == .timer else { return }
        let options = settings[event.signal]
        if let notice, now < noticeUntil, notice.signal.priority > event.signal.priority &&
            !(notice.signal == .question && !activity.working) { return }
        if options.display {
            notice = event
            noticeUntil = now.addingTimeInterval(TimeInterval(options.duration))
        }
        if event.audible, options.sound, settings.volume > 0,
           !settings.silent(hour: Calendar.current.component(.hour, from: now)),
           now.timeIntervalSince(lastSound) >= 3 {
            play(event.signal)
        }
    }

    private func refreshActivity() {
        guard activityTask == nil else { return }
        let access = settings.access, previous = activity.chats, since = questionSince, date = now
        let pinnedKey = activity.pinnedChatKey
        nextActivity = date.addingTimeInterval(1.8)
        activityTask = Task { [weak self] in
            let (sample, jobs) = await Task.detached(priority: .utility) {
                (LocalActivity.poll(access: access, previous: previous, since: since, now: date,
                                    pinnedChatKey: pinnedKey),
                 TaskReporter().current(at: date))
            }.value
            guard let self, !Task.isCancelled else { return }
            self.activityTask = nil
            let before = self.activity.chatCount
            let changed = self.activityUnavailable != sample.unavailable
            self.activityUnavailable = sample.unavailable
            self.questionsUnavailable = sample.questionsUnavailable
            let oldRun = self.activity.pinned?.id
            let name = self.activity.pinnedChatKey == pinnedKey ? sample.idleName : nil
            let event = self.activity.update(sample.items + jobs, now: date, idleName: name)
            if self.activity.working { self.lastWork = date }
            if self.mode != .focus, self.activity.pinnedChatKey != nil,
               let run = self.activity.pinned?.id, oldRun != run {
                self.notice = nil
            }
            if changed || before != self.activity.chatCount {
                self.logger.notice("Codex activity available=\(!sample.unavailable, privacy: .public) working=\(self.activity.chatCount > 0, privacy: .public)")
            }
            if let event { self.present(event) }
            self.render()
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
                self.logger.notice("TimeBox battery report, levelAvailable=\(snapshot.percent != nil, privacy: .public)")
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
        configureAudio()
    }

    func setMicrophoneProtection(_ enabled: Bool) {
        keepBuiltInMicrophone = enabled
        prefs.set(enabled, forKey: "keepBuiltInMicrophone")
        configureAudio()
    }

    private func configureAudio() {
        guard !asleep else { return }
        audioGuard.configure(outputs: protectAudioOutput, microphone: keepBuiltInMicrophone)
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
                if let weekly = result.weekly {
                    let renewed = pace.record(weekly, at: now, active: activeTime)
                    activeTime = 0
                    prefs.set(try? JSONEncoder().encode(pace), forKey: "quotaPace")
                    if renewed && activity.pinned == nil { present(Notice(signal: .reset)) }
                }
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
        activity.displayChanged()
        notice = nil
        cycleStart = now
        mode = choice
        if mode != .focus { focusUntil = nil }
        if mode == .weather && currentWeather == nil { refreshWeather() }
        SessionPreferences.save(mode: mode, focusUntil: focusUntil, duration: duration, to: prefs)
        render(force: true)
    }

    func focus(_ minutes: Int) {
        timerFired = false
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
            player.stop()
            notice = nil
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
        if page == .weekly && snapshot == nil && quotaError == nil && notice == nil && activity.pinned == nil { return }
        if let frame {
            link.show(frame.dimmed(brightness).command, force: force)
        } else {
            link.show(page == .room ? Timebox.temperature : Timebox.clock, force: force)
        }
    }
}
