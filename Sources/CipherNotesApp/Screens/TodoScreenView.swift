// SPDX-License-Identifier: AGPL-3.0-only

import SwiftUI
import UIKit
import CipherNotesCore

/// Upstream: `dev.cipher.notes.ui.screens.TodoScreen`
public struct TodoScreenView: View {
    @ObservedObject public var viewModel: NoteEditorViewModel
    public let onBack: () -> Void
    public let onOpenSettings: () -> Void

    @State private var showEncryptDialog = false
    @State private var showDeleteConfirm = false
    @State private var unlockPassword = ""

    public init(
        viewModel: NoteEditorViewModel,
        onBack: @escaping () -> Void,
        onOpenSettings: @escaping () -> Void
    ) {
        self.viewModel = viewModel
        self.onBack = onBack
        self.onOpenSettings = onOpenSettings
    }

    private var completedCount: Int {
        viewModel.uiState.items.filter(\.done).count
    }

    public var body: some View {
        ZStack {
            CipherColors.voidBg.ignoresSafeArea()

            if viewModel.uiState.isLocked {
                lockedContent
            } else {
                checklistContent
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
                .accessibilityIdentifier("todo_back_button")
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                if !viewModel.uiState.isLocked {
                    Button {
                        showEncryptDialog = true
                    } label: {
                        Image(systemName: "lock")
                            .foregroundColor(CipherColors.accent)
                    }
                    .accessibilityLabel("Lock Checklist")
                    .accessibilityIdentifier("todo_encrypt_button")
                }

                Button {
                    showDeleteConfirm = true
                } label: {
                    Image(systemName: "trash")
                        .foregroundColor(CipherColors.danger)
                }
                .accessibilityLabel("Delete")
                .accessibilityIdentifier("todo_delete_button")

                Button {
                    onOpenSettings()
                } label: {
                    Image(systemName: "gearshape")
                        .foregroundColor(CipherColors.heading)
                }
                .accessibilityLabel("Settings")
                .accessibilityIdentifier("todo_settings_button")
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
        .alert("Delete checklist?", isPresented: $showDeleteConfirm) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                Task {
                    await viewModel.delete()
                    onBack()
                }
            }
            .accessibilityIdentifier("todo_confirm_delete_button")
        } message: {
            Text("This action is permanent and cannot be undone.")
        }
        .onAppear {
            if !viewModel.uiState.isLocked && viewModel.uiState.items.isEmpty {
                viewModel.addTodoItem()
            }
        }
        .onChange(of: viewModel.uiState.isLocked) { locked in
            if !locked && viewModel.uiState.items.isEmpty {
                viewModel.addTodoItem()
            }
        }
    }

    private var lockedContent: some View {
        VStack(spacing: 18) {
            Image(systemName: "lock.fill")
                .font(.system(size: 52))
                .foregroundColor(CipherColors.accent)

            Text("Checklist Protected")
                .font(.title2.weight(.bold))
                .foregroundColor(CipherColors.heading)
                .accessibilityIdentifier("locked_checklist_title")

            SecureField("Enter Password", text: $unlockPassword)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .foregroundColor(CipherColors.heading)
                .padding(14)
                .background(CipherColors.raisedBg)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(CipherColors.borderColor, lineWidth: 1)
                )
                .accessibilityIdentifier("unlock_checklist_password_field")

            if let error = viewModel.uiState.error {
                Text(error)
                    .font(.caption)
                    .foregroundColor(CipherColors.danger)
                    .accessibilityIdentifier("unlock_checklist_error_label")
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
                .background(unlockPassword.isEmpty ? CipherColors.muted : CipherColors.accent)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .disabled(unlockPassword.isEmpty)
            .accessibilityIdentifier("unlock_checklist_button")
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var checklistContent: some View {
        VStack(spacing: 0) {
            TextField("Checklist title…", text: Binding(
                get: { viewModel.uiState.title },
                set: { viewModel.setTitle($0) }
            ))
            .font(.title2.weight(.bold))
            .foregroundColor(CipherColors.heading)
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .accessibilityIdentifier("todo_title_field")

            HStack(spacing: 10) {
                if let note = viewModel.uiState.note {
                    Text(DateUtils.formatRelative(timeMillis: note.modifiedAt))
                        .font(.caption2)
                        .foregroundColor(CipherColors.subtle)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(CipherColors.raisedBg)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                }

                Text("\(completedCount)/\(viewModel.uiState.items.count) tasks done")
                    .font(.caption)
                    .foregroundColor(CipherColors.subtle)
                    .accessibilityIdentifier("todo_progress_label")

                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)

            Divider()
                .background(CipherColors.borderColor.opacity(0.4))
                .padding(.horizontal, 16)

            ScrollView {
                LazyVStack(spacing: 8) {
                    ForEach(viewModel.uiState.items) { item in
                        TodoItemRowView(
                            item: item,
                            onToggle: {
                                viewModel.updateTodoItem(id: item.id, done: !item.done)
                            },
                            onTextChange: { newText in
                                viewModel.updateTodoItem(id: item.id, text: newText)
                            },
                            onDelete: {
                                viewModel.deleteTodoItem(id: item.id)
                            }
                        )
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }

            Button {
                viewModel.addTodoItem()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "plus")
                    Text("Add Item").font(.headline)
                }
                .foregroundColor(CipherColors.voidBg)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(CipherColors.accent)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .padding(16)
            .accessibilityIdentifier("todo_add_item_button")
        }
    }
}

/// Upstream: `dev.cipher.notes.ui.screens.TodoItemRow`
public struct TodoItemRowView: View {
    public let item: TodoItem
    public let onToggle: () -> Void
    public let onTextChange: (String) -> Void
    public let onDelete: () -> Void

    public init(
        item: TodoItem,
        onToggle: @escaping () -> Void,
        onTextChange: @escaping (String) -> Void,
        onDelete: @escaping () -> Void
    ) {
        self.item = item
        self.onToggle = onToggle
        self.onTextChange = onTextChange
        self.onDelete = onDelete
    }

    public var body: some View {
        HStack(spacing: 10) {
            Button(action: onToggle) {
                Image(systemName: item.done ? "checkmark.square.fill" : "square")
                    .font(.system(size: 20))
                    .foregroundColor(item.done ? CipherColors.accent : CipherColors.subtle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(item.done ? "Mark incomplete" : "Mark complete")
            .accessibilityIdentifier("todo_checkbox_\(item.id)")

            TextField("Task...", text: Binding(
                get: { item.text },
                set: { onTextChange($0) }
            ))
            .foregroundColor(item.done ? CipherColors.subtle.opacity(0.55) : CipherColors.heading)
            .strikethrough(item.done, color: CipherColors.subtle.opacity(0.55))
            .accessibilityIdentifier("todo_text_\(item.id)")

            Button(action: onDelete) {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(CipherColors.subtle)
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove")
            .accessibilityIdentifier("todo_delete_\(item.id)")
        }
        .padding(10)
        .background(CipherColors.raisedBg.opacity(0.55))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(CipherColors.borderColor, lineWidth: 1)
        )
    }
}
