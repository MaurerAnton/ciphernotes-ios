// SPDX-License-Identifier: AGPL-3.0-only

import Foundation

/// Upstream: `dev.cipher.notes.utils.JsonUtils`
public enum JsonUtils {
    public static func todoItemsToJson(_ items: [TodoItem]) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(items),
              let string = String(data: data, encoding: .utf8) else {
            return "[]"
        }
        return string
    }

    public static func jsonToTodoItems(_ json: String) -> [TodoItem] {
        guard let data = json.data(using: .utf8), !data.isEmpty else {
            return []
        }
        guard let items = try? JSONDecoder().decode([TodoItem].self, from: data) else {
            return []
        }
        return items
    }

    public static func newTodoItem(text: String = "") -> TodoItem {
        TodoItem(id: UUID().uuidString, text: text, done: false)
    }
}
