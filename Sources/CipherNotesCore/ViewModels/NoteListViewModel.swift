// SPDX-License-Identifier: AGPL-3.0-only

import Foundation

/// Upstream: `dev.cipher.notes.ui.screens.NoteListViewModel`
@MainActor
public final class NoteListViewModel: ObservableObject {
    public struct ListUiState: Equatable, Sendable {
        public var notes: [Note]
        public var searchQuery: String
        public var filterBy: String
        public var sortBy: String
        public var pinnedIds: Set<String>

        public init(
            notes: [Note] = [],
            searchQuery: String = "",
            filterBy: String = "all",
            sortBy: String = "modified",
            pinnedIds: Set<String> = []
        ) {
            self.notes = notes
            self.searchQuery = searchQuery
            self.filterBy = filterBy
            self.sortBy = sortBy
            self.pinnedIds = pinnedIds
        }
    }

    public enum FilterOption: String, CaseIterable, Sendable {
        case all
        case note
        case todo
        case encrypted

        public var label: String {
            switch self {
            case .all: return "All"
            case .note: return "Notes"
            case .todo: return "To-Do"
            case .encrypted: return "Locked"
            }
        }

        public var symbolName: String {
            switch self {
            case .all: return "doc.text"
            case .note: return "square.and.pencil"
            case .todo: return "checkmark.square"
            case .encrypted: return "lock.fill"
            }
        }
    }

    public enum SortOption: String, CaseIterable, Sendable {
        case modified
        case created
        case title

        public var label: String {
            switch self {
            case .modified: return "Last Modified"
            case .created: return "Date Created"
            case .title: return "Title"
            }
        }
    }

    @Published public private(set) var uiState: ListUiState
    private let repo: NoteRepository
    private let preferences: PreferencesStoring
    private var observerToken: UUID?
    private var allNotes: [Note] = []

    public init(repo: NoteRepository, preferences: PreferencesStoring) {
        self.repo = repo
        self.preferences = preferences
        let initialPinned = preferences.pinnedNoteIds
        self.uiState = ListUiState(pinnedIds: initialPinned)
        self.observerToken = repo.addObserver { [weak self] notes in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.allNotes = notes
                self.rebuildState()
            }
        }
    }

    public func refresh() async {
        do {
            allNotes = try await repo.getAllNotes()
            rebuildState()
        } catch {
            allNotes = []
            rebuildState()
        }
    }

    public func togglePin(noteId: String) {
        var updated = uiState.pinnedIds
        if updated.contains(noteId) {
            updated.remove(noteId)
        } else {
            updated.insert(noteId)
        }
        preferences.pinnedNoteIds = updated
        rebuildState(pinnedIds: updated)
    }

    public func setSearchQuery(_ query: String) {
        rebuildState(searchQuery: query)
    }

    public func setFilter(_ filter: String) {
        rebuildState(filterBy: filter)
    }

    public func setSortBy(_ sort: String) {
        rebuildState(sortBy: sort)
    }

    public func deleteNote(id: String) async {
        do {
            try await repo.deleteNote(id: id)
            if preferences.pinnedNoteIds.contains(id) {
                togglePin(noteId: id)
            }
            allNotes = try await repo.getAllNotes()
            rebuildState()
        } catch {
            // Keep state consistent if deletion fails.
        }
    }

    public func createNote(type: NoteType) async -> String? {
        do {
            let newNote = try await repo.createNote(type: type)
            allNotes = try await repo.getAllNotes()
            rebuildState()
            return newNote.id
        } catch {
            return nil
        }
    }

    private func rebuildState(
        searchQuery: String? = nil,
        filterBy: String? = nil,
        sortBy: String? = nil,
        pinnedIds: Set<String>? = nil
    ) {
        let query = searchQuery ?? uiState.searchQuery
        let filter = filterBy ?? uiState.filterBy
        let sort = sortBy ?? uiState.sortBy
        let pinned = pinnedIds ?? preferences.pinnedNoteIds

        let filteredNotes = Self.applyFiltersAndSort(
            notes: allNotes,
            query: query,
            filter: filter,
            sort: sort,
            pinnedIds: pinned
        )
        self.uiState = ListUiState(
            notes: filteredNotes,
            searchQuery: query,
            filterBy: filter,
            sortBy: sort,
            pinnedIds: pinned
        )
    }

    public static func applyFiltersAndSort(
        notes: [Note],
        query: String,
        filter: String,
        sort: String,
        pinnedIds: Set<String>
    ) -> [Note] {
        var filtered = notes

        switch filter {
        case "note":
            filtered = filtered.filter { $0.type == .text }
        case "todo":
            filtered = filtered.filter { $0.type == .todo }
        case "encrypted":
            filtered = filtered.filter(\.encrypted)
        default:
            break
        }

        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedQuery.isEmpty {
            filtered = filtered.filter { note in
                note.title.localizedCaseInsensitiveContains(trimmedQuery) ||
                    (!note.encrypted && note.content.localizedCaseInsensitiveContains(trimmedQuery))
            }
        }

        switch sort {
        case "created":
            filtered = filtered.sorted { $0.createdAt > $1.createdAt }
        case "title":
            filtered = filtered.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        default:
            filtered = filtered.sorted { $0.modifiedAt > $1.modifiedAt }
        }

        let pinnedNotes = filtered.filter { pinnedIds.contains($0.id) }
        let unpinnedNotes = filtered.filter { !pinnedIds.contains($0.id) }
        return pinnedNotes + unpinnedNotes
    }
}
