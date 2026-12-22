import Foundation

enum ChatAccess: Int, Codable, CaseIterable {
    case off, counts, names
    var title: String {
        switch self {
        case .off: return T("Off")
        case .counts: return T("Status only")
        case .names: return T("Status and names")
        }
    }
}

struct WorkItem: Identifiable, Equatable, Sendable {
    enum Origin: String, Sendable { case chat, script }
    enum Phase: String, Codable, Sendable { case running, finished, failed, interrupted, review }
    struct ID: Hashable, Sendable {
        let origin: Origin
        let key: String
        let run: String
    }
    let id: ID
    let name: String
    let started: Date
    var phase: Phase = .running
    var percent: Int?
    var issues: Int?
    var question: Int64?
    var label: String { name.isEmpty ? "Codex · " + started.local("HH:mm") : name }
}

enum Signal: String, Codable, CaseIterable {
    case question, reply, failed, review, success, reset, timer
    var title: String {
        switch self {
        case .question: return T("Codex asked a question")
        case .reply: return T("Response ready")
        case .failed: return T("Task failed")
        case .review: return T("Needs review")
        case .success: return T("Task complete")
        case .reset: return T("Weekly limit renewed")
        case .timer: return T("Timer finished")
        }
    }
    var priority: Int {
        switch self {
        case .question: return 4
        case .failed, .review, .timer: return 3
        case .reset: return 2
        case .reply, .success: return 1
        }
    }
}

struct SignalOptions: Codable, Equatable {
    var display = true
    var sound = true
    var duration = 6
}

struct CobySettings: Codable, Equatable {
    var access: ChatAccess = .off
    var character = true
    var timeBar = true
    var volume = 25
    var quiet = true
    var fromHour = 22
    var untilHour = 8
    var options: [Signal: SignalOptions] = [:]

    subscript(signal: Signal) -> SignalOptions {
        get {
            let seconds = signal == .question ? 15 : (signal == .timer ? 12 : 6)
            return options[signal] ?? SignalOptions(duration: seconds)
        }
        set { options[signal] = newValue }
    }
    func silent(hour: Int) -> Bool {
        guard quiet else { return false }
        if fromHour == untilHour { return true }
        return fromHour < untilHour ? hour >= fromHour && hour < untilHour : hour >= fromHour || hour < untilHour
    }
}

struct Notice: Equatable {
    let signal: Signal
    var issues: Int?
    var audible = true
}

/// Chat pins follow a thread across turns. A script pin belongs to one run only.
struct Activity: Equatable {
    enum Pin: Equatable {
        case chat(String)
        case script(WorkItem.ID)

        func matches(_ id: WorkItem.ID) -> Bool {
            switch self {
            case .chat(let key): return id.origin == .chat && id.key == key
            case .script(let run): return id == run
            }
        }
    }

    private static let preference = "pinnedCodexThread"
    private(set) var items: [WorkItem] = []
    private(set) var pin: Pin?
    private(set) var chatName = ""
    private var lastQuestions: [WorkItem.ID: Int64] = [:]
    private var pending: [WorkItem.ID:Date] = [:]
    private var missingSince: Date?
    var pinnedChatKey: String? {
        if case let .chat(key) = pin { return key }
        return nil
    }
    var pinned: WorkItem? { items.first { pin?.matches($0.id) == true } }
    var pinnedLabel: String? {
        if pinnedChatKey != nil { return chatName.isEmpty ? T("Pinned chat") : chatName }
        return pinned?.label
    }
    var working: Bool { pin == nil ? chatCount > 0 : pinned != nil }
    var chatCount: Int { items.filter { $0.id.origin == .chat }.count }
    var chats: [WorkItem.ID] {
        items.map(\.id).filter { $0.origin == .chat } + Array(pending.keys)
    }

    static func restored(from defaults: UserDefaults) -> Self {
        var activity = Self()
        if let key = defaults.string(forKey: preference), UUID(uuidString: key) != nil {
            activity.pin = .chat(key)
        }
        return activity
    }

    func savePin(to defaults: UserDefaults) {
        if let key = pinnedChatKey { defaults.set(key, forKey: Self.preference) }
        else { defaults.removeObject(forKey: Self.preference) }
    }

    @discardableResult
    mutating func select(_ id: WorkItem.ID?) -> Bool {
        if let id {
            guard pinnedChatKey == nil, let item = items.first(where: { $0.id == id }) else { return false }
            pin = id.origin == .chat ? .chat(id.key) : .script(id)
            chatName = id.origin == .chat ? item.name : ""
        } else {
            pin = nil
            chatName = ""
        }
        missingSince = nil
        return true
    }

    mutating func displayChanged() {
        if case .script = pin { select(nil) }
    }

    mutating func update(_ sample: [WorkItem], now: Date, idleName: String? = nil) -> Notice? {
        // Desktop can retire the active marker just before its history commit becomes visible.
        // The completion grace period is separate from the lifetime of a pin.
        let previous = Set(chats)
        let observed = Set(sample.map(\.id))
        for id in previous where !observed.contains(id) && pending[id] == nil { pending[id] = now }
        pending = pending.filter { !observed.contains($0.key) && now.timeIntervalSince($0.value) < 10 }
        let selected = pin
        items = sample.filter { $0.phase == .running }.sorted {
            $0.started == $1.started ? $0.id.run < $1.id.run : $0.started < $1.started
        }
        let visible = sample.filter { item in
            if let selected { return selected.matches(item.id) }
            return item.id.origin == .chat
        }
        if pinnedChatKey != nil, let name = pinned?.name ?? idleName { chatName = name }
        let isNewQuestion = visible.contains { item in
            guard let question = item.question, item.phase == .running else { return false }
            return question > (lastQuestions[item.id] ?? 0)
        }
        for item in items {
            if let marker = item.question { lastQuestions[item.id] = marker }
        }
        lastQuestions = lastQuestions.filter { entry in
            pending[entry.key] != nil || items.contains { $0.id == entry.key }
        }
        if case let .script(run) = selected {
            if !observed.contains(run) {
                if missingSince == nil { missingSince = now }
                if let missingSince, now.timeIntervalSince(missingSince) >= 10 { select(nil) }
                return nil
            }
            missingSince = nil
            if pinned == nil { select(nil) }
        }
        if isNewQuestion { return Notice(signal: .question) }
        // A delayed completion from the previous turn must not cover a new turn.
        if pinnedChatKey != nil && pinned != nil { return nil }
        // Never infer success from a missing record or an interrupted run.
        let ended = visible.filter { item in
            item.phase != .running && (selected == .script(item.id) || previous.contains(item.id))
        }
        if ended.contains(where: { $0.phase == .failed }) { return Notice(signal: .failed) }
        if let review = ended.first(where: { $0.phase == .review }) {
            return Notice(signal: .review, issues: review.issues)
        }
        guard selected != nil || (chatCount == 0 && pending.isEmpty) else { return nil }
        let completed = ended.filter { $0.phase == .finished }
        guard let item = completed.first else { return nil }
        if item.id.origin == .script { return Notice(signal: .success) }
        return Notice(signal: .reply, audible: completed.contains { now.timeIntervalSince($0.started) >= 60 })
    }
}
