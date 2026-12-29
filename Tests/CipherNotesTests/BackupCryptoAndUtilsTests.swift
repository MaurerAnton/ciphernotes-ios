// SPDX-License-Identifier: AGPL-3.0-only

import XCTest
@testable import CipherNotesCore

final class BackupCryptoAndUtilsTests: XCTestCase {
    private var keychain: InMemoryKeychainStore!
    private var crypto: CryptoManager!

    override func setUp() {
        super.setUp()
        keychain = InMemoryKeychainStore()
        crypto = CryptoManager(keychain: keychain)
    }

    func testJsonUtilsRoundTripAndFallback() {
        let items = [
            TodoItem(id: "1", text: "Buy milk", done: false),
            TodoItem(id: "2", text: "Call Alice https://example.com", done: true),
            TodoItem(id: "3", text: "Quotes \"escaped\" and commas, tested", done: false)
        ]

        let json = JsonUtils.todoItemsToJson(items)
        let decoded = JsonUtils.jsonToTodoItems(json)
        XCTAssertEqual(decoded, items)

        XCTAssertEqual(JsonUtils.jsonToTodoItems("invalid-json"), [])
        XCTAssertEqual(JsonUtils.jsonToTodoItems(""), [])
        XCTAssertEqual(JsonUtils.jsonToTodoItems("null"), [])
    }

    func testNewTodoItemDefaults() {
        let item = JsonUtils.newTodoItem(text: "Task")
        XCTAssertFalse(item.id.isEmpty)
        XCTAssertEqual(item.text, "Task")
        XCTAssertFalse(item.done)
    }

    func testBackupExportImportPlainJSONPreservesAllFields() throws {
        let notes = [
            Note(
                id: "n1",
                type: .text,
                title: "Plain Note",
                content: "Hello world",
                itemsJson: "[]",
                encrypted: false,
                ciphertext: nil,
                tags: "personal",
                createdAt: 1_700_000_000_000,
                modifiedAt: 1_700_000_500_000
            ),
            Note(
                id: "n2",
                type: .todo,
                title: "Checklist",
                content: "",
                itemsJson: JsonUtils.todoItemsToJson([
                    TodoItem(id: "t1", text: "Item A", done: true),
                    TodoItem(id: "t2", text: "Item B", done: false)
                ]),
                encrypted: false,
                ciphertext: nil,
                createdAt: 1_700_000_100_000,
                modifiedAt: 1_700_000_600_000
            ),
            Note(
                id: "n3",
                type: .text,
                title: "Locked",
                content: "",
                itemsJson: "[]",
                encrypted: true,
                ciphertext: "dummy-base64-ciphertext",
                createdAt: 1_700_000_200_000,
                modifiedAt: 1_700_000_700_000
            )
        ]

        let exported = try BackupCrypto.exportBackupData(notes: notes, password: nil, cryptoManager: crypto)
        XCTAssertFalse(BackupCrypto.isCipherFile(exported))

        let imported = try BackupCrypto.importBackupData(data: exported, password: nil, cryptoManager: crypto)
        XCTAssertEqual(imported.count, 3)

        let byId = Dictionary(uniqueKeysWithValues: imported.map { ($0.id, $0) })
        XCTAssertEqual(byId["n1"]?.title, "Plain Note")
        XCTAssertEqual(byId["n1"]?.content, "Hello world")
        XCTAssertEqual(byId["n1"]?.createdAt, 1_700_000_000_000)
        XCTAssertEqual(byId["n1"]?.modifiedAt, 1_700_000_500_000)

        let todo = try XCTUnwrap(byId["n2"])
        XCTAssertEqual(todo.type, .todo)
        XCTAssertEqual(todo.items.count, 2)
        XCTAssertEqual(todo.items.first?.text, "Item A")
        XCTAssertTrue(todo.items.first?.done == true)

        let locked = try XCTUnwrap(byId["n3"])
        XCTAssertTrue(locked.encrypted)
        XCTAssertEqual(locked.ciphertext, "dummy-base64-ciphertext")
    }

    func testBackupEncryptedCipherBinaryFormatAndRoundTrip() throws {
        let password = "BackupSecret#99"
        let notes = [
            Note(id: "a1", type: .text, title: "Confidential", content: "Sensitive data")
        ]

        let exported = try BackupCrypto.exportBackupData(notes: notes, password: password, cryptoManager: crypto)
        XCTAssertTrue(BackupCrypto.isCipherFile(exported))

        // Header magic "CIPHER_N" (8 bytes) + salt(16) + iv(12) + ciphertext + tag(16)
        XCTAssertGreaterThan(exported.count, 8 + 16 + 12 + 16)
        XCTAssertEqual(exported.prefix(8), Data("CIPHER_N".utf8))

        // Missing password throws passwordRequired
        XCTAssertThrowsError(try BackupCrypto.importBackupData(data: exported, password: nil, cryptoManager: crypto)) { error in
            XCTAssertEqual(error as? BackupError, .passwordRequired)
        }
        XCTAssertThrowsError(try BackupCrypto.importBackupData(data: exported, password: "", cryptoManager: crypto)) { error in
            XCTAssertEqual(error as? BackupError, .passwordRequired)
        }

        // Wrong password throws incorrectPasswordOrCorrupted
        XCTAssertThrowsError(try BackupCrypto.importBackupData(data: exported, password: "wrong", cryptoManager: crypto)) { error in
            XCTAssertEqual(error as? BackupError, .incorrectPasswordOrCorrupted)
        }

        // Correct password restores notes
        let imported = try BackupCrypto.importBackupData(data: exported, password: password, cryptoManager: crypto)
        XCTAssertEqual(imported.count, 1)
        XCTAssertEqual(imported.first?.id, "a1")
        XCTAssertEqual(imported.first?.title, "Confidential")
        XCTAssertEqual(imported.first?.content, "Sensitive data")
    }

    func testBackupInvalidJsonThrows() {
        let invalid = Data("not json at all".utf8)
        XCTAssertThrowsError(try BackupCrypto.importBackupData(data: invalid, password: nil, cryptoManager: crypto)) { error in
            XCTAssertEqual(error as? BackupError, .invalidJsonFormat)
        }
    }

    func testDateUtilsFormatting() {
        let now: Int64 = 1_710_000_000_000
        XCTAssertEqual(DateUtils.formatRelative(timeMillis: now - 10_000, nowMillis: now), "Just now")
        XCTAssertEqual(DateUtils.formatRelative(timeMillis: now + 5_000, nowMillis: now), "Just now")

        let twoHoursAgo = now - 2 * 3600 * 1000
        let rel = DateUtils.formatRelative(timeMillis: twoHoursAgo, nowMillis: now)
        XCTAssertTrue(rel.contains("hour") || rel.contains("2"), "Expected relative hours string, got: \(rel)")

        let full = DateUtils.formatFull(timeMillis: 0)
        XCTAssertFalse(full.isEmpty)
        XCTAssertTrue(full.contains("Jan"))
    }

    func testWidgetContentBuilderRules() {
        let notes = [
            Note(id: "1", title: "First", content: "Visible body", encrypted: false),
            Note(id: "2", title: "Second", content: "Secret", encrypted: true),
            Note(id: "3", title: "", content: "", encrypted: false),
            Note(id: "4", title: "Fourth", content: "Body 4", encrypted: false),
            Note(id: "5", title: "Fifth", content: "Body 5", encrypted: false)
        ]

        let hidden = WidgetContentBuilder.buildSnapshots(
            allNotes: notes,
            selectedNoteIds: ["1", "2", "3", "4", "5"],
            isContentVisible: false
        )
        XCTAssertEqual(hidden.count, 4)
        XCTAssertEqual(hidden[0].displayText, "••• Hidden •••")
        XCTAssertEqual(hidden[1].displayText, "Encrypted note")
        XCTAssertEqual(hidden[2].title, "Untitled")
        XCTAssertEqual(hidden[2].displayText, "••• Hidden •••")

        let visible = WidgetContentBuilder.buildSnapshots(
            allNotes: notes,
            selectedNoteIds: ["1", "3"],
            isContentVisible: true
        )
        XCTAssertEqual(visible.count, 2)
        XCTAssertEqual(visible[0].displayText, "Visible body")
        XCTAssertEqual(visible[1].displayText, "No text content")
    }
}
