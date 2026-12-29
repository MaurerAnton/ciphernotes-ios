// SPDX-License-Identifier: AGPL-3.0-only

import Combine
import SwiftUI
import UIKit
import CipherNotesCore

/// Coordinates storage, preferences, cryptography, and biometric prompts for the app.
@MainActor
public final class AppEnvironment: ObservableObject {
    public let database: NoteDatabase
    public let repo: NoteRepository
    public let preferences: PreferencesStoring
    public let crypto: CryptoManager
    public let biometricManager: BiometricAuthenticating
    public let listViewModel: NoteListViewModel
    public let settingsViewModel: SettingsViewModel

    @Published public var isAuthenticated: Bool
    @Published public var useDynamicColors: Bool
    @Published public var isAppLockEnabled: Bool
    @Published public var isBiometricSettingEnabled: Bool
    @Published public var appPin: String?
    @Published public var biometricPromptError: String?

    private var cancellables = Set<AnyCancellable>()

    public init(
        database: NoteDatabase? = nil,
        preferences: PreferencesStoring? = nil,
        crypto: CryptoManager? = nil,
        biometricManager: BiometricAuthenticating = BiometricPromptManager(),
        isAuthenticated: Bool = false
    ) {
        let resolvedDatabase: NoteDatabase
        if let database {
            resolvedDatabase = database
        } else {
            resolvedDatabase = (try? SQLiteNoteDatabase()) ?? InMemoryNoteDatabase()
        }
        let resolvedPrefs = preferences ?? UserDefaultsPreferencesStore()
        let resolvedCrypto = crypto ?? CryptoManager()

        self.database = resolvedDatabase
        self.repo = NoteRepository(database: resolvedDatabase)
        self.preferences = resolvedPrefs
        self.crypto = resolvedCrypto
        self.biometricManager = biometricManager
        let listVM = NoteListViewModel(repo: repo, preferences: resolvedPrefs)
        let settingsVM = SettingsViewModel(repo: repo, preferences: resolvedPrefs, crypto: resolvedCrypto)
        self.listViewModel = listVM
        self.settingsViewModel = settingsVM

        self.isAuthenticated = isAuthenticated
        self.useDynamicColors = resolvedPrefs.useDynamicColors
        self.isAppLockEnabled = resolvedPrefs.isAppLockEnabled
        self.isBiometricSettingEnabled = resolvedPrefs.isBiometricEnabled
        self.appPin = resolvedPrefs.appPin

        settingsVM.$uiState
            .receive(on: RunLoop.main)
            .sink { [weak self] state in
                self?.useDynamicColors = state.useDynamicColors
                self?.isAppLockEnabled = state.isAppLockEnabled
                self?.isBiometricSettingEnabled = state.isBiometricEnabled
                self?.appPin = state.appPin
            }
            .store(in: &cancellables)
    }

    public var requiresLock: Bool {
        isAppLockEnabled && !isAuthenticated
    }

    public var effectiveBiometricEnabled: Bool {
        isBiometricSettingEnabled && biometricManager.canAuthenticate()
    }

    public func requestBiometricAppUnlock() {
        biometricManager.authenticate(
            title: "CipherNotes Locked",
            subtitle: "Authenticate to unlock application",
            fallbackButtonTitle: "Use App PIN"
        ) { [weak self] success, errorMessage in
            Task { @MainActor in
                if success {
                    self?.isAuthenticated = true
                    self?.biometricPromptError = nil
                } else {
                    self?.biometricPromptError = errorMessage
                }
            }
        }
    }

    public func lockApp() {
        if isAppLockEnabled {
            isAuthenticated = false
        }
    }

    public func syncSettingsState() {
        let state = settingsViewModel.uiState
        useDynamicColors = state.useDynamicColors
        isAppLockEnabled = state.isAppLockEnabled
        isBiometricSettingEnabled = state.isBiometricEnabled
        appPin = state.appPin
    }
}

@main
struct CipherNotesApp: App {
    @StateObject private var environment: AppEnvironment
    @Environment(\.scenePhase) private var scenePhase

    init() {
        if ProcessInfo.processInfo.arguments.contains("--ui-testing-reset") {
            _environment = StateObject(wrappedValue: AppEnvironment(
                database: InMemoryNoteDatabase(),
                preferences: InMemoryPreferencesStore()
            ))
        } else {
            _environment = StateObject(wrappedValue: AppEnvironment())
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView(environment: environment)
                .onChange(of: scenePhase) { newPhase in
                    if newPhase == .background {
                        configureScreenProtection()
                    }
                }
        }
    }

    private func configureScreenProtection() {
        // Upstream MainActivity sets FLAG_SECURE to prevent screenshots/recents capture.
        for window in UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .flatMap(\.windows) {
            window.overrideUserInterfaceStyle = .dark
        }
    }
}

struct RootView: View {
    @ObservedObject var environment: AppEnvironment
    @State private var path: [Route] = []
    @State private var pendingSharedText: String?

    enum Route: Hashable {
        case editor(noteId: String)
        case settings
    }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if environment.requiresLock {
                    LockScreenView(
                        correctPin: environment.appPin,
                        biometricEnabled: environment.effectiveBiometricEnabled,
                        onUnlockRequest: {
                            environment.requestBiometricAppUnlock()
                        },
                        onAuthenticated: {
                            environment.isAuthenticated = true
                        }
                    )
                } else {
                    ListScreenView(
                        viewModel: environment.listViewModel,
                        onSelectNote: { noteId in
                            path.append(.editor(noteId: noteId))
                        },
                        onOpenSettings: {
                            path.append(.settings)
                        }
                    )
                    .navigationBarTitleDisplayMode(.inline)
                }
            }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .editor(let noteId):
                    NoteDetailRouterView(
                        noteId: noteId,
                        sharedText: pendingSharedText,
                        environment: environment,
                        onBack: {
                            if !path.isEmpty {
                                path.removeLast()
                            }
                        },
                        onOpenSettings: {
                            path.append(.settings)
                        }
                    )
                case .settings:
                    SettingsScreenView(
                        viewModel: environment.settingsViewModel,
                        preferencesChanged: {
                            environment.syncSettingsState()
                        },
                        onBack: {
                            if !path.isEmpty { path.removeLast() }
                        },
                        onNuclearWipeComplete: {
                            path.removeAll()
                        }
                    )
                }
            }
        }
        .cipherTheme(useDynamicColors: environment.useDynamicColors)
        .onAppear {
            handleLaunchArguments()
        }
        .onReceive(NotificationCenter.default.publisher(for: .cipherNotesPopToRoot)) { _ in
            if !path.isEmpty {
                path.removeLast()
            }
        }
    }

    private func handleLaunchArguments() {
        let args = ProcessInfo.processInfo.arguments
        let env = ProcessInfo.processInfo.environment

        if env["UI_TEST_LOCK_ENABLED"] == "1" {
            if let pin = env["UI_TEST_LOCK_PIN"], pin.count == 4 {
                environment.settingsViewModel.setAppPin(pin)
            }
            environment.settingsViewModel.setAppLock(true)
            environment.settingsViewModel.setBiometric(false)
            environment.syncSettingsState()
            environment.isAuthenticated = args.contains("--ui-testing-unlocked")
        } else if args.contains("--ui-testing-unlocked") {
            environment.isAuthenticated = true
        }

        if env["UI_TEST_SEED_NOTES"] == "1" {
            Task {
                await seedDeterministicNotesIfEmpty()
            }
        }

        if let sharedArgIndex = args.firstIndex(of: "--shared-text"), args.indices.contains(sharedArgIndex + 1) {
            pendingSharedText = args[sharedArgIndex + 1]
            Task {
                if let createdId = await environment.listViewModel.createNote(type: .text) {
                    path.append(.editor(noteId: createdId))
                }
            }
        }
    }

    private func seedDeterministicNotesIfEmpty() async {
        let existing = (try? await environment.repo.getAllNotes()) ?? []
        guard existing.isEmpty else { return }

        let base = Int64(Date().timeIntervalSince1970 * 1000)
        let welcome = Note(
            id: "seed-welcome-note",
            type: .text,
            title: "Welcome to CipherNotes",
            content: "# Private Vault\nEverything stays on device. Try **bold** and *italic* or visit https://cipherapps.github.io/",
            createdAt: base,
            modifiedAt: base
        )
        let checklist = Note(
            id: "seed-checklist-note",
            type: .todo,
            title: "Security Checklist",
            itemsJson: JsonUtils.todoItemsToJson([
                TodoItem(id: "item-1", text: "Set a strong password", done: true),
                TodoItem(id: "item-2", text: "Enable biometric unlock", done: false),
                TodoItem(id: "item-3", text: "Export encrypted backup", done: false)
            ]),
            createdAt: base - 1000,
            modifiedAt: base - 1000
        )
        try? await environment.repo.insertOrUpdateNotes([welcome, checklist])
        await environment.listViewModel.refresh()
        await environment.settingsViewModel.refresh()
    }
}

/// Executes `loadNote()` once and routes to `EditorScreenView` or `TodoScreenView` based on note type.
struct NoteDetailRouterView: View {
    let noteId: String
    let sharedText: String?
    @ObservedObject var environment: AppEnvironment
    let onBack: () -> Void
    let onOpenSettings: () -> Void

    @StateObject private var viewModelBox = EditorViewModelHolder()

    var body: some View {
        Group {
            if let vm = viewModelBox.viewModel, let note = vm.uiState.note {
                if note.type == .todo {
                    TodoScreenView(
                        viewModel: vm,
                        onBack: onBack,
                        onOpenSettings: onOpenSettings
                    )
                } else {
                    EditorScreenView(
                        viewModel: vm,
                        onBack: onBack,
                        onOpenSettings: onOpenSettings
                    )
                }
            } else {
                ZStack {
                    CipherColors.voidBg.ignoresSafeArea()
                    ProgressView()
                        .tint(CipherColors.accent)
                }
            }
        }
        .onAppear {
            if viewModelBox.viewModel == nil {
                let vm = NoteEditorViewModel(
                    noteId: noteId,
                    sharedText: sharedText,
                    repo: environment.repo,
                    crypto: environment.crypto
                )
                viewModelBox.viewModel = vm
                Task { await vm.loadNote() }
            }
        }
    }
}

/// Holds `NoteEditorViewModel` created when navigation destination appears with the right dependencies.
@MainActor
final class EditorViewModelHolder: ObservableObject {
    @Published var viewModel: NoteEditorViewModel?
}

extension Notification.Name {
    static let cipherNotesPopToRoot = Notification.Name("cipherNotesPopToRoot")
}
