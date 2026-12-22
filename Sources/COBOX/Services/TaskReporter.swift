import Foundation
import Darwin

/// User-owned, expiring local task reports. No network listener or command execution.
struct TaskReporter {
    private struct Entry: Codable {
        let id: UUID
        let name: String
        let started: Date
        var updated: Date
        var phase: WorkItem.Phase = .running
        var percent: Int?
        var issues: Int?
    }
    enum Failure: Error { case usage, invalid }
    static let usage = """
        COBOX task start NAME
        COBOX task update ID PROCESSED TOTAL
        COBOX task finish ID | fail ID | cancel ID | review ID COUNT
        """
    var folder: URL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/COBOX/Tasks")
    private let fm = FileManager.default
    private func path(_ id: UUID) -> URL { folder.appendingPathComponent(id.uuidString + ".json") }
    private var privateFolder: Bool {
        guard let attr = try? fm.attributesOfItem(atPath: folder.path),
              attr[.type] as? FileAttributeType == .typeDirectory,
              attr[.ownerAccountID] as? UInt32 == getuid(),
              let mode = attr[.posixPermissions] as? Int else { return false }
        return mode & 0o077 == 0
    }

    private func read(_ url: URL) throws -> Entry {
        let fd = open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard fd >= 0 else { throw Failure.invalid }
        defer { close(fd) }
        var info = stat()
        guard fstat(fd, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG, info.st_uid == getuid(),
              (1...4096).contains(info.st_size) else { throw Failure.invalid }
        let data = try FileHandle(fileDescriptor: fd, closeOnDealloc: false).read(upToCount: 4096) ?? Data()
        let item = try JSONDecoder().decode(Entry.self, from: data)
        guard path(item.id).lastPathComponent == url.lastPathComponent,
              Self.valid(item.name), (0...100).contains(item.percent ?? 0),
              (1...999999999).contains(item.issues ?? 1), item.started <= item.updated else { throw Failure.invalid }
        return item
    }

    private static func valid(_ name: String) -> Bool {
        (1...72).contains(name.utf8.count) && name.rangeOfCharacter(from: .controlCharacters) == nil
            && !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func run(_ args: [String], now: Date) throws -> String {
        guard args.count >= 2 else { throw Failure.usage }
        try fm.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        guard privateFolder else { throw Failure.invalid }
        var entry: Entry
        if args[0] == "start" {
            guard args.count == 2, Self.valid(args[1]) else { throw Failure.usage }
            entry = Entry(id: UUID(), name: args[1], started: now, updated: now)
        } else {
            guard let id = UUID(uuidString: args[1]) else { throw Failure.usage }
            entry = try read(path(id))
            guard entry.phase == .running, now >= entry.updated else { throw Failure.invalid }
            switch (args[0], args.count) {
            case ("update",4):
                guard let done = Int(args[2]), let total = Int(args[3]), total > 0, done >= 0, done <= total else {
                    throw Failure.usage
                }
                entry.percent = done == total ? 100 : min(99, Int(100 * Double(done) / Double(total)))
            case ("review",3):
                guard let count = Int(args[2]), (1...999999999).contains(count) else { throw Failure.usage }
                entry.phase = .review
                entry.issues = count
            case ("finish",2): entry.phase = .finished
            case ("fail",2): entry.phase = .failed
            case ("cancel",2): entry.phase = .interrupted
            default: throw Failure.usage
            }
            entry.updated = now
        }
        try JSONEncoder().encode(entry).write(to: path(entry.id), options: .atomic)
        return entry.id.uuidString
    }

    func current(at now: Date) -> [WorkItem] {
        guard privateFolder, let files = try? fm.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil,
                                                     options: .skipsHiddenFiles) else { return [] }
        return files.prefix(256).compactMap { url in
            guard url.pathExtension == "json", UUID(uuidString: url.deletingPathExtension().lastPathComponent) != nil,
                  let entry = try? read(url) else { return nil }
            let age = now.timeIntervalSince(entry.updated)
            guard age >= -2 else { return nil }
            if age > (entry.phase == .running ? 900 : 30) {
                // Allow an idle writer to resume for a day. Never recursively remove a path.
                if entry.phase != .running || age > 86400 { _ = unlink(url.path) }
                return nil
            }
            let key = entry.id.uuidString
            return WorkItem(id: .init(origin: .script, key: key, run: key), name: entry.name,
                            started: entry.started, phase: entry.phase, percent: entry.percent, issues: entry.issues)
        }
    }
}
