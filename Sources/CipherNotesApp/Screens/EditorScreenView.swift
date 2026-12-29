// SPDX-License-Identifier: AGPL-3.0-only

import SwiftUI
import UIKit
import CipherNotesCore

/// Upstream: `dev.cipher.notes.ui.screens.EditorScreen`
public struct EditorScreenView: View {
    @ObservedObject public var viewModel: NoteEditorViewModel
    public let onBack: () -> Void
    public let onOpenSettings: () -> Void

    @State private var showEncryptDialog = false
    @State private var showDeleteConfirm = false
    @State private var showShareSheet = false
    @State private var exportItems: [Any] = []
    @State private var exportSubject = ""
    @State private var unlockPassword = ""
    @State private var isPreviewMode = false
    @State private var contentSelection = NSRange(location: 0, length: 0)

    public init(
        viewModel: NoteEditorViewModel,
        onBack: @escaping () -> Void,
        onOpenSettings: @escaping () -> Void
    ) {
        self.viewModel = viewModel
        self.onBack = onBack
        self.onOpenSettings = onOpenSettings
    }

    public var body: some View {
        ZStack {
            CipherColors.voidBg.ignoresSafeArea()

            if viewModel.uiState.isLocked {
                lockedContent
            } else if isPreviewMode {
                previewContent
            } else {
                editContent
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    if !viewModel.uiState.isLocked {
                        Task { await viewModel.save() }
                    }
                    onBack()
                } label: {
                    Image(systemName: "chevron.left")
                        .foregroundColor(CipherColors.heading)
                }
                .accessibilityLabel("Back")
                .accessibilityIdentifier("editor_back_button")
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                if !viewModel.uiState.isLocked {
                    Button {
                        isPreviewMode.toggle()
                    } label: {
                        Image(systemName: isPreviewMode ? "pencil" : "eye")
                            .foregroundColor(CipherColors.heading)
                    }
                    .accessibilityLabel("Toggle Preview")
                    .accessibilityIdentifier("editor_preview_button")

                    Button {
                        triggerExport()
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                            .foregroundColor(CipherColors.heading)
                    }
                    .accessibilityLabel("Export")
                    .accessibilityIdentifier("editor_export_button")

                    Button {
                        showEncryptDialog = true
                    } label: {
                        Image(systemName: "lock")
                            .foregroundColor(CipherColors.accent)
                    }
                    .accessibilityLabel("Encrypt")
                    .accessibilityIdentifier("editor_encrypt_button")
                }

                Button {
                    showDeleteConfirm = true
                } label: {
                    Image(systemName: "trash")
                        .foregroundColor(CipherColors.danger)
                }
                .accessibilityLabel("Delete")
                .accessibilityIdentifier("editor_delete_button")

                Button {
                    onOpenSettings()
                } label: {
                    Image(systemName: "gearshape")
                        .foregroundColor(CipherColors.heading)
                }
                .accessibilityLabel("Settings")
                .accessibilityIdentifier("editor_settings_button")
            }
        }
        .toolbarBackground(CipherColors.voidBg, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .sheet(isPresented: $showEncryptDialog) {
            EncryptDialogView { password, enableBiometric in
                Task {
                    await viewModel.performEncrypt(password: password, enableBiometric: enableBiometric)
                }
            }
        }
        .sheet(isPresented: $showShareSheet) {
            ShareSheetView(activityItems: exportItems)
        }
        .alert("Delete note?", isPresented: $showDeleteConfirm) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                Task {
                    await viewModel.delete()
                    onBack()
                }
            }
            .accessibilityIdentifier("editor_confirm_delete_button")
        } message: {
            Text("This action is permanent and cannot be undone.")
        }
    }

    private var lockedContent: some View {
        VStack(spacing: 20) {
            ZStack {
                Circle()
                    .fill(CipherColors.accent.opacity(0.12))
                    .frame(width: 100, height: 100)
                Image(systemName: "lock.fill")
                    .font(.system(size: 42))
                    .foregroundColor(CipherColors.accent)
            }
            .padding(.bottom, 4)

            Text("Note Encrypted")
                .font(.title2.weight(.bold))
                .foregroundColor(CipherColors.heading)
                .accessibilityIdentifier("locked_note_title")

            Text("Enter password to decrypt")
                .font(.subheadline)
                .foregroundColor(CipherColors.subtle)

            HStack {
                SecureField("Password", text: $unlockPassword)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .foregroundColor(CipherColors.heading)
                    .accessibilityIdentifier("unlock_password_field")
            }
            .padding(14)
            .background(CipherColors.raisedBg)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(CipherColors.borderColor, lineWidth: 1)
            )

            if let error = viewModel.uiState.error {
                Text(error)
                    .font(.caption)
                    .foregroundColor(CipherColors.danger)
                    .accessibilityIdentifier("unlock_error_label")
            }

            Button {
                let password = unlockPassword
                unlockPassword = ""
                Task {
                    await viewModel.unlock(password: password)
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "lock.open")
                    Text("Unlock").font(.headline)
                }
                .foregroundColor(CipherColors.voidBg)
                .frame(maxWidth: .infinity)
                .frame(height: 54)
                .background(CipherColors.accent)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .accessibilityIdentifier("unlock_note_button")
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var previewContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(viewModel.uiState.title.isEmpty ? "No Title" : viewModel.uiState.title)
                    .font(.title2.weight(.bold))
                    .foregroundColor(CipherColors.heading)

                if viewModel.uiState.content.isEmpty {
                    Text("Start writing…")
                        .foregroundColor(CipherColors.subtle.opacity(0.5))
                } else {
                    Text(MarkdownRenderer.render(viewModel.uiState.content))
                        .textSelection(.enabled)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
        }
        .accessibilityIdentifier("editor_preview_scroll")
    }

    private var editContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                TextField("Title…", text: Binding(
                    get: { viewModel.uiState.title },
                    set: { viewModel.setTitle($0) }
                ))
                .font(.title2.weight(.bold))
                .foregroundColor(CipherColors.heading)
                .accessibilityIdentifier("editor_title_field")

                metadataRow

                Divider()
                    .background(CipherColors.borderColor.opacity(0.4))

                markdownToolbar

                ZStack(alignment: .topLeading) {
                    if viewModel.uiState.content.isEmpty {
                        Text("Start writing…")
                            .font(.body)
                            .foregroundColor(CipherColors.subtle.opacity(0.6))
                            .padding(.top, 8)
                            .padding(.leading, 4)
                    }

                    TextEditor(text: Binding(
                        get: { viewModel.uiState.content },
                        set: { viewModel.setContent($0) }
                    ))
                    .scrollContentBackground(.hidden)
                    .background(Color.clear)
                    .foregroundColor(CipherColors.body)
                    .font(.body)
                    .frame(minHeight: 300)
                    .accessibilityIdentifier("editor_content_field")
                }
            }
            .padding(16)
        }
    }

    private var metadataRow: some View {
        HStack(spacing: 8) {
            if let note = viewModel.uiState.note {
                Text(DateUtils.formatRelative(timeMillis: note.modifiedAt))
                    .font(.caption2)
                    .foregroundColor(CipherColors.subtle)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(CipherColors.raisedBg)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            if !viewModel.uiState.content.isEmpty {
                Text(EditorTextTools.statsLabel(for: viewModel.uiState.content))
                    .font(.caption2)
                    .foregroundColor(CipherColors.subtle)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(CipherColors.raisedBg)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .accessibilityIdentifier("editor_stats_label")
            }

            Spacer()
        }
    }

    private var markdownToolbar: some View {
        HStack(spacing: 10) {
            markdownButton(symbol: "textformat.size", label: "Heading", identifier: "md_heading_button") {
                Task {
                    await viewModel.save()
                }
                applyMarkdown(.heading)
            }
            markdownButton(symbol: "bold", label: "Bold", identifier: "md_bold_button") {
                applyMarkdown(.bold)
            }
            markdownButton(symbol: "italic", label: "Italic", identifier: "md_italic_button") {
                applyMarkdown(.italic)
            }
            Spacer()
        }
    }

    private func markdownButton(symbol: String, label: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(CipherColors.accent)
                .frame(width: 38, height: 38)
                .background(CipherColors.raisedBg)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }

    private func applyMarkdown(_ style: EditorTextTools.MarkdownStyle) {
        let current = viewModel.uiState.content
        let nsLength = (current as NSString).length
        let safeRange = NSRange(
            location: min(contentSelection.location, nsLength),
            length: min(contentSelection.length, max(0, nsLength - min(contentSelection.location, nsLength)))
        )
        _ = viewModel.applyMarkdownStyle(style, selectedRange: safeRange)
    }

    private func triggerExport() {
        guard let payload = viewModel.exportText() else {
            // Locked note cannot be exported
            return
        }
        exportSubject = payload.title
        exportItems = [payload.body]
        showShareSheet = true
    }
}

/// UIKit activity sheet wrapper for sharing exported plaintext notes.
public struct ShareSheetView: UIViewControllerRepresentable {
    public let activityItems: [Any]

    public init(activityItems: [Any]) {
        self.activityItems = activityItems
    }

    public func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
    }

    public func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
