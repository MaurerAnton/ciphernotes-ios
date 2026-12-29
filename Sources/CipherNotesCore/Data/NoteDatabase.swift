// SPDX-License-Identifier: AGPL-3.0-only

import Foundation
import SQLite3

/// Errors thrown by note storage.
public enum DatabaseError: Error, LocalizedError {
    case openFailed(String)
    case prepareFailed(String)
    case executionFailed(String)
    case invalidDatabasePath

    public var errorDescription: String? {
        switch self {
        case .openFailed(let message): return "Failed to open database: \(message)"
        case .prepareFailed(let message): return "Failed to prepare SQL statement: \(message)"
        case .executionFailed(let message): return "SQL execution failed: \(message)"
        case .invalidDatabasePath: return "Invalid database file path."
        }
    }
}

/// Upstream: `dev.cipher.notes.data.NoteDao` & `NoteDatabase`
public protocol NoteDatabase: AnyObject, Sendable {
    func getAllNotes() async throws -> [Note]
    func getNoteById(_ id: String) async throws -> Note?
    func searchNotes(query: String) async throws -> [Note]
    func getNotesByType(_ type: NoteType) async throws -> [Note]
    func getEncryptedNotes() async throws -> [Note]
    func insertNote(_ note: Note) async throws
    func updateNote(_ note: Note) async throws
    func deleteNote(_ note: Note) async throws
    func deleteNoteById(_ id: String) async throws
    func deleteAllNotes() async throws
    func runVacuum() async throws
}

/// Serial FIFO async gate to enforce deterministic write ordering without losing mutations.
public final class SerialAsyncQueue: @unchecked Sendable {
    private let lock = NSLock()
    private var tail: Task<Void, Never>?

    public init() {}

    public func run<T: Sendable>(_ operation: @escaping @Sendable () async throws -> T) async throws -> T {
        let previous = lock.withLock { tail }
        let current = Task {
            _ = await previous?.value
        }
        lock.withLock { tail = current }
        _ = await previous?.value
        return try await operation()
    }
}

private let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

/// Native SQLite3 implementation of `NoteDatabase` using `libsqlite3`.
public final class SQLiteNoteDatabase: NoteDatabase, @unchecked Sendable {
    private let queue: DispatchQueue
    private var db: OpaquePointer?
    private let fileURL: URL

    public init(fileURL: URL? = nil) throws {
        self.fileURL = fileURL ?? Self.defaultDatabaseURL()
        self.queue = DispatchQueue(label: "com.maureranton.ciphernotes.sqlite", qos: .userInitiated)

        let parent = self.fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)

        var handle: OpaquePointer?
        let flags = SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX
        let result = sqlite3_open_v2(self.fileURL.path, &handle, flags, nil)
        guard result == SQLITE_OK, let opened = handle else {
            let message = handle.flatMap { String(cString: sqlite3_errmsg($0)) } ?? "Unknown error"
            if let handle { sqlite3_close(handle) }
            throw DatabaseError.openFailed(message)
        }
        self.db = opened
        try createSchema()
    }

    deinit {
        if let db {
            sqlite3_close(db)
        }
    }

    public static func defaultDatabaseURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("CipherNotes", isDirectory: true)
            .appendingPathComponent("cipher_notes.db")
    }

    private func createSchema() throws {
        try queue.sync {
            let sql = """
            CREATE TABLE IF NOT EXISTS notes (
                id TEXT PRIMARY KEY NOT NULL,
                type TEXT NOT NULL DEFAULT 'TEXT',
                title TEXT NOT NULL DEFAULT '',
                content TEXT NOT NULL DEFAULT '',
                itemsJson TEXT NOT NULL DEFAULT '[]',
                encrypted INTEGER NOT NULL DEFAULT 0,
                ciphertext TEXT,
                tags TEXT NOT NULL DEFAULT '',
                createdAt INTEGER NOT NULL,
                modifiedAt INTEGER NOT NULL
            );
            CREATE INDEX IF NOT EXISTS idx_notes_modifiedAt ON notes(modifiedAt DESC);
            CREATE INDEX IF NOT EXISTS idx_notes_type ON notes(type);
            CREATE INDEX IF NOT EXISTS idx_notes_encrypted ON notes(encrypted);
            """
            var errMsg: UnsafeMutablePointer<CChar>?
            let code = sqlite3_exec(db, sql, nil, nil, &errMsg)
            if code != SQLITE_OK {
                let message = errMsg.map { String(cString: $0) } ?? "Schema creation error"
                if let errMsg { sqlite3_free(errMsg) }
                throw DatabaseError.executionFailed(message)
            }
        }
    }

    public func getAllNotes() async throws -> [Note] {
        try await perform {
            let sql = "SELECT id, type, title, content, itemsJson, encrypted, ciphertext, tags, createdAt, modifiedAt FROM notes ORDER BY modifiedAt DESC"
            return try self.queryNotes(sql: sql)
        }
    }

    public func getNoteById(_ id: String) async throws -> Note? {
        try await perform {
            let sql = "SELECT id, type, title, content, itemsJson, encrypted, ciphertext, tags, createdAt, modifiedAt FROM notes WHERE id = ? LIMIT 1"
            return try self.queryNotes(sql: sql, bindings: [id]).first
        }
    }

    public func searchNotes(query: String) async throws -> [Note] {
        try await perform {
            let pattern = "%\(query)%"
            let sql = "SELECT id, type, title, content, itemsJson, encrypted, ciphertext, tags, createdAt, modifiedAt FROM notes WHERE title LIKE ? OR content LIKE ? ORDER BY modifiedAt DESC"
            return try self.queryNotes(sql: sql, bindings: [pattern, pattern])
        }
    }

    public func getNotesByType(_ type: NoteType) async throws -> [Note] {
        try await perform {
            let sql = "SELECT id, type, title, content, itemsJson, encrypted, ciphertext, tags, createdAt, modifiedAt FROM notes WHERE type = ? ORDER BY modifiedAt DESC"
            return try self.queryNotes(sql: sql, bindings: [type.upstreamRawValue])
        }
    }

    public func getEncryptedNotes() async throws -> [Note] {
        try await perform {
            let sql = "SELECT id, type, title, content, itemsJson, encrypted, ciphertext, tags, createdAt, modifiedAt FROM notes WHERE encrypted = 1 ORDER BY modifiedAt DESC"
            return try self.queryNotes(sql: sql)
        }
    }

    public func insertNote(_ note: Note) async throws {
        try await perform {
            let sql = """
            INSERT OR REPLACE INTO notes
            (id, type, title, content, itemsJson, encrypted, ciphertext, tags, createdAt, modifiedAt)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """
            try self.executeWrite(
                sql: sql,
                bindings: [
                    note.id,
                    note.type.upstreamRawValue,
                    note.title,
                    note.content,
                    note.itemsJson,
                    note.encrypted ? 1 : 0,
                    note.ciphertext ?? NSNull(),
                    note.tags,
                    note.createdAt,
                    note.modifiedAt
                ]
            )
        }
    }

    public func updateNote(_ note: Note) async throws {
        try await insertNote(note)
    }

    public func deleteNote(_ note: Note) async throws {
        try await deleteNoteById(note.id)
    }

    public func deleteNoteById(_ id: String) async throws {
        try await perform {
            try self.executeWrite(sql: "DELETE FROM notes WHERE id = ?", bindings: [id])
        }
    }

    public func deleteAllNotes() async throws {
        try await perform {
            try self.executeWrite(sql: "DELETE FROM notes", bindings: [])
        }
    }

    public func runVacuum() async throws {
        try await perform {
            var errMsg: UnsafeMutablePointer<CChar>?
            let code = sqlite3_exec(self.db, "VACUUM", nil, nil, &errMsg)
            if code != SQLITE_OK {
                let message = errMsg.map { String(cString: $0) } ?? "VACUUM failed"
                if let errMsg { sqlite3_free(errMsg) }
                throw DatabaseError.executionFailed(message)
            }
        }
    }

    // MARK: - SQLite helpers

    private func perform<T: Sendable>(_ work: @escaping @Sendable () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                do {
                    let result = try work()
                    continuation.resume(returning: result)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func queryNotes(sql: String, bindings: [Any] = []) throws -> [Note] {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else {
            throw DatabaseError.prepareFailed(lastErrorMessage())
        }
        defer { sqlite3_finalize(statement) }
        bind(bindings, to: statement)

        var notes: [Note] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            let id = columnString(statement, 0) ?? UUID().uuidString
            let typeRaw = columnString(statement, 1) ?? NoteType.text.upstreamRawValue
            let title = columnString(statement, 2) ?? ""
            let content = columnString(statement, 3) ?? ""
            let itemsJson = columnString(statement, 4) ?? "[]"
            let encrypted = sqlite3_column_int(statement, 5) != 0
            let ciphertext = columnString(statement, 6)
            let tags = columnString(statement, 7) ?? ""
            let createdAt = sqlite3_column_int64(statement, 8)
            let modifiedAt = sqlite3_column_int64(statement, 9)

            notes.append(
                Note(
                    id: id,
                    type: NoteConverters.toNoteType(typeRaw),
                    title: title,
                    content: content,
                    itemsJson: itemsJson,
                    encrypted: encrypted,
                    ciphertext: ciphertext,
                    tags: tags,
                    createdAt: createdAt,
                    modifiedAt: modifiedAt
                )
            )
        }
        return notes
    }

    private func executeWrite(sql: String, bindings: [Any]) throws {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else {
            throw DatabaseError.prepareFailed(lastErrorMessage())
        }
        defer { sqlite3_finalize(statement) }
        bind(bindings, to: statement)
        let code = sqlite3_step(statement)
        guard code == SQLITE_DONE else {
            throw DatabaseError.executionFailed(lastErrorMessage())
        }
    }

    private func bind(_ bindings: [Any], to statement: OpaquePointer?) {
        for (offset, value) in bindings.enumerated() {
            let index = Int32(offset + 1)
            switch value {
            case let string as String:
                sqlite3_bind_text(statement, index, string, -1, sqliteTransient)
            case let int as Int:
                sqlite3_bind_int64(statement, index, Int64(int))
            case let int64 as Int64:
                sqlite3_bind_int64(statement, index, int64)
            case is NSNull:
                sqlite3_bind_null(statement, index)
            default:
                sqlite3_bind_text(statement, index, String(describing: value), -1, sqliteTransient)
            }
        }
    }

    private func columnString(_ statement: OpaquePointer?, _ index: Int32) -> String? {
        guard sqlite3_column_type(statement, index) != SQLITE_NULL,
              let cString = sqlite3_column_text(statement, index) else {
            return nil
        }
        return String(cString: cString)
    }

    private func lastErrorMessage() -> String {
        guard let db else { return "Database closed" }
        return String(cString: sqlite3_errmsg(db))
    }
}

/// Thread-safe in-memory note database conforming to the same contract as `SQLiteNoteDatabase`.
public final class InMemoryNoteDatabase: NoteDatabase, @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String: Note] = [:]

    public init(initialNotes: [Note] = []) {
        for note in initialNotes {
            storage[note.id] = note
        }
    }

    public func getAllNotes() async throws -> [Note] {
        lock.withLock {
            storage.values.sorted { lhs, rhs in
                if lhs.modifiedAt != rhs.modifiedAt {
                    return lhs.modifiedAt > rhs.modifiedAt
                }
                return lhs.id < rhs.id
            }
        }
    }

    public func getNoteById(_ id: String) async throws -> Note? {
        lock.withLock { storage[id] }
    }

    public func searchNotes(query: String) async throws -> [Note] {
        lock.withLock {
            storage.values
                .filter { $0.title.localizedCaseInsensitiveContains(query) || $0.content.localizedCaseInsensitiveContains(query) }
                .sorted { $0.modifiedAt > $1.modifiedAt }
        }
    }

    public func getNotesByType(_ type: NoteType) async throws -> [Note] {
        lock.withLock {
            storage.values
                .filter { $0.type == type }
                .sorted { $0.modifiedAt > $1.modifiedAt }
        }
    }

    public func getEncryptedNotes() async throws -> [Note] {
        lock.withLock {
            storage.values
                .filter(\.encrypted)
                .sorted { $0.modifiedAt > $1.modifiedAt }
        }
    }

    public func insertNote(_ note: Note) async throws {
        lock.withLock { storage[note.id] = note }
    }

    public func updateNote(_ note: Note) async throws {
        lock.withLock { storage[note.id] = note }
    }

    public func deleteNote(_ note: Note) async throws {
        lock.withLock { storage.removeValue(forKey: note.id) }
    }

    public func deleteNoteById(_ id: String) async throws {
        lock.withLock { storage.removeValue(forKey: id) }
    }

    public func deleteAllNotes() async throws {
        lock.withLock { storage.removeAll() }
    }

    public func runVacuum() async throws {
        // In-memory store has no file pages to compact.
    }
}
