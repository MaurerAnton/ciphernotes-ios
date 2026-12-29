// SPDX-License-Identifier: AGPL-3.0-only

import XCTest
@testable import CipherNotesCore

@MainActor
final class ViewModelTests: XCTestCase {
    private var database: InMemoryNoteDatabase!
    private var repo: NoteRepository!
    private var prefs: InMemoryPreferencesStore!
    private var keychain: InMemoryKeychainStore!
    private var crypto: CryptoManager!

    override func setUp() async throws {
        try await super.setUp()
        database = InMemoryNoteDatabase()
        repo = NoteRepository(database: database)
        prefs = InMemoryPreferencesStore()
        keychain = InMemoryKeychainStore()
        crypto = CryptoManager(keychain: keychain)
    }

    func testNoteListFilterSearchSortAndPins() async throws {
        let base: Int64 = 1_700_000_000_000
        try await repo.insertOrUpdateNotes([
            Note(
                id: "text-1",
                type: .text,
                title: "Alpha Note",
                content: "Contains secret keyword",
                createdAt: base - 4000,
                modifiedAt: base - 1000
            ),
            Note(
                id: "todo-1",
                type: .todo,
                title: "Beta Checklist",
                itemsJson: JsonUtils.todoItemsToJson([TodoItem(text: "Milk", done: false)]),
                createdAt: base - 3000,
                modifiedAt: base - 500
            ),
            Note(
                id: "enc-1",
                type: .text,
                title: "Gamma Locked",
                content: "hidden",
                encrypted: true,
                ciphertext: "cipher",
                createdAt: base - 2000,
                modifiedAt: base - 2000
            )
        ])

        let vm = NoteListViewModel(repo: repo, preferences: prefs)
        await vm.refresh()
        XCTAssertEqual(vm.uiState.notes.map(\.id), ["todo-1", "text-1", "enc-1"])

        // Filter notes
        vm.setFilter("note")
        XCTAssertEqual(vm.uiState.notes.map(\.id), ["text-1", "enc-1"])

        // Filter checklists
        vm.setFilter("todo")
        XCTAssertEqual(vm.uiState.notes.map(\.id), ["todo-1"])

        // Filter encrypted
        vm.setFilter("encrypted")
        XCTAssertEqual(vm.uiState.notes.map(\.id), ["enc-1"])

        // Search does not leak or match content of encrypted notes
        vm.setFilter("all")
        vm.setSearchQuery("secret")
        XCTAssertEqual(vm.uiState.notes.map(\.id), ["text-1"])

        vm.setSearchQuery("gamma")
        XCTAssertEqual(vm.uiState.notes.map(\.id), ["enc-1"])

        // Sort by title ascending
        vm.setSearchQuery("")
        vm.setSortBy("title")
        XCTAssertEqual(vm.uiState.notes.map(\.title), ["Alpha Note", "Beta Checklist", "Gamma Locked"])

        // Pinning promotes note to top and persists in preferences
        vm.setSortBy("modified")
        vm.togglePin(noteId: "enc-1")
        XCTAssertEqual(vm.uiState.notes.first?.id, "enc-1")
        XCTAssertTrue(prefs.pinnedNoteIds.contains("enc-1"))

        vm.togglePin(noteId: "enc-1")
        XCTAssertFalse(prefs.pinnedNoteIds.contains("enc-1"))
        XCTAssertEqual(vm.uiState.notes.first?.id, "todo-1")
    }

    func testEditorEncryptUnlockEditAndDeleteFlow() async throws {
        let created = try await repo.createNote(type: .text)
        let editor = NoteEditorViewModel(noteId: created.id, repo: repo, crypto: crypto)
        await editor.loadNote()
        XCTAssertEqual(editor.uiState.note?.id, created.id)
        XCTAssertFalse(editor.uiState.isLocked)

        editor.setTitle("My Secret Note")
        editor.setContent("Top secret body")
        await editor.save()

        // Encrypt note with biometric cache
        await editor.performEncrypt(password: "vault-123", enableBiometric: true)
        XCTAssertTrue(editor.uiState.encrypted)
        XCTAssertTrue(editor.uiState.isLocked)
        XCTAssertTrue(editor.uiState.hasBiometric)
        XCTAssertTrue(crypto.hasBiometricPassword(noteId: created.id))

        let storedOptional = try await repo.getNoteById(created.id)
        let stored = try XCTUnwrap(storedOptional)
        XCTAssertTrue(stored.encrypted)
        XCTAssertEqual(stored.content, "")
        XCTAssertNotNil(stored.ciphertext)

        // Re-open in fresh ViewModel and verify locked state
        let editor2 = NoteEditorViewModel(noteId: created.id, repo: repo, crypto: crypto)
        await editor2.loadNote()
        XCTAssertTrue(editor2.uiState.isLocked)
        XCTAssertTrue(editor2.uiState.hasBiometric)

        // Wrong password fails and stays locked
        await editor2.unlock(password: "wrong-password")
        XCTAssertTrue(editor2.uiState.isLocked)
        XCTAssertEqual(editor2.uiState.error, "Wrong password")

        // Biometric unlock uses cached password
        await editor2.unlockWithBiometric()
        XCTAssertFalse(editor2.uiState.isLocked)
        XCTAssertEqual(editor2.uiState.title, "My Secret Note")
        XCTAssertEqual(editor2.uiState.content, "Top secret body")

        // Editing locked-decryption note re-encrypts with currentUserPassword
        editor2.setContent("Updated encrypted body")
        await editor2.save()

        let editor3 = NoteEditorViewModel(noteId: created.id, repo: repo, crypto: crypto)
        await editor3.loadNote()
        await editor3.unlock(password: "vault-123")
        XCTAssertEqual(editor3.uiState.content, "Updated encrypted body")

        // Delete removes note and biometric password
        await editor3.delete()
        let deletedNote = try await repo.getNoteById(created.id)
        XCTAssertNil(deletedNote)
        XCTAssertFalse(crypto.hasBiometricPassword(noteId: created.id))
    }

    func testTodoEditorLifecycle() async throws {
        let created = try await repo.createNote(type: .todo)
        let editor = NoteEditorViewModel(noteId: created.id, repo: repo, crypto: crypto)
        await editor.loadNote()

        editor.setTitle("Shopping List")
        editor.addTodoItem(text: "Bread")
        editor.addTodoItem(text: "Milk")
        await editor.save()

        XCTAssertEqual(editor.uiState.items.count, 2)
        let firstId = editor.uiState.items[0].id
        editor.updateTodoItem(id: firstId, done: true)
        await editor.save()

        let storedOptional = try await repo.getNoteById(created.id)
        let stored = try XCTUnwrap(storedOptional)
        XCTAssertEqual(stored.items.count, 2)
        XCTAssertTrue(stored.items[0].done)

        // Encrypt checklist
        await editor.performEncrypt(password: "todo-pass", enableBiometric: false)
        let storedEncryptedOptional = try await repo.getNoteById(created.id)
        let storedEncrypted = try XCTUnwrap(storedEncryptedOptional)
        XCTAssertTrue(storedEncrypted.encrypted)
        XCTAssertEqual(storedEncrypted.itemsJson, "[]")

        // Unlock restores items
        let editor2 = NoteEditorViewModel(noteId: created.id, repo: repo, crypto: crypto)
        await editor2.loadNote()
        await editor2.unlock(password: "todo-pass")
        XCTAssertFalse(editor2.uiState.isLocked)
        XCTAssertEqual(editor2.uiState.items.map(\.text), ["Bread", "Milk"])

        // Delete single item
        editor2.deleteTodoItem(id: firstId)
        await editor2.save()
        XCTAssertEqual(editor2.uiState.items.map(\.text), ["Milk"])
    }

    func testSettingsBackupExportImportAndNuclearWipe() async throws {
        let settings = SettingsViewModel(repo: repo, preferences: prefs, crypto: crypto)
        let n1 = try await repo.createNote(type: .text)
        var edited = n1
        edited.title = "Backup Note"
        edited.content = "Exportable text"
        try await repo.saveNote(edited)

        // Encrypted backup export + import round-trip
        let exported = await settings.exportBackup(password: "backup-pw")
        guard case .success(let data) = exported else {
            return XCTFail("Expected encrypted export to succeed")
        }
        XCTAssertTrue(BackupCrypto.isCipherFile(data))

        // Import without password returns .passwordRequired
        let missingPw = await settings.importBackup(data: data, password: nil)
        XCTAssertEqual(missingPw, .failure(.passwordRequired))

        // Import wrong password returns .incorrectPasswordOrCorrupted
        let wrongPw = await settings.importBackup(data: data, password: "bad")
        XCTAssertEqual(wrongPw, .failure(.incorrectPasswordOrCorrupted))

        // Wipe everything, then import with correct password
        await settings.nuclearWipe()
        let afterWipe = try await repo.getAllNotes()
        XCTAssertTrue(afterWipe.isEmpty)

        let imported = await settings.importBackup(data: data, password: "backup-pw")
        XCTAssertEqual(imported, .success(1))
        let restored = try await repo.getAllNotes()
        XCTAssertEqual(restored.count, 1)
        XCTAssertEqual(restored.first?.title, "Backup Note")

        // Widget selection capped to 4 notes
        settings.updateSelectedWidgetNotes(["a", "b", "c", "d", "e"])
        XCTAssertEqual(settings.uiState.selectedWidgetNoteIds.count, 4)

        // Settings persistence
        settings.setDynamicColors(false)
        settings.setAppLock(true)
        settings.setAppPin("1234")
        settings.setWidgetContentVisible(true)
        XCTAssertFalse(prefs.useDynamicColors)
        XCTAssertTrue(prefs.isAppLockEnabled)
        XCTAssertEqual(prefs.appPin, "1234")
        XCTAssertTrue(prefs.isWidgetContentVisible)
    }

    func testSharedTextSanitizerAndEditorTextTools() {
        let raw = "Read this great article, \"Smart Home Tips\" [12] https://example.com/post#:~:text=highlight"
        let sanitized = SharedTextSanitizer.sanitize(raw)
        XCTAssertTrue(sanitized.contains("Smart Home Tips"))
        XCTAssertTrue(sanitized.contains("Source: https://example.com/post"))
        XCTAssertTrue(sanitized.contains("Source: https://example.com/post"))
        XCTAssertFalse(sanitized.contains("#:~:text="))
        XCTAssertFalse(sanitized.contains("[12]"))

        let urlOnly = SharedTextSanitizer.sanitize("https://only-url.example")
        XCTAssertEqual(urlOnly, "https://only-url.example")

        // Markdown toolbar insertions
        let headingAtStart = EditorTextTools.applyMarkdown(style: .heading, to: "", selectedRange: NSRange(location: 0, length: 0))
        XCTAssertEqual(headingAtStart.text, "# ")
        XCTAssertEqual(headingAtStart.cursorOffset, 2)

        let headingMidText = EditorTextTools.applyMarkdown(style: .heading, to: "Hello", selectedRange: NSRange(location: 5, length: 0))
        XCTAssertEqual(headingMidText.text, "Hello\n# ")
        XCTAssertEqual(headingMidText.cursorOffset, 7)

        let boldInsert = EditorTextTools.applyMarkdown(style: .bold, to: "Hello", selectedRange: NSRange(location: 5, length: 0))
        XCTAssertEqual(boldInsert.text, "Hello** **")
        XCTAssertEqual(boldInsert.cursorOffset, 7)

        let boldWrap = EditorTextTools.applyMarkdown(style: .bold, to: "Hello world", selectedRange: NSRange(location: 6, length: 5))
        XCTAssertEqual(boldWrap.text, "Hello **world**")
        XCTAssertEqual(boldWrap.cursorOffset, 15)

        let italicInsert = EditorTextTools.applyMarkdown(style: .italic, to: "abc", selectedRange: NSRange(location: 3, length: 0))
        XCTAssertEqual(italicInsert.text, "abc* *")
        XCTAssertEqual(italicInsert.cursorOffset, 4)

        XCTAssertEqual(EditorTextTools.wordCount(in: "one two   three"), 3)
        XCTAssertEqual(EditorTextTools.charCount(in: "hello"), 5)
        XCTAssertEqual(EditorTextTools.statsLabel(for: "hello world"), "11 chars | 2 words")
    }
}
