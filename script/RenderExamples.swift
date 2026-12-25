#if COBOX_EXAMPLES
import SwiftUI

// Static documentation only. None of the buttons, bindings or gestures can
// trigger an app action. The preview executable has no application delegate.
extension Controller {
    func configure(_ value: CobySettings) {}
    func pin(_ id: WorkItem.ID?) {}
    func clearPace() {}
    func preview(_ event: Signal, sound: Bool) {}
    func retryConnection() {}
    func openBluetoothSettings() {}
    func setLoginEnabled(_ enabled: Bool) {}
    func setAudioProtection(_ enabled: Bool) {}
    func setMicrophoneProtection(_ enabled: Bool) {}
    func openLoginSettings() {}
    func select(_ choice: Display) {}
    func dim(_ value: Int) {}
    func focus(_ minutes: Int) {}
    func toggleOutput() {}
    func toggleWeather() {}
    func updateArt(_ frame: Frame) {}
}

@main @MainActor
struct RenderExamples {
    static func main() throws {
        NSTimeZone.default = TimeZone(identifier: "Europe/Kyiv")!
        let iso = ISO8601DateFormatter()
        let now = iso.date(from: "2027-01-07T12:34:00+02:00")!
        let weather = Forecast(celsius: 8, kind: .rain,
                               time: WeatherProvider.nextHour(after: now), title: "Rain")
        let controller = Controller()
        controller.now = now
        controller.connected = true
        controller.batterySnapshot = BatterySnapshot(percent: 85)
        controller.loginEnabled = true
        controller.mode = .cycle
        controller.page = .weekly
        controller.weatherEnabled = true
        controller.status = T("TimeBox confirmed the display update")
        controller.snapshot = QuotaSnapshot(
            weekly: QuotaWindow(remaining: 73, resetsAt: iso.date(from: "2027-01-10T09:00:00+02:00")),
            fiveHour: QuotaWindow(remaining: 91, resetsAt: now.addingTimeInterval(7200)),
            fetchedAt: now)
        controller.weatherFetched = now
        controller.weather = weather
        controller.settings.access = .names
        var activity = Activity()
        let chat = WorkItem(id: .init(origin: .chat, key: "sample", run: "one"), name: "Review project notes", started: now.addingTimeInterval(-400))
        let task = WorkItem(id: .init(origin: .script, key: "demo", run: "two"), name: "Check spreadsheet", started: now.addingTimeInterval(-100), percent: 68)
        _ = activity.update([chat,task], now: now)
        controller.activity = activity
        _ = controller.pace.record(controller.snapshot!.weekly!, at: now, active: 0)
        precondition(controller.barLabel == "73%" && controller.currentWeather?.celsius == 8)

        try writePanel(Panel(controller: controller), to: "docs/menu.png")
        try writePanel(CobyPanel(controller: controller, back: {}).padding(16).frame(width: 372), to: "docs/coby.png")
        let other = WorkItem(id: .init(origin: .chat, key: "other", run: "two"), name: "Other chat", started: now)
        activity.select(chat.id)
        _ = activity.update([other], now: now)
        controller.activity = activity
        precondition(controller.displayedTask == nil && !controller.activity.working)
        let time = QuotaPace.fraction(until: controller.snapshot?.weekly?.resetsAt, at: now)
        precondition(controller.frame == .weekly(73, timeFraction: time))
        controller.page = .weather
        precondition(controller.frame == .weather(weather))
        try writePanel(CobyPanel(controller: controller, back: {}).padding(16).frame(width: 372), to: "docs/pinned-chat.png")
        let resumed = WorkItem(id: .init(origin: .chat, key: chat.id.key, run: "three"), name: chat.name, started: now)
        _ = activity.update([other,resumed], now: now)
        controller.activity = activity
        precondition(controller.displayedTask == resumed && controller.frame == .coby(.working, tick: Int(now.timeIntervalSince1970)))
        controller.activity = Activity()
        controller.page = .weekly
        try writePanel(CobyPanel(controller: controller, section: 1, back: {}).padding(16).frame(width: 372), to: "docs/events.png")
        try writePanel(CobyPanel(controller: controller, section: 2, back: {}).padding(16).frame(width: 372), to: "docs/pace.png")
        controller.picture = .art(.heart)
        let editor = PaintView(controller: controller, back: {})
            .padding(16)
            .frame(width: 372)
        try writePanel(editor, to: "docs/editor.png")
        controller.connected = false
        controller.status = T("TimeBox unavailable")
        let guide = ConnectionHelp(controller: controller, dismiss: {})
            .padding(8)
            .frame(width: 382)
        try writePanel(guide, to: "docs/connection.png")

        let strip = HStack(spacing: 16) {
            PixelView(frame: .quota(73), side: 176)
            PixelView(frame: .weather(weather), side: 176)
            PixelView(frame: .art(.smile), side: 176)
        }
        .padding(18)
        .background(Color(red: 0.135, green: 0.17, blue: 0.21), in: RoundedRectangle(cornerRadius: 22))
        try write(strip, to: "docs/led.png")
        let events = HStack(spacing: 16) {
            PixelView(frame: .coby(.working, tick: 0), side: 132)
            PixelView(frame: .signal(Notice(signal: .question), tick: 1), side: 132)
            PixelView(frame: .number(68, color: 0xC8F, fraction: 0.68), side: 132)
            PixelView(frame: .signal(Notice(signal: .success), tick: 1), side: 132)
        }.padding(18).background(Color(white: 0.14), in: RoundedRectangle(cornerRadius: 22))
        try write(events, to: "docs/signals.png")
        let statusExamples = VStack(spacing: 10) {
            statusRow(dark: false)
            statusRow(dark: true)
        }
        try write(statusExamples, to: "docs/menu-status.png")
    }

    private static func statusRow(dark: Bool) -> some View {
        let examples: [(TimeBoxConnectionState, String)] = [
            (.connected, "Connected"), (.connecting, "Connecting"),
            (.offline, "Offline"), (.paused, "Paused")
        ]
        return HStack(spacing: 12) {
            ForEach(examples.indices, id: \.self) { index in
                let (state, title) = examples[index]
                VStack(spacing: 8) {
                    Image(nsImage: TimeBoxMenuIcon.image(for: state))
                        .renderingMode(.template)
                    Text(title).font(.caption)
                }
                .frame(width: 90)
            }
        }
        .foregroundStyle(dark ? Color.white : Color.black)
        .padding(14)
        .background(dark ? Color(white: 0.12) : Color(white: 0.96),
                    in: RoundedRectangle(cornerRadius: 12))
    }

    // ImageRenderer can't draw AppKit-backed controls. Render only our synthetic
    // view to a local bitmap without registering an app delegate or showing a window.
    static func writePanel(_ panel: some View, to path: String) throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        app.appearance = NSAppearance(named: .aqua)
        let view = NSHostingView(rootView: panel
            .fixedSize()
            .background(Color(white: 0.965), in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.black.opacity(0.13), lineWidth: 0.5))
            .padding(1)
            .environment(\.locale, Locale(identifier: "en_US"))
            .environment(\.colorScheme, .light)
            .environment(\.displayScale, 3))
        let size = view.fittingSize
        let box = NSRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: box, styleMask: .borderless, backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.contentView = view
        view.frame = box
        view.layoutSubtreeIfNeeded()
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(ceil(size.width * 3)),
            pixelsHigh: Int(ceil(size.height * 3)), bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        bitmap.size = size
        view.cacheDisplay(in: box, to: bitmap)
        guard let png = bitmap.representation(using: .png, properties: [:])
        else { throw CocoaError(.fileWriteUnknown) }
        try png.write(to: URL(fileURLWithPath: path), options: .atomic)
        print("\(path)  \(bitmap.pixelsWide) × \(bitmap.pixelsHigh)")
    }

    static func write(_ view: some View, to path: String) throws {
        let renderer = ImageRenderer(content: view
            .environment(\.locale, Locale(identifier: "en_US"))
            .environment(\.colorScheme, .light)
            .environment(\.displayScale, 3))
        renderer.scale = 3
        guard let image = renderer.cgImage,
              let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
        else { throw CocoaError(.fileWriteUnknown) }
        try png.write(to: URL(fileURLWithPath: path), options: .atomic)
        print("\(path)  \(image.width) × \(image.height)")
    }
}
#endif
