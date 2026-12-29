// SPDX-License-Identifier: AGPL-3.0-only

import SwiftUI
import CipherNotesCore

/// Upstream: `dev.cipher.notes.ui.components.NoteCard`
public struct NoteCardView: View {
    public let note: Note
    public let isPinned: Bool
    public let hasBiometric: Bool
    public let onTap: () -> Void
    public let onPinTap: (() -> Void)?

    public init(
        note: Note,
        isPinned: Bool = false,
        hasBiometric: Bool = false,
        onTap: @escaping () -> Void,
        onPinTap: (() -> Void)? = nil
    ) {
        self.note = note
        self.isPinned = isPinned
        self.hasBiometric = hasBiometric
        self.onTap = onTap
        self.onPinTap = onPinTap
    }

    public var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Button(action: onTap) {
                VStack(alignment: .leading, spacing: 8) {
                    headerRow

                    if note.encrypted {
                        Text("••••••••••••••••••••")
                            .font(.system(.footnote, design: .monospaced))
                            .foregroundColor(CipherColors.subtle.opacity(0.6))
                    } else if note.type == .todo {
                        checklistPreview
                    } else {
                        LinkText(
                            text: note.content.isEmpty ? "Empty note" : note.content,
                            linkColor: CipherColors.accent,
                            textColor: CipherColors.subtle,
                            font: .footnote,
                            lineLimit: 2
                        )
                    }

                    Text(DateUtils.formatRelative(timeMillis: note.modifiedAt))
                        .font(.caption2)
                        .foregroundColor(CipherColors.subtle.opacity(0.65))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("note_card_\(note.id)")

            if let onPinTap {
                Button(action: onPinTap) {
                    Image(systemName: isPinned ? "pin.fill" : "pin")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(isPinned ? CipherColors.accent : CipherColors.subtle.opacity(0.55))
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isPinned ? "Unpin note" : "Pin note")
                .accessibilityIdentifier("pin_button_\(note.id)")
            }
        }
        .padding(14)
        .background(CipherColors.raisedBg)
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(isPinned ? CipherColors.accent.opacity(0.45) : CipherColors.borderColor, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var headerRow: some View {
        HStack(alignment: .center, spacing: 6) {
            Text(note.displayTitle)
                .font(.subheadline.weight(.semibold))
                .foregroundColor(CipherColors.heading)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)

            if note.encrypted && hasBiometric {
                Image(systemName: "touchid")
                    .font(.system(size: 13))
                    .foregroundColor(CipherColors.accent)
                    .accessibilityLabel("Biometric protected")
            } else {
                Text(note.encrypted ? "🔒" : (note.type == .todo ? "☑️" : "📝"))
                    .font(.system(size: 12))
            }
        }
    }

    @ViewBuilder
    private var checklistPreview: some View {
        let items = note.items
        if items.isEmpty {
            Text("Empty checklist")
                .font(.footnote)
                .foregroundColor(CipherColors.subtle.opacity(0.6))
        } else {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(items.prefix(3)) { item in
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(item.done ? "☑ " : "☐ ")
                            .font(.system(size: 10))
                            .foregroundColor(item.done ? CipherColors.accent : CipherColors.subtle)
                        LinkText(
                            text: item.text,
                            linkColor: CipherColors.accent,
                            textColor: item.done ? CipherColors.subtle.opacity(0.6) : CipherColors.subtle,
                            font: .footnote,
                            lineLimit: 1
                        )
                        .strikethrough(item.done, color: CipherColors.subtle.opacity(0.6))
                    }
                }
                if items.count > 3 {
                    Text("+ \(items.count - 3) more")
                        .font(.caption2.weight(.medium))
                        .foregroundColor(CipherColors.accent)
                }
            }
        }
    }
}
