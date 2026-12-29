# SPDX-License-Identifier: AGPL-3.0-only

# CipherNotes for iOS

Native iOS port of **CipherNotes** — privacy-first, 100% offline encrypted notes and checklists built with Swift, SwiftUI, UIKit, CryptoKit, LocalAuthentication, SQLite3, and WidgetKit.

> Notes. Encrypted. Local. Nothing more.

## Feature Parity

- **AES-256-GCM Encryption**: Per-note password encryption using PBKDF2-HMAC-SHA256 (200,000 iterations) and CryptoKit AES-GCM, wire-compatible with the upstream Android format (`Base64(salt[16] || iv[12] || ciphertext || tag[16])`).
- **Text Notes & Checklists**: Create, edit, live-save, preview Markdown (`# Heading`, `**bold**`, `*italic*`), clickable URLs, character/word stats, and per-item checklist progress.
- **Per-Note Protection & Biometrics**: Encrypt text notes and checklists with passwords, cache passwords in Keychain for biometric unlock (`LocalAuthentication` Touch ID / Face ID / Optic ID), and unlock encrypted notes with auto-biometric retry.
- **List Management**: Real-time search (excluding encrypted content), filter pills (`All`, `Notes`, `To-Do`, `Locked`), sorting (`Last Modified`, `Date Created`, `Title`), and pinned notes.
- **Encrypted & Plain Backups**: Export and import `.cipher` (binary header `CIPHER_N` + PBKDF2-HMAC-SHA256 10,000 iterations + AES-256-GCM) and `.json` backups.
- **App Lock & Privacy**: 4-digit PIN lock screen with custom keypad, optional biometric app unlock, and zero network permissions / zero telemetry.
- **Home Screen Widget**: `WidgetKit` extension displaying up to 4 selected pinned notes with privacy toggle (`Show Note Content`).
- **Nuclear Wipe**: Permanently deletes all notes, runs `VACUUM`, and clears settings.
- **Shared Text Intake**: Sanitizes shared URLs and article text via `--shared-text` / URL handler.

## Project Structure

- `Sources/CipherNotesCore`: Static library containing models, `CryptoManager`, `BiometricHelpers`, `SQLiteNoteDatabase` / `InMemoryNoteDatabase`, `NoteRepository`, `BackupCrypto`, `JsonUtils`, `DateUtils`, `PreferencesStore`, `WidgetContentBuilder`, and ViewModels (`NoteListViewModel`, `NoteEditorViewModel`, `SettingsViewModel`).
- `Sources/CipherNotesApp`: iOS SwiftUI app with `ListScreenView`, `EditorScreenView`, `TodoScreenView`, `SettingsScreenView`, `LockScreenView`, and reusable components (`NoteCardView`, `EncryptDialogView`, `CreateNoteSheetView`, `LinkText`, `MarkdownRenderer`).
- `Sources/CipherNotesWidget`: `WidgetKit` home screen widget extension.
- `Tests/CipherNotesTests`: Unit and integration tests linking only `CipherNotesCore`.
- `UITests/CipherNotesUITests`: End-to-end XCUITest suite executed on iOS Simulator.

## Building & Testing

All builds and test runs execute in GitHub Actions on `macos-15` using XcodeGen and `xcodebuild`.

## Attribution & Upstream Copyright

Upstream project: https://github.com/CipherApps/cipher-notes (`f65e6ce84ec8068dd89e5689bb3a558807b4f6a3`, v2.3.0)

MIT License — Copyright (c) 2026 CipherApps

See [NOTICE](NOTICE) for the complete upstream MIT license text and attribution.

## License

The native iOS port in this repository is distributed under the **GNU Affero General Public License v3.0 only (`AGPL-3.0-only`)**. See [LICENSE](LICENSE) for full terms.
