// SPDX-License-Identifier: AGPL-3.0-only

import Foundation

/// Upstream: `dev.cipher.notes.ui.screens.SettingsViewModel`
@MainActor
public final class SettingsViewModel: ObservableObject {
    public struct SettingsUiState: Equatable, Sendable {
        public var allNotes: [Note]
        public var selectedWidgetNoteIds: Set<String>
        public var useDynamicColors: Bool
        public var isAppLockEnabled: Bool
        public var appPin: String?
        public var isBiometricEnabled: Bool
        public var isWidgetContentVisible: Bool
        public var statusMessage: String?

        public init(
            allNotes: [Note] = [],
            selectedWidgetNoteIds: Set<String> = [],
            useDynamicColors: Bool = true,
            isAppLockEnabled: Bool = false,
            appPin: String? = nil,
            isBiometricEnabled: Bool = true,
            isWidgetContentVisible: Bool = false,
            statusMessage: String? = nil
        ) {
            self.allNotes = allNotes
            self.selectedWidgetNoteIds = selectedWidgetNoteIds
            self.useDynamicColors = useDynamicColors
            self.isAppLockEnabled = isAppLockEnabled
            self.appPin = appPin
            self.isBiometricEnabled = isBiometricEnabled
            self.isWidgetContentVisible = isWidgetContentVisible
            self.statusMessage = statusMessage
        }
    }

    @Published public private(set) var uiState: SettingsUiState
    private let repo: NoteRepository
    private let preferences: PreferencesStoring
    private let crypto: CryptoManager
    private var observerToken: UUID?

    public init(
        repo: NoteRepository,
        preferences: PreferencesStoring,
        crypto: CryptoManager
    ) {
        self.repo = repo
        self.preferences = preferences
        self.crypto = crypto
        self.uiState = SettingsUiState(
            allNotes: [],
            selectedWidgetNoteIds: preferences.selectedWidgetNoteIds,
            useDynamicColors: preferences.useDynamicColors,
            isAppLockEnabled: preferences.isAppLockEnabled,
            appPin: preferences.appPin,
            isBiometricEnabled: preferences.isBiometricEnabled,
            isWidgetContentVisible: preferences.isWidgetContentVisible
        )
        self.observerToken = repo.addObserver { [weak self] notes in
            Task { @MainActor [weak self] in
                self?.uiState.allNotes = notes
            }
        }
    }

    public func refresh() async {
        uiState.allNotes = (try? await repo.getAllNotes()) ?? []
        syncFromPreferences()
    }

    public func syncFromPreferences() {
        uiState.selectedWidgetNoteIds = preferences.selectedWidgetNoteIds
        uiState.useDynamicColors = preferences.useDynamicColors
        uiState.isAppLockEnabled = preferences.isAppLockEnabled
        uiState.appPin = preferences.appPin
        uiState.isBiometricEnabled = preferences.isBiometricEnabled
        uiState.isWidgetContentVisible = preferences.isWidgetContentVisible
    }

    public func updateSelectedWidgetNotes(_ selectedIds: Set<String>) {
        let limitedIds = Set(selectedIds.prefix(WidgetContentBuilder.maxWidgetNotes))
        preferences.selectedWidgetNoteIds = limitedIds
        uiState.selectedWidgetNoteIds = limitedIds
    }

    public func setDynamicColors(_ enabled: Bool) {
        preferences.useDynamicColors = enabled
        uiState.useDynamicColors = enabled
    }

    public func setAppLock(_ enabled: Bool) {
        preferences.isAppLockEnabled = enabled
        uiState.isAppLockEnabled = enabled
    }

    public func setBiometric(_ enabled: Bool) {
        preferences.isBiometricEnabled = enabled
        uiState.isBiometricEnabled = enabled
    }

    public func setWidgetContentVisible(_ visible: Bool) {
        preferences.isWidgetContentVisible = visible
        uiState.isWidgetContentVisible = visible
    }

    public func setAppPin(_ pin: String?) {
        preferences.appPin = pin
        uiState.appPin = pin
    }

    public func nuclearWipe() async {
        try? await repo.deleteAllNotes()
        preferences.clearAllSettings()
        updateSelectedWidgetNotes([])
        syncFromPreferences()
        uiState.allNotes = []
        uiState.statusMessage = "All data wiped"
    }

    public func exportBackup(notes: [Note]? = nil, password: String? = nil) async -> Result<Data, Error> {
        do {
            let targetNotes: [Note]
            if let notes {
                targetNotes = notes
            } else {
                targetNotes = try await repo.getAllNotes()
            }
            let data = try BackupCrypto.exportBackupData(
                notes: targetNotes,
                password: password,
                cryptoManager: crypto
            )
            uiState.statusMessage = "Backup exported successfully!"
            return .success(data)
        } catch {
            uiState.statusMessage = "Export failed: \(error.localizedDescription)"
            return .failure(error)
        }
    }

    public func importBackup(data: Data, password: String? = nil) async -> Result<Int, BackupError> {
        do {
            let notes = try BackupCrypto.importBackupData(
                data: data,
                password: password,
                cryptoManager: crypto
            )
            try await repo.insertOrUpdateNotes(notes)
            uiState.allNotes = (try? await repo.getAllNotes()) ?? uiState.allNotes
            uiState.statusMessage = "Imported \(notes.count) notes!"
            return .success(notes.count)
        } catch let backupError as BackupError {
            switch backupError {
            case .passwordRequired:
                uiState.statusMessage = "Password required"
            case .incorrectPasswordOrCorrupted:
                uiState.statusMessage = "Incorrect password or corrupted file!"
            case .invalidJsonFormat:
                uiState.statusMessage = "Import failed: Invalid JSON file"
            }
            return .failure(backupError)
        } catch {
            uiState.statusMessage = "Import failed: Invalid JSON file"
            return .failure(.invalidJsonFormat)
        }
    }

    public func removeBiometricPasswordForNote(_ noteId: String) {
        crypto.removeBiometricPassword(noteId: noteId)
    }

    public func widgetSnapshots() -> [WidgetNoteSnapshot] {
        WidgetContentBuilder.buildSnapshots(
            allNotes: uiState.allNotes,
            selectedNoteIds: uiState.selectedWidgetNoteIds,
            isContentVisible: uiState.isWidgetContentVisible
        )
    }
}
