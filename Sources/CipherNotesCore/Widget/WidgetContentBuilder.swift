// SPDX-License-Identifier: AGPL-3.0-only

import Foundation

/// Upstream: `dev.cipher.notes.widget.NotesWidget` pure data snapshot logic.
public struct WidgetNoteSnapshot: Equatable, Sendable {
    public let id: String
    public let title: String
    public let displayText: String
    public let encrypted: Bool

    public init(id: String, title: String, displayText: String, encrypted: Bool) {
        self.id = id
        self.title = title
        self.displayText = displayText
        self.encrypted = encrypted
    }
}

public enum WidgetContentBuilder {
    public static let maxWidgetNotes = 4

    public static func buildSnapshots(
        allNotes: [Note],
        selectedNoteIds: Set<String>,
        isContentVisible: Bool
    ) -> [WidgetNoteSnapshot] {
        let orderedSelected: [Note] = allNotes.filter { selectedNoteIds.contains($0.id) }
        return orderedSelected.prefix(maxWidgetNotes).map { note in
            let displayText: String
            if note.encrypted {
                displayText = "Encrypted note"
            } else if isContentVisible {
                displayText = note.content.isEmpty ? "No text content" : note.content
            } else {
                displayText = "••• Hidden •••"
            }
            return WidgetNoteSnapshot(
                id: note.id,
                title: note.title.isEmpty ? "Untitled" : note.title,
                displayText: displayText,
                encrypted: note.encrypted
            )
        }
    }
}
