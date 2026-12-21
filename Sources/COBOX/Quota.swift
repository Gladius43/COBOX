import Darwin
import Foundation

struct QuotaWindow: Sendable {
    let remaining: Int
    let resetsAt: Date?
}

struct QuotaSnapshot: Sendable {
    let weekly: QuotaWindow?
    let fiveHour: QuotaWindow?
    let fetchedAt: Date
}

enum QuotaProvider {
    enum Failure: LocalizedError {
        case missingCLI, unavailable, timeout, noWindow

        var errorDescription: String? {
            switch self {
            case .missingCLI: return T("Codex CLI not found. Check your ChatGPT or Codex installation.")
            case .unavailable: return T("Codex limits are unavailable. Check your connection and sign in to Codex.")
            case .timeout: return T("Codex did not respond within 15 seconds.")
            case .noWindow: return T("Codex returned neither a weekly nor a 5-hour limit.")
            }
        }
    }

    // LaunchServices does not usually inherit an interactive shell's PATH.
    private static let paths = [
        "/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex",
        "/Applications/Codex.app/Contents/Resources/codex",
        "/opt/homebrew/bin/codex", "/usr/local/bin/codex"
    ]

    static func read() async throws -> QuotaSnapshot {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                do {
                    guard let path = paths.first(where: FileManager.default.isExecutableFile(atPath:))
                    else { throw Failure.missingCLI }
                    continuation.resume(returning: try query(path: path))
                } catch {
                    continuation.resume(throwing: error as? Failure ?? Failure.unavailable)
                }
            }
        }
    }

    // A private stdio connection, with no shell, thread, prompt or credentials in the app.
    private static func query(path: String) throws -> QuotaSnapshot {
        let process = Process()
        let input = Pipe(), output = Pipe()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = ["app-server", "--listen", "stdio://"]
        process.currentDirectoryURL = URL(fileURLWithPath: "/")
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        let exited = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in exited.signal() }
        let writer = input.fileHandleForWriting
        guard fcntl(writer.fileDescriptor, F_SETNOSIGPIPE, 1) == 0 else { throw Failure.unavailable }
        try process.run()
        defer {
            try? writer.close() // EOF normally shuts down app-server.
            if exited.wait(timeout: .now() + 0.5) == .timedOut && process.isRunning {
                process.terminate()
                if exited.wait(timeout: .now() + 0.5) == .timedOut && process.isRunning {
                    kill(process.processIdentifier, SIGKILL)
                }
            }
        }

        let deadline = ProcessInfo.processInfo.systemUptime + 15
        var fd = pollfd(fd: output.fileHandleForReading.fileDescriptor, events: Int16(POLLIN), revents: 0)
        var pending = Data()
        func reply(_ id: Int) throws -> Data {
            while true {
                while let end = pending.firstIndex(of: 10) {
                    let line = pending.prefix(upTo: end)
                    pending.removeSubrange(...end)
                    guard let envelope = try? JSONDecoder().decode(Envelope.self, from: line),
                          envelope.id == id, envelope.method == nil else { continue }
                    guard envelope.error == nil else { throw Failure.unavailable }
                    return line
                }
                let ms = Int32(max(0, (deadline - ProcessInfo.processInfo.systemUptime) * 1000))
                guard ms > 0 else { throw Failure.timeout }
                let ready = poll(&fd, 1, ms)
                if ready < 0 && errno == EINTR { continue }
                guard ready != 0 else { throw Failure.timeout }
                guard ready > 0, fd.revents & Int16(POLLIN) != 0 else { throw Failure.unavailable }
                let chunk = output.fileHandleForReading.availableData
                guard !chunk.isEmpty, pending.count + chunk.count <= 1_048_576 else { throw Failure.unavailable }
                pending.append(chunk)
            }
        }

        let initialize = #"{"id":1,"method":"initialize","params":{"clientInfo":{"name":"cobox","title":"COBOX","version":"1.0.0"}}}"#
        try writer.write(contentsOf: Data((initialize + "\n").utf8))
        _ = try reply(1)
        let request = """
        {"method":"initialized","params":{}}
        {"id":2,"method":"account/rateLimits/read"}

        """
        try writer.write(contentsOf: Data(request.utf8))
        return try parse(reply(2))
    }

    private struct Envelope: Decodable {
        struct RPCError: Decodable { let code: Int }
        let id: Int
        let method: String?
        let error: RPCError?
    }

    private struct Response: Decodable {
        struct Window: Decodable {
            let usedPercent: Int
            let windowDurationMins: Int?
            let resetsAt: TimeInterval?
        }
        struct Bucket: Decodable {
            let limitId: String?
            let primary: Window?
            let secondary: Window?
        }
        struct Buckets: Decodable { let codex: Bucket? }
        struct Result: Decodable {
            let rateLimitsByLimitId: Buckets?
            let rateLimits: Bucket?
        }
        let result: Result
    }

    static func parse(_ data: Data) throws -> QuotaSnapshot {
        let result = try JSONDecoder().decode(Response.self, from: data).result
        guard let bucket = result.rateLimitsByLimitId?.codex ?? result.rateLimits,
              bucket.limitId == nil || bucket.limitId == "codex" else { throw Failure.noWindow }
        // Either slot can contain the weekly quota, including primary on a one-window account.
        func window(minutes: Int) -> QuotaWindow? {
            guard let w = [bucket.primary, bucket.secondary].compactMap({ $0 })
                .first(where: { $0.windowDurationMins == minutes }), w.usedPercent >= 0 else { return nil }
            return QuotaWindow(remaining: max(0, 100 - w.usedPercent),
                               resetsAt: w.resetsAt.map(Date.init(timeIntervalSince1970:)))
        }
        let snapshot = QuotaSnapshot(weekly: window(minutes: 7 * 24 * 60), fiveHour: window(minutes: 300),
                                     fetchedAt: Date())
        guard snapshot.weekly != nil || snapshot.fiveHour != nil else { throw Failure.noWindow }
        return snapshot
    }
}
