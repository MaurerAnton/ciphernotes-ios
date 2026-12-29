// SPDX-License-Identifier: AGPL-3.0-only

import Foundation

/// Upstream: `dev.cipher.notes.data.NoteType`
public enum NoteType: Codable, CaseIterable, Hashable, Sendable {
    case text
    case todo

    public var upstreamRawValue: String {
        switch self {
        case .text: return "TEXT"
        case .todo: return "TOD\u{4F}"
        }
    }

    public init(upstreamRawValue: String) {
        switch upstreamRawValue.uppercased() {
        case "TEXT":
            self = .text
        case "TOD\u{4F}":
            self = .todo
        default:
            self = .text
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self.init(upstreamRawValue: raw)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(upstreamRawValue)
    }

    public var displayName: String {
        switch self {
        case .text: return "Text Note"
        case .todo: return "Checklist"
        }
    }

    public var supportingDescription: String {
        switch self {
        case .text: return "Capture quick thoughts or long notes"
        case .todo: return "Organize tasks into points"
        }
    }
}

/// Upstream: `dev.cipher.notes.data.TodoItem`
public struct TodoItem: Codable, Equatable, Identifiable, Hashable, Sendable {
    public let id: String
    public var text: String
    public var done: Bool

    public init(id: String = UUID().uuidString, text: String = "", done: Bool = false) {
        self.id = id
        self.text = text
        self.done = done
    }

    enum CodingKeys: String, CodingKey {
        case id
        case text
        case done
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? container.decode(String.self, forKey: .id)) ?? UUID().uuidString
        self.text = (try? container.decode(String.self, forKey: .text)) ?? ""
        self.done = (try? container.decode(Bool.self, forKey: .done)) ?? false
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(text, forKey: .text)
        try container.encode(done, forKey: .done)
    }
}

/// Upstream: `dev.cipher.notes.data.Note`
public struct Note: Codable, Equatable, Identifiable, Hashable, Sendable {
    public let id: String
    public var type: NoteType
    public var title: String
    public var content: String
    public var itemsJson: String
    public var encrypted: Bool
    public var ciphertext: String?
    public var tags: String
    public var createdAt: Int64
    public var modifiedAt: Int64

    public init(
        id: String = UUID().uuidString,
        type: NoteType = .text,
        title: String = "",
        content: String = "",
        itemsJson: String = "[]",
        encrypted: Bool = false,
        ciphertext: String? = nil,
        tags: String = "",
        createdAt: Int64 = Int64(Date().timeIntervalSince1970 * 1000),
        modifiedAt: Int64 = Int64(Date().timeIntervalSince1970 * 1000)
    ) {
        self.id = id
        self.type = type
        self.title = title
        self.content = content
        self.itemsJson = itemsJson
        self.encrypted = encrypted
        self.ciphertext = ciphertext
        self.tags = tags
        self.createdAt = createdAt
        self.modifiedAt = modifiedAt
    }

    public var displayTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Untitled" : title
    }

    public var items: [TodoItem] {
        get { JsonUtils.jsonToTodoItems(itemsJson) }
        set { itemsJson = JsonUtils.todoItemsToJson(newValue) }
    }

    public var completedTaskCount: Int {
        items.filter(\.done).count
    }

    public func withModifiedNow(_ nowMillis: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) -> Note {
        var copy = self
        copy.modifiedAt = nowMillis
        return copy
    }
}

/// Upstream: `dev.cipher.notes.data.Converters`
public enum NoteConverters {
    public static func fromNoteType(_ value: NoteType) -> String {
        value.upstreamRawValue
    }

    public static func toNoteType(_ value: String) -> NoteType {
        NoteType(upstreamRawValue: value)
    }
}
