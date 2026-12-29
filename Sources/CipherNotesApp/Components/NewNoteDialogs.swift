// SPDX-License-Identifier: AGPL-3.0-only

import SwiftUI
import CipherNotesCore

/// Upstream: `dev.cipher.notes.ui.components.NewNoteDialog` & `ListScreen.CreateNoteBottomSheet`
public struct CreateNoteSheetView: View {
    @Environment(\.dismiss) private var dismiss
    public let onCreateNote: (NoteType) -> Void

    public init(onCreateNote: @escaping (NoteType) -> Void) {
        self.onCreateNote = onCreateNote
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Capsule()
                .fill(CipherColors.borderHi)
                .frame(width: 40, height: 5)
                .frame(maxWidth: .infinity)
                .padding(.top, 10)

            Text("Create New")
                .font(.title2.weight(.semibold))
                .foregroundColor(CipherColors.heading)
                .padding(.horizontal, 20)
                .accessibilityIdentifier("create_note_title")

            VStack(spacing: 12) {
                createOptionRow(
                    type: .text,
                    icon: "doc.text",
                    identifier: "create_text_note_button"
                )
                createOptionRow(
                    type: .todo,
                    icon: "checkmark.square",
                    identifier: "create_checklist_button"
                )
            }
            .padding(.horizontal, 20)

            Button("Cancel") {
                dismiss()
            }
            .font(.subheadline.weight(.medium))
            .foregroundColor(CipherColors.subtle)
            .frame(maxWidth: .infinity)
            .padding(.top, 4)
            .accessibilityIdentifier("create_note_cancel_button")

            Spacer(minLength: 20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(CipherColors.surfaceBg.ignoresSafeArea())
    }

    private func createOptionRow(type: NoteType, icon: String, identifier: String) -> some View {
        Button {
            dismiss()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                onCreateNote(type)
            }
        } label: {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundColor(CipherColors.accent)
                    .frame(width: 32)

                VStack(alignment: .leading, spacing: 3) {
                    Text(type.displayName)
                        .font(.headline)
                        .foregroundColor(CipherColors.heading)
                    Text(type.supportingDescription)
                        .font(.subheadline)
                        .foregroundColor(CipherColors.subtle)
                }

                Spacer()
            }
            .padding(16)
            .background(CipherColors.raisedBg.opacity(0.75))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }
}
