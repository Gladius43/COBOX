import Foundation
import SQLite3

/// A read-only adapter for local desktop metadata. These database schemas are not a public API.
/// Keep the projections narrow, use bound inputs and treat schema changes as missing data.
private final class LocalDB {
    enum Failure: Error { case unavailable }
    private let db: OpaquePointer
    init(_ file: URL) throws {
        var handle: OpaquePointer?
        let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX | SQLITE_OPEN_NOFOLLOW
        guard sqlite3_open_v2(file.path, &handle, flags, nil) == SQLITE_OK, let handle else {
            sqlite3_close(handle)
            throw Failure.unavailable
        }
        db = handle
        sqlite3_busy_timeout(db, 80)
        sqlite3_limit(db, SQLITE_LIMIT_LENGTH, 4 * 1024 * 1024)
        sqlite3_exec(db, "PRAGMA trusted_schema=OFF", nil, nil, nil)
    }
    deinit { sqlite3_close(db) }

    func rows(_ sql: String, _ args: [String] = []) throws -> [[String]] {
        var query: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &query, nil) == SQLITE_OK, let query else {
            throw Failure.unavailable
        }
        defer { sqlite3_finalize(query) }
        for (i,arg) in args.enumerated() {
            guard sqlite3_bind_text(query, Int32(i+1), arg, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self)) == SQLITE_OK
            else { throw Failure.unavailable }
        }
        var result: [[String]] = []
        while true {
            switch sqlite3_step(query) {
            case SQLITE_DONE: return result
            case SQLITE_ROW:
                result.append((0..<sqlite3_column_count(query)).map { i in
                    sqlite3_column_text(query,i).map { String(cString: $0) } ?? ""
                })
            default: throw Failure.unavailable
            }
        }
    }
}

struct LocalActivity: Sendable {
    var items: [WorkItem] = []
    var idleName: String?
    var unavailable = false
    var questionsUnavailable = false

    static func poll(access: ChatAccess, previous: [WorkItem.ID], since: Date, now: Date,
                     pinnedChatKey: String? = nil,
                     home: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex")) -> Self {
        var result = Self()
        guard access != .off else { return result }
        do {
            let desktop = try LocalDB(home.appendingPathComponent("sqlite/codex.db"))
            let active = try desktop.rows("SELECT DISTINCT thread_id FROM active_chat_turns LIMIT 128")
            let history = try LocalDB(home.appendingPathComponent("thread_history_1.sqlite"))
            let state = try LocalDB(home.appendingPathComponent("state_5.sqlite"))
            var markers = [String:Int64]()
            if !active.isEmpty {
                do {
                    let logs = try LocalDB(home.appendingPathComponent("logs_2.sqlite"))
                    // Only IDs and seconds leave SQLite. No raw log lines, tool inputs or message content.
                    let events = try logs.rows("""
                        SELECT thread_id, MAX(ts) FROM logs
                        WHERE ts >= ? AND ts <= ? AND target = 'codex_core::tools::parallel'
                          AND thread_id IS NOT NULL
                          AND instr(feedback_log_body,'otel.name="function_call"') > 0
                          AND (instr(feedback_log_body,'tool_name="request_user_input_async"') > 0
                            OR instr(feedback_log_body,'tool_name="request_user_input"') > 0)
                        GROUP BY thread_id LIMIT 128
                        """, [String(Int(max(since.timeIntervalSince1970,now.timeIntervalSince1970-12))),
                              String(Int(now.timeIntervalSince1970))])
                    for e in events { markers[e[0]] = Int64(e[1]) }
                } catch { result.questionsUnavailable = true }
            }
            // Fetch a display name only for an active chat or the one explicitly pinned.
            // Never fall back to a prompt, title or preview.
            func displayName(_ key: String) throws -> String? {
                let projection = access == .names ? "substr(name,1,72)" : "''"
                return try state.rows("""
                    SELECT \(projection) FROM threads WHERE id = ? AND archived = 0
                    AND agent_path IS NULL AND attached_thread_parent_id IS NULL
                    """, [key]).first?.first?.components(separatedBy: .controlCharacters).joined(separator: " ")
            }
            if access == .names, let key = pinnedChatKey, !active.contains(where: { $0[0] == key }) {
                result.idleName = try displayName(key)
            }
            for row in active {
                let key = row[0]
                guard UUID(uuidString: key) != nil, let name = try displayName(key),
                      let last = try history.rows("""
                    SELECT turn_id, started_at FROM thread_turns WHERE thread_id = ?
                    AND status = 'inProgress' AND completed_at IS NULL
                    AND rollout_ordinal = (SELECT MAX(rollout_ordinal) FROM thread_turns WHERE thread_id = ?)
                    """, [key, key]).first,
                      let epoch = Int64(last[1]), UUID(uuidString: last[0]) != nil else { continue }
                let question = markers[key].flatMap { $0 >= epoch ? $0 : nil }
                result.items.append(WorkItem(id: .init(origin: .chat, key: key, run: last[0]),
                    name: name,
                    started: Date(timeIntervalSince1970: Double(epoch)), question: question))
            }
            for id in previous where id.origin == .chat && !result.items.contains(where: { $0.id == id }) {
                guard let last = try history.rows("""
                    SELECT status,started_at,completed_at FROM thread_turns WHERE thread_id = ? AND turn_id = ?
                    """, [id.key,id.run]).first, let epoch = Double(last[1]), let end = Double(last[2]),
                      (0...15).contains(now.timeIntervalSince1970 - end) else { continue }
                let phase: WorkItem.Phase
                switch last[0] {
                case "completed": phase = .finished
                case "failed": phase = .failed
                default: phase = .interrupted
                }
                result.items.append(WorkItem(id: id, name: "", started: Date(timeIntervalSince1970: epoch), phase: phase))
            }
        } catch {
            result = Self(unavailable: true)
        }
        return result
    }
}
