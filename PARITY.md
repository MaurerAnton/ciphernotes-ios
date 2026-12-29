# SPDX-License-Identifier: AGPL-3.0-only

# Feature & File Parity Map: CipherNotes iOS vs Upstream Android

Upstream repository: `CipherApps/cipher-notes`
Upstream commit: `f65e6ce84ec8068dd89e5689bb3a558807b4f6a3`
Upstream Kotlin LOC: `4,398`

## Upstream Kotlin File to Swift Mapping

| Upstream Kotlin File | Upstream Purpose | Swift Counterpart |
| --- | --- | --- |
| `CipherApp.kt` | Application root / DI setup | `Sources/CipherNotesApp/CipherNotesApp.swift` (`@main CipherNotesApp`), `AppEnvironment` |
| `MainActivity.kt` | Edge-to-edge host, app lock routing, 4-digit PIN keypad, biometric prompt, shared text extraction, `FLAG_SECURE` | `Sources/CipherNotesApp/CipherNotesApp.swift`, `Sources/CipherNotesApp/Screens/LockScreenView.swift` |
| `crypto/CryptoManager.kt` | AES-256-GCM + PBKDF2-HMAC-SHA256 (200k), biometric password cache | `Sources/CipherNotesCore/Crypto/CryptoManager.swift` |
| `crypto/BiometricHelper.kt` | Check biometric availability | `Sources/CipherNotesCore/Crypto/BiometricHelpers.swift` (`BiometricHelper`) |
| `crypto/BiometricPromptManager.kt` | System biometric prompt | `Sources/CipherNotesCore/Crypto/BiometricHelpers.swift` (`BiometricPromptManager`) |
| `data/Note.kt` | `NoteType`, `Note`, `TodoItem` models | `Sources/CipherNotesCore/Models/Note.swift` |
| `data/Converters.kt` | `NoteType` conversion | `Sources/CipherNotesCore/Models/Note.swift` (`NoteConverters`) |
| `data/NoteDatabase.kt` | Room database (`cipher_notes.db`) | `Sources/CipherNotesCore/Data/NoteDatabase.swift` (`SQLiteNoteDatabase`, `InMemoryNoteDatabase`) |
| `data/NoteDao.kt` | CRUD, search, type/encrypted queries, raw query | `Sources/CipherNotesCore/Data/NoteDatabase.swift` |
| `data/NoteRepository.kt` | Note CRUD, `VACUUM` on delete-all, reactive updates | `Sources/CipherNotesCore/Data/NoteRepository.swift` |
| `di/AppModule.kt` | DI providers for DB, DAO, DataStore | `Sources/CipherNotesCore/Preferences/PreferencesStore.swift`, `Sources/CipherNotesApp/CipherNotesApp.swift` |
| `ui/theme/CipherTheme.kt` | Dark theme palette and dynamic color toggle | `Sources/CipherNotesCore/Utils/CipherColors.swift`, `Sources/CipherNotesApp/Theme/AppTheme.swift` |
| `ui/CipherApp.kt` | Navigation host | `Sources/CipherNotesApp/CipherNotesApp.swift` (`RootView`) |
| `ui/CipherMainApp.kt` | List/detail/settings routing with shared text | `Sources/CipherNotesApp/CipherNotesApp.swift` (`RootView`, `NoteDetailRouterView`) |
| `ui/components/EncryptDialog.kt` | Password + confirm + biometric checkbox dialog | `Sources/CipherNotesApp/Components/EncryptDialogView.swift` |
| `ui/components/LinkText.kt` | Auto-linked URL text rendering | `Sources/CipherNotesApp/Components/LinkifiedText.swift` |
| `ui/components/NewNoteDialog.kt` | Text vs Checklist chooser | `Sources/CipherNotesApp/Components/NewNoteDialogs.swift` |
| `ui/components/NoteCard.kt` | Note preview card, pinned state, checklist preview, linkification | `Sources/CipherNotesApp/Components/NoteCardView.swift`, `Sources/CipherNotesApp/Components/LinkifiedText.swift` |
| `ui/screens/LockScreen.kt` | App lock splash/biometric prompt UI | `Sources/CipherNotesApp/Screens/LockScreenView.swift` |
| `ui/screens/ListScreen.kt` | Search bar, filter pill bar, FAB, create sheet, note list | `Sources/CipherNotesApp/Screens/ListScreenView.swift`, `Sources/CipherNotesApp/Components/NewNoteDialogs.swift` |
| `ui/screens/ListViewModel.kt` | Search, filter, sort, pin toggle, create/delete note | `Sources/CipherNotesCore/ViewModels/NoteListViewModel.swift` |
| `ui/screens/EditorScreen.kt` | Markdown preview, URL highlighting, title/content editing, stats, encrypt/delete/export | `Sources/CipherNotesApp/Screens/EditorScreenView.swift`, `Sources/CipherNotesApp/Components/RichMarkdownView.swift` |
| `ui/screens/TodoScreen.kt` | Checklist editor, item toggle/edit/delete, progress counter, lock/unlock screen | `Sources/CipherNotesApp/Screens/TodoScreenView.swift` |
| `ui/screens/NoteEditorViewModel.kt` | Load/save/encrypt/unlock/biometric unlock/delete, shared text sanitizer | `Sources/CipherNotesCore/ViewModels/NoteEditorViewModel.swift` |
| `ui/screens/SettingsScreen.kt` | Appearance, backup/restore, widget notes picker, app lock/PIN, nuclear wipe, licenses, about | `Sources/CipherNotesApp/Screens/SettingsScreenView.swift` |
| `ui/screens/SettingsViewModel.kt` | Preferences, widget selection, backup export/import, nuclear wipe | `Sources/CipherNotesCore/ViewModels/SettingsViewModel.swift`, `Sources/CipherNotesCore/Backup/BackupCrypto.swift` |
| `utils/DateUtils.kt` | Relative and full timestamp formatting | `Sources/CipherNotesCore/Utils/DateUtils.swift` |
| `utils/JsonUtils.kt` | Todo item JSON encode/decode | `Sources/CipherNotesCore/Utils/JsonUtils.swift` |
| `widget/Widget.kt` | Home screen widget displaying up to 4 pinned notes | `Sources/CipherNotesCore/Widget/WidgetContentBuilder.swift`, `Sources/CipherNotesWidget/CipherNotesWidget.swift` |

## Feature Parity Checklist

- [x] AES-256-GCM per-note encryption (PBKDF2-HMAC-SHA256, 200,000 iterations)
- [x] Wire-compatible ciphertext format: Base64(salt[16] || iv[12] || ciphertext || tag[16])
- [x] Per-note biometric password cache + biometric unlock flow
- [x] Text notes with title, body, live autosave, word/char stats
- [x] Markdown editing toolbar (`# `, `**`, `*`) and live preview renderer with clickable URLs
- [x] Checklists with item add/toggle/edit/delete and completion counter
- [x] Linkified URLs in note cards and editor content
- [x] Search (title + unencrypted content only), filter (`All`, `Notes`, `To-Do`, `Locked`), sort (`modified`, `created`, `title`)
- [x] Pinned notes persisted in preferences
- [x] Shared text sanitization (removes text fragments, reference markers, normalizes URLs)
- [x] Encrypted `.cipher` backup export/import (`CIPHER_N` header, PBKDF2 10,000 iterations, AES-GCM)
- [x] Plain `.json` backup export/import (`version: 1`)
- [x] App Lock with 4-digit PIN keypad and optional biometric prompt
- [x] Dynamic colors setting toggle
- [x] Home Screen Widget preview with up to 4 selected notes and privacy visibility toggle
- [x] Nuclear Wipe (deletes all notes, compacts SQLite via VACUUM, clears preferences)
- [x] Open source licenses and version 2.3.0 About section
- [x] Comprehensive unit, persistence, crypto, backup, ViewModel, and XCUITest suites
