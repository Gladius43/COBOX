import Foundation
import SQLite3
import XCTest
@testable import COBOX

final class LocalActivityTests: XCTestCase {
    func testReadOnlyMetadataAndQuestions() throws {
        // SQLite's NOFOLLOW also rejects the system /var symlink.
        let root = try XCTUnwrap(realpath(FileManager.default.temporaryDirectory.path, nil))
        defer { free(root) }
        let home = URL(fileURLWithPath: String(cString: root)).appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: home.appendingPathComponent("sqlite"),withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:home) }
        let key = UUID().uuidString, run = UUID().uuidString, now = Date(timeIntervalSince1970:1900000000)
        func write(_ filename: String, _ sql: String) throws {
            var db: OpaquePointer?
            XCTAssertEqual(sqlite3_open(home.appendingPathComponent(filename).path, &db),SQLITE_OK)
            defer { sqlite3_close(db) }
            XCTAssertEqual(sqlite3_exec(db,sql,nil,nil,nil),SQLITE_OK)
        }
        func sample(_ access: ChatAccess, previous: [WorkItem.ID] = []) -> LocalActivity {
            LocalActivity.poll(access:access,previous:previous,since:now.addingTimeInterval(-10),now:now,home:home)
        }
        XCTAssertTrue(sample(.names).unavailable)
        XCTAssertFalse(sample(.off).unavailable)
        XCTAssertFalse(FileManager.default.fileExists(atPath:home.appendingPathComponent("sqlite/codex.db").path))
        try write("sqlite/codex.db", """
            CREATE TABLE active_chat_turns(thread_id TEXT);
            INSERT INTO active_chat_turns VALUES('\(key)');
            """)
        try write("state_5.sqlite", """
            CREATE TABLE threads(id TEXT, name TEXT, archived INTEGER, agent_path TEXT, attached_thread_parent_id TEXT);
            INSERT INTO threads VALUES('\(key)','Example',0,NULL,NULL);
            """)
        try write("thread_history_1.sqlite", """
            CREATE TABLE thread_turns(thread_id TEXT, turn_id TEXT, started_at INTEGER, completed_at INTEGER, status TEXT, rollout_ordinal INTEGER);
            INSERT INTO thread_turns VALUES('\(key)','\(run)',1899999800,NULL,'inProgress',1);
            """)
        XCTAssertTrue(sample(.names).questionsUnavailable)
        try write("logs_2.sqlite", """
            CREATE TABLE logs(thread_id TEXT,ts INTEGER,target TEXT,feedback_log_body TEXT);
            INSERT INTO logs VALUES('\(key)',1899999998,'codex_core::tools::parallel','otel.name="function_call" tool_name="request_user_input_async"');
            INSERT INTO logs VALUES('\(key)',1899999999,'unrelated','otel.name="function_call" tool_name="request_user_input_async"');
            """)
        let s = sample(.names)
        XCTAssertFalse(s.unavailable)
        XCTAssertFalse(s.questionsUnavailable)
        XCTAssertEqual(s.items.first?.name,"Example")
        XCTAssertEqual(s.items.first?.question,1899999998)
        XCTAssertEqual(sample(.counts).items.first?.name,"")
        XCTAssertTrue(sample(.off).items.isEmpty)
        var a = Activity()
        XCTAssertEqual(a.update(s.items,now:now)?.signal,.question)
        try write("sqlite/codex.db","DELETE FROM active_chat_turns;")
        func idle(_ access: ChatAccess) -> LocalActivity {
            LocalActivity.poll(access:access,previous:[],since:now,now:now,pinnedChatKey:key,home:home)
        }
        XCTAssertEqual(idle(.names).idleName, "Example")
        XCTAssertTrue(idle(.names).items.isEmpty)
        XCTAssertNil(idle(.counts).idleName)
        XCTAssertNil(idle(.off).idleName)
        XCTAssertNil(a.update(sample(.names,previous:a.chats).items,now:now))
        try write("thread_history_1.sqlite","UPDATE thread_turns SET status='completed',completed_at=1900000000;")
        let done = sample(.names,previous:a.chats)
        XCTAssertEqual(a.update(done.items,now:now.addingTimeInterval(2))?.signal,.reply)
        XCTAssertTrue(a.chats.isEmpty)
        XCTAssertNil(a.update(done.items,now:now.addingTimeInterval(4)))
    }
}
