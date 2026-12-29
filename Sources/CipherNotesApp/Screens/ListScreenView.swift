// SPDX-License-Identifier: AGPL-3.0-only

import SwiftUI
import CipherNotesCore

/// Upstream: `dev.cipher.notes.ui.screens.ListScreen`
public struct ListScreenView: View {
    @ObservedObject public var viewModel: NoteListViewModel
    public let onSelectNote: (String) -> Void
    public let onOpenSettings: () -> Void

    @State private var showCreateSheet = false
    @State private var showSortMenu = false
    @State private var sharedTextProcessed = false

    public init(
        viewModel: NoteListViewModel,
        onSelectNote: @escaping (String) -> Void,
        onOpenSettings: @escaping () -> Void
    ) {
        self.viewModel = viewModel
        self.onSelectNote = onSelectNote
        self.onOpenSettings = onOpenSettings
    }

    public var body: some View {
        ZStack(alignment: .bottom) {
            CipherColors.voidBg.ignoresSafeArea()

            VStack(spacing: 0) {
                searchHeader

                if viewModel.uiState.notes.isEmpty {
                    Spacer()
                    VStack(spacing: 8) {
                        Image(systemName: "lock.doc")
                            .font(.system(size: 34))
                            .foregroundColor(CipherColors.muted)
                        Text("No notes found")
                            .font(.headline)
                            .foregroundColor(CipherColors.subtle)
                            .accessibilityIdentifier("empty_notes_label")
                    }
                    Spacer()
                } else {
                    ScrollView {
                        LazyVStack(spacing: 12) {
                            ForEach(viewModel.uiState.notes) { note in
                                NoteCardView(
                                    note: note,
                                    isPinned: viewModel.uiState.pinnedIds.contains(note.id),
                                    onTap: {
                                        onSelectNote(note.id)
                                    },
                                    onPinTap: {
                                        viewModel.togglePin(noteId: note.id)
                                    }
                                )
                                .contextMenu {
                                    Button {
                                        viewModel.togglePin(noteId: note.id)
                                    } label: {
                                        Label(
                                            viewModel.uiState.pinnedIds.contains(note.id) ? "Unpin" : "Pin",
                                            systemImage: viewModel.uiState.pinnedIds.contains(note.id) ? "pin.slash" : "pin"
                                        )
                                    }
                                    Button(role: .destructive) {
                                        Task { await viewModel.deleteNote(id: note.id) }
                                    } label: {
                                        Label("Delete", systemImage: "trash")
                                    }
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                        .padding(.bottom, 170)
                    }
                }
            }

            // Floating action button anchored above the pill filter bar (upstream `FloatingActionButton` + padding bottom 90dp)
            VStack(spacing: 16) {
                HStack {
                    Spacer()
                    Button {
                        showCreateSheet = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundColor(CipherColors.voidBg)
                            .frame(width: 56, height: 56)
                            .background(CipherColors.accent)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .shadow(color: CipherColors.accent.opacity(0.28), radius: 10, x: 0, y: 4)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("New note")
                    .accessibilityIdentifier("add_note_fab")
                }
                .padding(.horizontal, 20)

                filterPillBar
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
            }
        }
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text("CipherNotes")
                    .font(.title3.weight(.bold))
                    .foregroundColor(CipherColors.accent)
                    .accessibilityIdentifier("list_screen_title")
            }
            ToolbarItem(placement: .topBarLeading) {
                Menu {
                    ForEach(NoteListViewModel.SortOption.allCases, id: \.self) { option in
                        Button {
                            viewModel.setSortBy(option.rawValue)
                        } label: {
                            if viewModel.uiState.sortBy == option.rawValue {
                                Label(option.label, systemImage: "checkmark")
                            } else {
                                Text(option.label)
                            }
                        }
                    }
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                        .foregroundColor(CipherColors.subtle)
                }
                .accessibilityLabel("Sort notes")
                .accessibilityIdentifier("sort_menu_button")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    onOpenSettings()
                } label: {
                    Image(systemName: "gearshape")
                        .foregroundColor(CipherColors.heading)
                }
                .accessibilityLabel("Settings")
                .accessibilityIdentifier("open_settings_button")
            }
        }
        .toolbarBackground(CipherColors.voidBg, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .sheet(isPresented: $showCreateSheet) {
            CreateNoteSheetView { type in
                Task {
                    if let noteId = await viewModel.createNote(type: type) {
                        onSelectNote(noteId)
                    }
                }
            }
            .presentationDetents([.medium])
            .presentationDragIndicator(.hidden)
        }
        .task {
            await viewModel.refresh()
        }
    }

    private var searchHeader: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundColor(CipherColors.subtle)
            TextField("Search your thoughts...", text: Binding(
                get: { viewModel.uiState.searchQuery },
                set: { viewModel.setSearchQuery($0) }
            ))
            .foregroundColor(CipherColors.heading)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .accessibilityIdentifier("search_notes_field")

            if !viewModel.uiState.searchQuery.isEmpty {
                Button {
                    viewModel.setSearchQuery("")
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(CipherColors.subtle)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("clear_search_button")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(CipherColors.raisedBg.opacity(0.65))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private var filterPillBar: some View {
        HStack(spacing: 6) {
            ForEach(NoteListViewModel.FilterOption.allCases, id: \.self) { option in
                let selected = viewModel.uiState.filterBy == option.rawValue
                Button {
                    viewModel.setFilter(option.rawValue)
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: option.symbolName)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(selected ? CipherColors.accent : CipherColors.subtle)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                            .background(selected ? CipherColors.raisedBg.opacity(0.9) : Color.clear)
                            .clipShape(Capsule())

                        if selected {
                            Text(option.label)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(CipherColors.accent)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(option.label)
                .accessibilityIdentifier("filter_\(option.rawValue)")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(CipherColors.raisedBg)
        .overlay(
            Capsule().stroke(CipherColors.borderColor, lineWidth: 1)
        )
        .clipShape(Capsule())
        .shadow(color: Color.black.opacity(0.45), radius: 14, x: 0, y: 6)
    }
}
