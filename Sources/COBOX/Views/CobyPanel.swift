import SwiftUI

struct CobyPanel: View {
    @ObservedObject var controller: Controller
    let back: () -> Void
    @State private var section: Int
    @State private var event: Signal = .question
    private var c: Controller { controller }

    init(controller: Controller, section: Int = 0, back: @escaping () -> Void) {
        self.controller = controller
        self.back = back
        _section = State(initialValue: section)
    }

    private func binding<Value>(_ key: WritableKeyPath<CobySettings,Value>) -> Binding<Value> {
        Binding(get: { c.settings[keyPath: key] }, set: { value in
            var settings = c.settings
            settings[keyPath: key] = value
            c.configure(settings)
        })
    }

    private func option<Value>(_ key: WritableKeyPath<SignalOptions,Value>) -> Binding<Value> {
        Binding(get: { c.settings[event][keyPath: key] }, set: { value in
            var settings = c.settings
            settings[event][keyPath: key] = value
            c.configure(settings)
        })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Button(action: back) { Label(T("Back"), systemImage: "chevron.left") }.buttonStyle(.plain)
                Spacer()
                Text(T("Coby & events")).font(.headline)
            }
            Picker("", selection: $section) {
                Text(T("Tasks")).tag(0)
                Text(T("Events")).tag(1)
                Text(T("Pace")).tag(2)
            }.labelsHidden().pickerStyle(.segmented)
            if section == 0 { tasks }
            else if section == 1 { signals }
            else { pace }
        }
        .toggleStyle(.switch)
        .controlSize(.small)
    }

    private var tasks: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                PixelView(frame: .coby(c.activity.working ? .working : .idle,
                                       tick: Int(c.now.timeIntervalSince1970)), side: 55)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Coby").font(.headline)
                    Button(c.mode == .coby ? T("Show weekly limit") : T("Show Coby continuously")) {
                        c.select(c.mode == .coby ? .weekly : .coby)
                        back()
                    }.disabled(c.mode == .focus)
                }
            }
            Toggle(T("Show Coby briefly with the weekly limit"), isOn: binding(\.character))
            Divider()
            Picker(T("Local Codex chats"), selection: binding(\.access)) {
                ForEach(ChatAccess.allCases, id: \.self) { access in Text(access.title).tag(access) }
            }
            hint(T("Reads local task status and question markers. Names stay in this menu."))
            if c.activityUnavailable { Text(T("Status unavailable")).foregroundStyle(.orange) }
            if c.questionsUnavailable { Text(T("Question alerts unavailable")).foregroundStyle(.orange) }
            Divider()
            HStack {
                Text(c.activity.pinnedChatKey == nil ? T("Pin a chat or script") : T("Pinned chat")).font(.headline)
                Spacer()
                if c.activity.pin != nil { Button(T("Unpin")) { c.pin(nil) } }
            }
            if c.activity.pinnedChatKey != nil {
                HStack(spacing: 10) {
                    Image(systemName: "pin.fill").foregroundStyle(Color.accentColor)
                    VStack(alignment: .leading, spacing: 4) {
                        if !c.activity.chatName.isEmpty {
                            Text(verbatim: c.activity.chatName).lineLimit(3)
                        }
                        if c.settings.access == .off { hint(T("Chat tracking is off")) }
                        else if !c.activityUnavailable {
                            hint(c.activity.working ? T("Working") : T("Waiting for the next task"))
                        }
                    }
                    Spacer()
                }.padding(10).background(Color.accentColor.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
                hint(T("This chat stays pinned across restarts. Unpin it to follow another chat or script."))
                if c.settings.access != .off && !c.activityUnavailable {
                    hint(String(format: T("Active chats · %d"), c.activity.chatCount))
                }
            } else if c.mode == .focus { hint(T("Finish the timer before pinning a task.")) }
            else if c.activity.items.isEmpty { hint(T("No active tasks. Scripts appear here after reporting progress.")) }
            else {
                ScrollView {
                    VStack(spacing: 3) {
                        ForEach(c.activity.items) { item in
                            let selected = c.activity.pin?.matches(item.id) == true
                            Button { c.pin(selected ? nil : item.id) } label: {
                                HStack(spacing: 9) {
                                    Image(systemName: item.id.origin == .chat ? "bubble.left" : "terminal")
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(verbatim: item.label).lineLimit(2).multilineTextAlignment(.leading)
                                        Text(item.started.local("HH:mm:ss") + (item.percent.map { "  ·  \($0)%" } ?? ""))
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: selected ? "pin.fill" : "pin")
                                }
                                .padding(8).background(selected ? Color.accentColor.opacity(0.15) : .clear,
                                                       in: RoundedRectangle(cornerRadius: 7))
                                .contentShape(Rectangle())
                            }.buttonStyle(.plain).accessibilityValue(selected ? T("Pinned") : "")
                        }
                    }
                }.frame(height: CGFloat(min(3, c.activity.items.count)) * 65)
                hint(T("Chats stay pinned until you unpin them. Scripts stay pinned for one run."))
            }
        }
    }

    private var signals: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker(T("Event"), selection: $event) {
                ForEach(Signal.allCases, id: \.self) { s in Text(s.title).tag(s) }
            }
            HStack(spacing: 15) {
                PixelView(frame: .signal(Notice(signal: event, issues: 3), tick: Int(c.now.timeIntervalSince1970)), side: 77)
                VStack(alignment: .leading, spacing: 8) {
                    Toggle(T("Show on TimeBox"), isOn: option(\.display))
                    Picker(T("Duration"), selection: option(\.duration)) {
                        ForEach([3,6,10,12,15,30], id: \.self) { n in Text(String(format: T("%d sec"), n)).tag(n) }
                    }.disabled(!c.settings[event].display)
                    Toggle(T("Play chime"), isOn: option(\.sound))
                }
            }
            if event == .reply { hint(T("The chime only plays for replies that took at least a minute.")) }
            if event == .question { hint(T("Signals a detected question once. It cannot track whether you answered.")) }
            if event == .review || event == .success { hint(T("For pinned scripts only.")) }
            HStack {
                Button { c.preview(event, sound: false) } label: { Label(T("Test display"), systemImage: "square.grid.3x3") }
                Button { c.preview(event, sound: true) } label: { Label(T("Test chime"), systemImage: "speaker.wave.2") }
                    .disabled(c.settings.volume == 0)
            }.disabled(!c.connected || c.paused)
            if c.soundUnavailable { hint(T("TimeBox audio is unavailable. Check the Bluetooth connection.")) }
            Divider()
            Text(T("All events")).font(.headline)
            HStack {
                Image(systemName: "speaker.wave.1")
                Slider(value: Binding(get: { Double(c.settings.volume) }, set: {
                    binding(\.volume).wrappedValue = Int($0)
                }), in: 0...100, step: 5)
                Text("\(c.settings.volume)%").monospacedDigit().frame(width: 40)
            }
            Toggle(T("Quiet hours"), isOn: binding(\.quiet))
            if c.settings.quiet {
                HStack {
                    hour(T("From"), \.fromHour)
                    hour(T("Until"), \.untilHour)
                }
            }
            hint(T("Automatic chimes follow quiet hours. Testing plays a sound immediately on TimeBox only."))
        }
    }

    private func hour(_ title: String, _ key: WritableKeyPath<CobySettings,Int>) -> some View {
        Picker(title, selection: binding(key)) {
            ForEach(0..<24, id: \.self) { h in Text(String(format: "%02d:00", h)).tag(h) }
        }
    }

    private var pace: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(spacing: 14) {
                let fraction = QuotaPace.fraction(until: c.snapshot?.weekly?.resetsAt, at: c.now)
                PixelView(frame: .weekly(c.weekly, timeFraction: c.settings.timeBar ? fraction : nil), side: 88)
                VStack(alignment: .leading, spacing: 6) {
                    Text(T("Weekly allowance")).font(.headline)
                    Text(c.barLabel).font(.system(size: 28, weight: .semibold, design: .rounded))
                    if let fraction {
                        Text(String(format: T("Time left · %d%%"), Int((fraction * 100).rounded()))).font(.caption)
                    }
                }
            }
            Toggle(T("Blue bar for time until reset"), isOn: binding(\.timeBar))
            hint(T("If the blue bar is longer than the limit bar, you have used more than an even weekly share."))
            Divider()
            if let estimate = c.forecast {
                Text(T("Daily budget")).font(.headline)
                Text(String(format: T("About %.1f percentage points per day"), estimate.dailyBudget))
                if let onTrack = estimate.onTrack {
                    Text(onTrack ? T("This pace should last until reset.") : T("At this pace you may run out before reset."))
                        .foregroundStyle(onTrack ? Color.green : Color.orange)
                } else { hint(T("The pace estimate needs an hour of readings and at least two points spent.")) }
                if let hours = estimate.activeHours {
                    Text(String(format: T("About %.1f active hours left"), hours)).font(.headline)
                } else { hint(T("Active hours need 30 minutes of local chat activity and two points spent during active intervals.")) }
                hint(T("Estimates use this week's observed intervals. Parallel chats count as one time interval."))
                Button(T("Clear estimates")) { c.clearPace() }
            } else { hint(T("Waiting for a weekly limit and reset time.")) }
        }
    }

    private func hint(_ text: String) -> some View {
        Text(text).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}
