// SPDX-License-Identifier: AGPL-3.0-only

import Foundation

/// Upstream: `dev.cipher.notes.data.NoteRepository`
public final class NoteRepository: @unchecked Sendable {
    private let database: NoteDatabase
    private let writeGate = SerialAsyncQueue()
    private let nowMillis: @Sendable () -> Int64

    private let observerLock = NSLock()
    private var observers: [UUID: ([Note]) -> Void] = [:]

    public init(
        database: NoteDatabase,
        nowMillis: @escaping @Sendable () -> Int64 = { Int64(Date().timeIntervalSince1970 * 1000) }
    ) {
        self.database = database
        self.nowMillis = nowMillis
    }

    public func getAllNotes() async throws -> [Note] {
        try await database.getAllNotes()
    }

    public func searchNotes(query: String) async throws -> [Note] {
        try await database.searchNotes(query: query)
    }

    public func getNotesByType(_ type: NoteType) async throws -> [Note] {
        try await database.getNotesByType(type)
    }

    public func getEncryptedNotes() async throws -> [Note] {
        try await database.getEncryptedNotes()
    }

    public func getNoteById(_ id: String) async throws -> Note? {
        try await database.getNoteById(id)
    }

    public func createNote(type: NoteType) async throws -> Note {
        try await writeGate.run {
            let now = self.nowMillis()
            let note = Note(
                id: UUID().uuidString,
                type: type,
                title: "",
                content: "",
                itemsJson: "[]",
                encrypted: false,
                ciphertext: nil,
                tags: "",
                createdAt: now,
                modifiedAt: now
            )
            try await self.database.insertNote(note)
            await self.notifyObservers()
            return note
        }
    }

    @discardableResult
    public func saveNote(_ note: Note) async throws -> Note {
        try await writeGate.run {
            let updated = note.withModifiedNow(self.nowMillis())
            try await self.database.insertNote(updated)
            await self.notifyObservers()
            return updated
        }
    }

    public func deleteNote(id: String) async throws {
        try await writeGate.run {
            try await self.database.deleteNoteById(id)
            await self.notifyObservers()
        }
    }

    public func deleteAllNotes() async throws {
        try await writeGate.run {
            try await self.database.deleteAllNotes()
            do {
                try await self.database.runVacuum()
            } catch {
                // Vacuum is best-effort, matching upstream NoteRepository.
            }
            await self.notifyObservers()
        }
    }

    public func insertOrUpdateNote(_ note: Note) async throws {
        try await writeGate.run {
            try await self.database.insertNote(note)
            await self.notifyObservers()
        }
    }

    public func insertOrUpdateNotes(_ notes: [Note]) async throws {
        try await writeGate.run {
            for note in notes {
                try await self.database.insertNote(note)
            }
            await self.notifyObservers()
        }
    }

    // MARK: - Reactive observation (models Room Flow<List<Note>>)

    @discardableResult
    public func addObserver(_ observer: @escaping ([Note]) -> Void) -> UUID {
        let token = UUID()
        observerLock.withLock {
            observers[token] = observer
        }
        Task {
            if let notes = try? await self.getAllNotes() {
                observer(notes)
            }
        }
        return token
    }

    public func removeObserver(_ token: UUID) {
        observerLock.withLock {
            observers.removeValue(forKey: token)
        }
    }

    private func notifyObservers() async {
        let current = (try? await database.getAllNotes()) ?? []
        let callbacks = observerLock.withLock { Array(observers.values) }
        guard !callbacks.isEmpty else { return }
        await MainActor.run {
            for callback in callbacks {
                callback(current)
            }
        }
    }
}
