// SPDX-License-Identifier: AGPL-3.0-only

import Foundation

/// Upstream: `NoteEditorViewModel.sanitizeSharedText` + upcoming note text helpers.
public enum SharedTextSanitizer {
    public static func sanitize(_ text: String) -> String {
        var raw = text

        if let range = raw.range(of: "#:~:text=.*", options: .regularExpression) {
            raw.removeSubrange(range)
        }

        let httpUrlRegex = try? NSRegularExpression(pattern: "https?://[^\\s]+", options: [])
        let nsRaw = raw as NSString
        let fullRange = NSRange(location: 0, length: nsRaw.length)
        let urlMatch = httpUrlRegex?.firstMatch(in: raw, options: [], range: fullRange)
        let extractedUrl: String? = urlMatch.map { nsRaw.substring(with: $0.range) }

        var cleanText: String
        if let extractedUrl {
            cleanText = raw.replacingOccurrences(of: extractedUrl, with: "")
        } else {
            cleanText = raw
        }

        cleanText = cleanText
            .replacingOccurrences(of: "\\[\\d+\\]", with: "", options: .regularExpression)
            .replacingOccurrences(of: "[ \\t]+", with: " ", options: .regularExpression)
            .replacingOccurrences(of: " +([.,!?:;])", with: "$1", options: .regularExpression)
            .replacingOccurrences(of: ",.", with: ".")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if cleanText.hasPrefix("\"") {
            cleanText.removeFirst()
        }
        if cleanText.hasSuffix("\"") {
            cleanText.removeLast()
        }
        cleanText = cleanText.trimmingCharacters(in: .whitespacesAndNewlines)

        if let extractedUrl, !extractedUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if !cleanText.isEmpty {
                return "\(cleanText)\n\nSource: \(extractedUrl)"
            } else {
                return extractedUrl
            }
        }
        return cleanText
    }
}

/// Upstream: `EditorScreen` markdown / URL toolbar insertion logic and word/char counters.
public enum EditorTextTools {
    public enum MarkdownStyle: String, CaseIterable, Sendable {
        case heading = "# "
        case bold = "**"
        case italic = "*"
    }

    public static func applyMarkdown(
        style: MarkdownStyle,
        to text: String,
        selectedRange: NSRange
    ) -> (text: String, cursorOffset: Int) {
        let nsText = text as NSString
        let clamped = max(0, min(selectedRange.location, nsText.length))
        let symbol = style.rawValue

        let toInsert: String
        let cursorShift: Int
        switch style {
        case .heading:
            if clamped == 0 {
                toInsert = "# "
            } else {
                let precedingChar = nsText.substring(with: NSRange(location: clamped - 1, length: 1))
                toInsert = precedingChar == "\n" ? "# " : "\n# "
            }
            cursorShift = 2
        case .bold:
            if selectedRange.length > 0 {
                let selected = nsText.substring(with: selectedRange)
                let replacement = "**\(selected)**"
                let mutable = NSMutableString(string: text)
                mutable.replaceCharacters(in: selectedRange, with: replacement)
                return (mutable as String, selectedRange.location + selectedRange.length + 4)
            }
            toInsert = "** **"
            cursorShift = 2
        case .italic:
            if selectedRange.length > 0 {
                let selected = nsText.substring(with: selectedRange)
                let replacement = "*\(selected)*"
                let mutable = NSMutableString(string: text)
                mutable.replaceCharacters(in: selectedRange, with: replacement)
                return (mutable as String, selectedRange.location + selectedRange.length + 2)
            }
            toInsert = "* *"
            cursorShift = 1
        }

        let mutable = NSMutableString(string: text)
        mutable.insert(toInsert, at: clamped)
        return (mutable as String, clamped + cursorShift)
    }

    public static func wordCount(in text: String) -> Int {
        text.split(whereSeparator: { $0.isWhitespace }).count
    }

    public static func charCount(in text: String) -> Int {
        text.count
    }

    public static func statsLabel(for text: String) -> String {
        "\(charCount(in: text)) chars | \(wordCount(in: text)) words"
    }
}

/// Upstream: `dev.cipher.notes.ui.screens.NoteEditorViewModel`
@MainActor
public final class NoteEditorViewModel: ObservableObject {
    public struct EditorUiState: Equatable, Sendable {
        public var note: Note?
        public var title: String
        public var content: String
        public var items: [TodoItem]
        public var encrypted: Bool
        public var isLocked: Bool
        public var hasBiometric: Bool
        public var isLoading: Bool
        public var error: String?

        public init(
            note: Note? = nil,
            title: String = "",
            content: String = "",
            items: [TodoItem] = [],
            encrypted: Bool = false,
            isLocked: Bool = false,
            hasBiometric: Bool = false,
            isLoading: Bool = false,
            error: String? = nil
        ) {
            self.note = note
            self.title = title
            self.content = content
            self.items = items
            self.encrypted = encrypted
            self.isLocked = isLocked
            self.hasBiometric = hasBiometric
            self.isLoading = isLoading
            self.error = error
        }
    }

    @Published public private(set) var uiState = EditorUiState()

    private let repo: NoteRepository
    private let crypto: CryptoManager
    private let noteId: String
    private let sharedText: String?
    private var currentUserPassword: String?
    private var sharedTextProcessed = false

    public init(
        noteId: String,
        sharedText: String? = nil,
        repo: NoteRepository,
        crypto: CryptoManager
    ) {
        self.noteId = noteId
        self.sharedText = sharedText
        self.repo = repo
        self.crypto = crypto
    }

    public func loadNote() async {
        uiState.isLoading = true
        defer { uiState.isLoading = false }

        guard let note = try? await repo.getNoteById(noteId) else {
            uiState.error = "Note not found"
            return
        }

        let incomingSharedText: String? = {
            guard let sharedText, shouldProcessSharedText(sharedText) else { return nil }
            let decoded = sharedText.removingPercentEncoding ?? sharedText
            return SharedTextSanitizer.sanitize(decoded)
        }()

        let finalContentText = incomingSharedText ?? note.content
        let items = note.type == .todo ? JsonUtils.jsonToTodoItems(note.itemsJson) : []
        let hasBiometric = crypto.hasBiometricPassword(noteId: note.id)

        uiState = EditorUiState(
            note: note,
            title: note.title,
            content: finalContentText,
            items: items,
            encrypted: note.encrypted,
            isLocked: note.encrypted,
            hasBiometric: hasBiometric,
            isLoading: false,
            error: nil
        )

        if incomingSharedText != nil {
            markSharedTextAsProcessed()
            await save()
        }
    }

    public func shouldProcessSharedText(_ text: String?) -> Bool {
        guard text != nil else { return false }
        return !sharedTextProcessed
    }

    public func markSharedTextAsProcessed() {
        sharedTextProcessed = true
    }

    public func setTitle(_ title: String) {
        uiState.title = title
        Task { await save() }
    }

    public func setContent(_ content: String) {
        uiState.content = content
        Task { await save() }
    }

    public func applyMarkdownStyle(_ style: EditorTextTools.MarkdownStyle, selectedRange: NSRange) -> NSRange {
        let result = EditorTextTools.applyMarkdown(style: style, to: uiState.content, selectedRange: selectedRange)
        uiState.content = result.text
        Task { await save() }
        return NSRange(location: result.cursorOffset, length: 0)
    }

    public func addTodoItem(text: String = "") {
        uiState.items.append(JsonUtils.newTodoItem(text: text))
        Task { await save() }
    }

    public func updateTodoItem(id: String, text: String? = nil, done: Bool? = nil) {
        guard let idx = uiState.items.firstIndex(where: { $0.id == id }) else { return }
        var item = uiState.items[idx]
        if let text { item.text = text }
        if let done { item.done = done }
        uiState.items[idx] = item
        Task { await save() }
    }

    public func deleteTodoItem(id: String) {
        uiState.items.removeAll { $0.id == id }
        Task { await save() }
    }

    public func save() async {
        let state = uiState
        if state.isLocked {
            return
        }

        guard let existingNote = state.note else {
            return
        }

        do {
            let updatedCiphertext: String?
            if state.encrypted, let password = currentUserPassword {
                let payload = buildEncryptedPayload(note: existingNote, state: state)
                updatedCiphertext = try crypto.encrypt(plaintext: payload, password: password)
            } else {
                updatedCiphertext = existingNote.ciphertext
            }

            let updated = Note(
                id: existingNote.id,
                type: existingNote.type,
                title: state.title.trimmingCharacters(in: .whitespacesAndNewlines),
                content: (!state.encrypted && existingNote.type == .text) ? state.content : "",
                itemsJson: (!state.encrypted && existingNote.type == .todo) ? JsonUtils.todoItemsToJson(state.items) : "[]",
                encrypted: state.encrypted,
                ciphertext: updatedCiphertext,
                tags: existingNote.tags,
                createdAt: existingNote.createdAt,
                modifiedAt: existingNote.modifiedAt
            )

            let saved = try await repo.saveNote(updated)
            uiState.note = saved
            uiState.error = nil
        } catch {
            uiState.error = "Save failed: \(error.localizedDescription)"
        }
    }

    public func performEncrypt(password: String, enableBiometric: Bool = false) async {
        guard let note = uiState.note else { return }
        do {
            let payload = buildEncryptedPayload(note: note, state: uiState)
            let cipher = try crypto.encrypt(plaintext: payload, password: password)
            currentUserPassword = password

            if enableBiometric {
                crypto.savePasswordForBiometric(noteId: note.id, password: password)
            } else {
                crypto.removeBiometricPassword(noteId: note.id)
            }

            let encryptedNote = Note(
                id: note.id,
                type: note.type,
                title: note.title,
                content: "",
                itemsJson: "[]",
                encrypted: true,
                ciphertext: cipher,
                tags: note.tags,
                createdAt: note.createdAt,
                modifiedAt: note.modifiedAt
            )
            let saved = try await repo.saveNote(encryptedNote)

            uiState.note = saved
            uiState.encrypted = true
            uiState.isLocked = true
            uiState.hasBiometric = enableBiometric
            uiState.error = nil
        } catch {
            uiState.error = "Encryption failed"
        }
    }

    public func unlock(password: String) async {
        guard let note = uiState.note, let ciphertext = note.ciphertext else { return }
        do {
            let decryptedJson = try crypto.decrypt(cipherB64: ciphertext, password: password)
            guard let data = decryptedJson.data(using: .utf8),
                  let payload = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                uiState.error = "Wrong password"
                uiState.isLocked = true
                return
            }

            currentUserPassword = password

            if uiState.hasBiometric || crypto.hasBiometricPassword(noteId: note.id) {
                crypto.savePasswordForBiometric(noteId: note.id, password: password)
            }

            let decryptedTitle = (payload["title"] as? String) ?? note.title
            let decryptedContent = (payload["content"] as? String) ?? ""
            let decryptedItems: [TodoItem] = {
                guard note.type == .todo else { return [] }
                let itemsStr = (payload["items"] as? String) ?? "[]"
                return JsonUtils.jsonToTodoItems(itemsStr)
            }()

            uiState.title = decryptedTitle
            uiState.content = decryptedContent
            uiState.items = decryptedItems
            uiState.isLocked = false
            uiState.hasBiometric = crypto.hasBiometricPassword(noteId: note.id)
            uiState.error = nil
        } catch {
            uiState.error = "Wrong password"
            uiState.isLocked = true
        }
    }

    public func unlockWithBiometric() async {
        guard let note = uiState.note else { return }
        if let savedPassword = crypto.getPasswordFromBiometric(noteId: note.id) {
            await unlock(password: savedPassword)
        } else {
            uiState.error = "Biometric data missing or invalid"
        }
    }

    public func exportText() -> (title: String, body: String)? {
        let state = uiState
        guard !state.isLocked else {
            return nil
        }
        if state.note?.type == .todo {
            let lines = state.items.map { "\($0.done ? "[x]" : "[ ]") \($0.text)" }.joined(separator: "\n")
            return (state.title, "Title: \(state.title)\n\n\(lines)")
        }
        return (state.title, "Title: \(state.title)\n\n\(state.content)")
    }

    public func delete() async {
        guard let note = uiState.note else { return }
        crypto.removeBiometricPassword(noteId: note.id)
        try? await repo.deleteNote(id: note.id)
        currentUserPassword = nil
        uiState.note = nil
    }

    private func buildEncryptedPayload(note: Note, state: EditorUiState) -> String {
        var dict: [String: Any] = ["title": state.title]
        if note.type == .todo {
            dict["items"] = JsonUtils.todoItemsToJson(state.items)
        } else {
            dict["content"] = state.content
        }
        guard let data = try? JSONSerialization.data(withJSONObject: dict, options: [.sortedKeys]),
              let json = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return json
    }
}
