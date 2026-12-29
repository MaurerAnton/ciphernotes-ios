// SPDX-License-Identifier: AGPL-3.0-only

import XCTest
@testable import CipherNotesCore

final class SQLiteNoteDatabaseTests: XCTestCase {
    private var tempDir: URL!
    private var dbURL: URL!
    private var database: SQLiteNoteDatabase!

    override func setUpWithError() throws {
        try super.setUpWithError()
        tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("ciphernotes-tests-\(UUID().uuidString)")
        dbURL = tempDir.appendingPathComponent("cipher_notes.db")
        database = try SQLiteNoteDatabase(fileURL: dbURL)
    }

    override func tearDownWithError() throws {
        database = nil
        if let tempDir {
            try? FileManager.default.removeItem(at: tempDir)
        }
        try super.tearDownWithError()
    }

    func testInsertFetchUpdateAndDeleteNote() async throws {
        let note = Note(
            id: "note-1",
            type: .text,
            title: "First Title",
            content: "Hello SQLite",
            itemsJson: "[]",
            encrypted: false,
            ciphertext: nil,
            tags: "work",
            createdAt: 1000,
            modifiedAt: 2000
        )
        try await database.insertNote(note)

        let fetched = try await database.getNoteById("note-1")
        XCTAssertEqual(fetched, note)

        var updated = note
        updated.title = "Updated Title"
        updated.content = "Updated body"
        updated.modifiedAt = 3000
        try await database.updateNote(updated)

        let refetched = try await database.getNoteById("note-1")
        XCTAssertEqual(refetched?.title, "Updated Title")
        XCTAssertEqual(refetched?.content, "Updated body")
        XCTAssertEqual(refetched?.modifiedAt, 3000)

        try await database.deleteNoteById("note-1")
        let deleted = try await database.getNoteById("note-1")
        XCTAssertNil(deleted)
    }

    func testGetAllNotesOrderedByModifiedAtDesc() async throws {
        let older = Note(id: "old", title: "Old", modifiedAt: 100)
        let middle = Note(id: "mid", title: "Mid", modifiedAt: 200)
        let newer = Note(id: "new", title: "New", modifiedAt: 300)

        try await database.insertNote(older)
        try await database.insertNote(newer)
        try await database.insertNote(middle)

        let all = try await database.getAllNotes()
        XCTAssertEqual(all.map(\.id), ["new", "mid", "old"])
    }

    func testSearchNotesMatchesTitleAndContent() async throws {
        try await database.insertNote(Note(id: "1", title: "Groceries", content: "apples and bananas"))
        try await database.insertNote(Note(id: "2", title: "Meeting", content: "Discuss banana bread recipe"))
        try await database.insertNote(Note(id: "3", title: "Other", content: "nothing here"))

        let matches = try await database.searchNotes(query: "banana")
        XCTAssertEqual(Set(matches.map(\.id)), Set(["1", "2"]))
    }

    func testGetNotesByTypeAndEncrypted() async throws {
        let textEncrypted = Note(id: "te", type: .text, encrypted: true, ciphertext: "c1", modifiedAt: 10)
        let textPlain = Note(id: "tp", type: .text, encrypted: false, modifiedAt: 20)
        let todoPlain = Note(id: "to", type: .todo, encrypted: false, modifiedAt: 30)

        try await database.insertNote(textEncrypted)
        try await database.insertNote(textPlain)
        try await database.insertNote(todoPlain)

        let texts = try await database.getNotesByType(.text)
        XCTAssertEqual(Set(texts.map(\.id)), Set(["te", "tp"]))

        let todos = try await database.getNotesByType(.todo)
        XCTAssertEqual(todos.map(\.id), ["to"])

        let encrypted = try await database.getEncryptedNotes()
        XCTAssertEqual(encrypted.map(\.id), ["te"])
        XCTAssertEqual(encrypted.first?.ciphertext, "c1")
    }

    func testDeleteAllNotesAndVacuum() async throws {
        try await database.insertNote(Note(id: "1", title: "One"))
        try await database.insertNote(Note(id: "2", title: "Two"))
        try await database.deleteAllNotes()
        try await database.runVacuum()

        let remaining = try await database.getAllNotes()
        XCTAssertTrue(remaining.isEmpty)
    }

    func testRepositoryCRUDAndObserverUpdates() async throws {
        let repo = NoteRepository(database: database)
        let exp = expectation(description: "observer notified with created note")
        var observedNotes: [Note] = []

        let token = repo.addObserver { notes in
            if notes.count == 1 {
                observedNotes = notes
                exp.fulfill()
            }
        }
        defer { repo.removeObserver(token) }

        let created = try await repo.createNote(type: .text)
        XCTAssertEqual(created.type, .text)

        await fulfillment(of: [exp], timeout: 2.0)
        XCTAssertEqual(observedNotes.first?.id, created.id)

        var edited = observedNotes.first!
        edited.title = "Edited"
        edited.content = "Body"
        let saved = try await repo.saveNote(edited)
        XCTAssertEqual(saved.title, "Edited")

        let fetched = try await repo.getNoteById(created.id)
        XCTAssertEqual(fetched?.title, "Edited")

        try await repo.deleteNote(id: created.id)
        let afterDelete = try await repo.getNoteById(created.id)
        XCTAssertNil(afterDelete)
    }
}
