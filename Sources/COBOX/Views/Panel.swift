import SwiftUI

struct Panel: View {
    @ObservedObject var controller: Controller
    @State private var painting = false
    @State private var showingCoby = false
    private var c: Controller { controller }

    var body: some View {
        Group {
            if painting { PaintView(controller: c) { painting = false } }
            else if showingCoby { CobyPanel(controller: c) { showingCoby = false } }
            else { dashboard }
        }
        .padding(16)
        .frame(width: 372)
    }

    private var dashboard: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(spacing: 7) {
                let state = TimeBoxConnectionState(connected: c.connected, connecting: c.isConnecting, paused: c.paused)
                Image(nsImage: TimeBoxMenuIcon.image(for: state))
                    .renderingMode(.template)
                    .foregroundStyle(c.paused ? .secondary : c.connected ? Color.green : Color.orange)
                Text(T("COBOX")).font(.system(size: 13, weight: .bold, design: .rounded)).tracking(1.1)
                Text(c.status).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                Spacer()
            }
            if !c.connected && !c.paused {
                ConnectionHelp(controller: c)
            }
            HStack(spacing: 17) {
                if let frame = c.frame {
                    PixelView(frame: frame, side: 99)
                } else {
                    Image(systemName: c.page.symbol).font(.system(size: 42, weight: .light))
                        .foregroundStyle(.mint).frame(width: 113, height: 113)
                        .background(Color.black.opacity(0.87), in: RoundedRectangle(cornerRadius: 12))
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(T("Codex · Weekly limit remaining")).font(.subheadline).foregroundStyle(.secondary)
                    Text(c.barLabel).font(.system(size: 36, weight: .semibold, design: .rounded)).monospacedDigit()
                    if let reset = c.snapshot?.weekly?.resetsAt {
                        Text(String(format: T("Resets on %@"), reset.local("d MMM, HH:mm"))).font(.caption)
                    }
                    if let updated = c.snapshot?.fetchedAt {
                        Text(String(format: T("Checked at %@"), updated.local("HH:mm:ss"))).font(.caption).foregroundStyle(.secondary)
                    }
                    if let short = c.short {
                        Button(String(format: T("5 hours · %d%% left"), short)) { c.select(.fiveHours) }.buttonStyle(.link)
                    }
                }
            }
            if let error = c.quotaError {
                Text(error).font(.caption).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
            Button { showingCoby = true } label: {
                HStack(spacing: 8) {
                    Image(systemName: c.activity.pin == nil ? "face.smiling" : "pin.fill")
                        .foregroundStyle(Color.accentColor)
                    Text(T("Coby & events")).fontWeight(.medium).layoutPriority(1)
                    Spacer()
                    Group {
                        if let label = c.activity.pinnedLabel { Text(verbatim: label) }
                        else if c.activityUnavailable { Text(T("Status unavailable")) }
                        else if c.settings.access != .off {
                            Text(String(format: T("Active chats · %d"), c.activity.chatCount))
                        } else { Text(T("Settings")) }
                    }.lineLimit(1).font(.caption).foregroundStyle(.secondary)
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            Divider()
            HStack {
                Text(T("TimeBox display")).font(.headline)
                Spacer()
                if let notice = c.notice { Text(notice.signal.title).font(.caption).foregroundStyle(.secondary) }
                else if c.activity.pin != nil {
                    Button(T("Unpin")) { c.pin(nil) }.controlSize(.small)
                } else if c.mode == .cycle || c.mode == .coby {
                    Text(c.page.name).font(.caption).foregroundStyle(.secondary)
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                ForEach([Display.weekly, .weather, .cycle, .clock, .room, .focus]) { item in
                    Button {
                        if item == .focus { if c.mode != .focus { c.focus(25) } }
                        else { c.select(item) }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: item.symbol)
                            Text(item.name).lineLimit(1)
                        }
                        .font(.system(size: 12, weight: .medium))
                        .frame(maxWidth: .infinity, minHeight: 32)
                        .background(RoundedRectangle(cornerRadius: 7)
                            .fill(c.mode == item ? Color.accentColor : Color.primary.opacity(0.065)))
                        .foregroundStyle(c.mode == item ? Color.white : Color.primary)
                        .contentShape(Rectangle())
                    }.buttonStyle(.plain).disabled(item == .weather && !c.weatherEnabled)
                }
            }
            if let pin = c.displayedTask {
                Text(pin.percent.map { String(format: T("Pinned task · %d%%"), $0) } ?? T("Pinned task · working"))
                    .font(.caption).foregroundStyle(.secondary)
            } else if c.mode == .cycle {
                Text(c.currentWeather == nil
                     ? T("Showing Codex until the forecast is available")
                     : T("Every minute · 50 s of Codex and 10 s of weather"))
                    .font(.caption).foregroundStyle(.secondary)
            } else if c.mode == .focus {
                HStack {
                    let sec = c.seconds ?? 0
                    Text(String(format: "%02d:%02d", sec/60, sec%60)).monospacedDigit().bold()
                    Spacer()
                    ForEach([5,15,25,50], id: \.self) { m in
                        Button(String(format: T("%d min"), m)) { c.focus(m) }.controlSize(.small)
                    }
                    Button { c.select(c.defaultAfterTimer) } label: { Image(systemName: "stop.fill") }
                        .controlSize(.small).help(T("Stop timer"))
                }
            } else if c.page == .room || c.page == .clock {
                Text(c.page == .room ? T("TimeBox temperature sensor · °C") : T("TimeBox clock · 24-hour format"))
                    .font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Image(systemName: "sun.min")
                Slider(value: Binding(get: { Double(c.brightness) }, set: { c.dim(Int($0)) }), in: 10...100, step: 5)
                    .disabled(c.frame == nil)
                    .help(T("Brightness for drawings, weather, the timer and Codex"))
                Image(systemName: "sun.max")
                Spacer().frame(width: 6)
                Button { c.select(.art); painting = true } label: {
                    Label(T("Draw"), systemImage: "paintpalette")
                }
            }.controlSize(.small)
            Divider()
            WeatherRow(controller: c)
            Divider()
            Toggle(isOn: Binding(get: { c.protectAudioOutput },
                                 set: { c.setAudioProtection($0) })) {
                Label(T("Keep Mac audio off TimeBox"), systemImage: "speaker.slash")
            }
            .toggleStyle(.switch)
            .controlSize(.small)
            .help(T("Keep your Mac’s selected sound and alert outputs. Turn this off to use TimeBox as a speaker."))
            Toggle(isOn: Binding(get: { c.keepBuiltInMicrophone },
                                 set: { c.setMicrophoneProtection($0) })) {
                Label(T("Always use the built-in microphone"), systemImage: "mic")
            }
            .toggleStyle(.switch)
            .controlSize(.small)
            .help(T("Keep the Mac’s built-in microphone as the default input. Turn this off to select a different microphone."))
            LoginItemRow(controller: c)
            if c.connected {
                BatteryRow(controller: c)
            }
            Divider()
            HStack {
                Button { c.toggleOutput() } label: {
                    Label(c.paused ? T("Resume display") : T("Pause display"), systemImage: c.paused ? "play" : "pause")
                }
                Spacer()
                Button(T("Quit")) { NSApp.terminate(nil) }.keyboardShortcut("q")
            }.buttonStyle(.plain).font(.subheadline).foregroundStyle(.secondary)
        }
    }
}
