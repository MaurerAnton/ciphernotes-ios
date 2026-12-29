// SPDX-License-Identifier: AGPL-3.0-only

import SwiftUI
import UIKit
import UniformTypeIdentifiers
import CipherNotesCore

/// Upstream: `dev.cipher.notes.ui.screens.SettingsScreen`
public struct SettingsScreenView: View {
    @ObservedObject public var viewModel: SettingsViewModel
    public let preferencesChanged: () -> Void
    public let onBack: () -> Void
    public let onNuclearWipeComplete: () -> Void

    @State private var showDeleteDialog = false
    @State private var showLicensesDialog = false
    @State private var showPinDialog = false
    @State private var showRemovePinConfirm = false
    @State private var showWidgetNotesPicker = false
    @State private var newPinValue = ""

    @State private var showExportDialog = false
    @State private var exportPassword = ""
    @State private var selectedExportFormat = "CIPHER"

    @State private var pendingImportData: Data?
    @State private var showImportPasswordDialog = false
    @State private var importPassword = ""
    @State private var showDocumentExporter = false
    @State private var exportDocumentData: Data?
    @State private var exportFileName = "cipher_notes_backup.cipher"
    @State private var showDocumentImporter = false
    @State private var alertMessage: String?

    private let isHardwareBiometricAvailable = BiometricHelper.isBiometricAvailable()

    public init(
        viewModel: SettingsViewModel,
        preferencesChanged: @escaping () -> Void,
        onBack: @escaping () -> Void,
        onNuclearWipeComplete: @escaping () -> Void
    ) {
        self.viewModel = viewModel
        self.preferencesChanged = preferencesChanged
        self.onBack = onBack
        self.onNuclearWipeComplete = onNuclearWipeComplete
    }

    public var body: some View {
        ZStack {
            CipherColors.voidBg.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    sectionHeader("Appearance")
                    surfaceCard {
                        settingRow(
                            icon: "paintpalette",
                            title: "Dynamic Colors",
                            subtitle: "Match app colors to your wallpaper palette",
                            identifier: "settings_dynamic_colors_row"
                        ) {
                            Toggle("", isOn: Binding(
                                get: { viewModel.uiState.useDynamicColors },
                                set: { newValue in
                                    viewModel.setDynamicColors(newValue)
                                    preferencesChanged()
                                }
                            ))
                            .labelsHidden()
                            .tint(CipherColors.accent)
                            .accessibilityIdentifier("settings_dynamic_colors_toggle")
                        }
                    }

                    sectionHeader("Backup & Restore")
                    surfaceCard {
                        VStack(spacing: 0) {
                            Button {
                                showExportDialog = true
                            } label: {
                                settingRowContent(
                                    icon: "arrow.down.doc",
                                    title: "Export Backup",
                                    subtitle: "Save backup in .cipher (encrypted) or .json format"
                                )
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("settings_export_backup_button")

                            Divider()
                                .background(CipherColors.borderColor.opacity(0.5))
                                .padding(.horizontal, 16)

                            Button {
                                showDocumentImporter = true
                            } label: {
                                settingRowContent(
                                    icon: "arrow.up.doc",
                                    title: "Import Backup",
                                    subtitle: "Restore notes from .cipher or .json backup file"
                                )
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("settings_import_backup_button")
                        }
                    }

                    sectionHeader("Widget")
                    surfaceCard {
                        VStack(spacing: 0) {
                            Button {
                                showWidgetNotesPicker = true
                            } label: {
                                settingRowContent(
                                    icon: "pin",
                                    title: "Pinned Notes",
                                    subtitle: "Select up to 4 notes (\(viewModel.uiState.selectedWidgetNoteIds.count)/4 selected)"
                                )
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("settings_widget_pinned_notes_button")

                            Divider()
                                .background(CipherColors.borderColor.opacity(0.5))
                                .padding(.horizontal, 16)

                            settingRow(
                                icon: "square.grid.2x2",
                                title: "Show Note Content",
                                subtitle: "Display unencrypted note previews on home screen widget",
                                identifier: "settings_widget_content_row"
                            ) {
                                Toggle("", isOn: Binding(
                                    get: { viewModel.uiState.isWidgetContentVisible },
                                    set: { viewModel.setWidgetContentVisible($0) }
                                ))
                                .labelsHidden()
                                .tint(CipherColors.accent)
                                .accessibilityIdentifier("settings_widget_content_toggle")
                            }
                        }
                    }

                    sectionHeader("Privacy & Safety")
                    surfaceCard {
                        VStack(spacing: 0) {
                            settingRow(
                                icon: "lock",
                                title: "App Lock",
                                subtitle: "Require authentication to open the app",
                                identifier: "settings_app_lock_row"
                            ) {
                                Toggle("", isOn: Binding(
                                    get: { viewModel.uiState.isAppLockEnabled },
                                    set: { enabled in
                                        if enabled && viewModel.uiState.appPin == nil {
                                            showPinDialog = true
                                        } else {
                                            viewModel.setAppLock(enabled)
                                            preferencesChanged()
                                        }
                                    }
                                ))
                                .labelsHidden()
                                .tint(CipherColors.accent)
                                .accessibilityIdentifier("settings_app_lock_toggle")
                            }

                            if viewModel.uiState.isAppLockEnabled {
                                Divider()
                                    .background(CipherColors.borderColor.opacity(0.5))
                                    .padding(.horizontal, 16)

                                settingRow(
                                    icon: "touchid",
                                    title: "Biometric Unlock",
                                    subtitle: isHardwareBiometricAvailable
                                        ? "Use Face ID or Touch ID"
                                        : "Biometric authentication not available on this device",
                                    identifier: "settings_biometric_row"
                                ) {
                                    Toggle("", isOn: Binding(
                                        get: { viewModel.uiState.isBiometricEnabled && isHardwareBiometricAvailable },
                                        set: {
                                            viewModel.setBiometric($0)
                                            preferencesChanged()
                                        }
                                    ))
                                    .labelsHidden()
                                    .disabled(!isHardwareBiometricAvailable)
                                    .tint(CipherColors.accent)
                                    .accessibilityIdentifier("settings_biometric_toggle")
                                }

                                Divider()
                                    .background(CipherColors.borderColor.opacity(0.5))
                                    .padding(.horizontal, 16)

                                Button {
                                    showPinDialog = true
                                } label: {
                                    settingRowContent(
                                        icon: "key",
                                        title: "Change App PIN",
                                        subtitle: viewModel.uiState.appPin == nil ? "PIN not set" : "Update your 4-digit security code"
                                    )
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("settings_change_pin_button")

                                if viewModel.uiState.appPin != nil {
                                    Divider()
                                        .background(CipherColors.borderColor.opacity(0.5))
                                        .padding(.horizontal, 16)

                                    Button {
                                        showRemovePinConfirm = true
                                    } label: {
                                        settingRowContent(
                                            icon: "lock.open",
                                            iconColor: CipherColors.danger.opacity(0.8),
                                            title: "Remove App PIN",
                                            subtitle: "Disables lock and clears security code"
                                        )
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityIdentifier("settings_remove_pin_button")
                                }
                            }

                            Divider()
                                .background(CipherColors.borderColor.opacity(0.5))
                                .padding(.horizontal, 16)

                            Button {
                                showDeleteDialog = true
                            } label: {
                                settingRowContent(
                                    icon: "trash.fill",
                                    iconColor: CipherColors.danger,
                                    title: "Nuclear Wipe",
                                    titleColor: CipherColors.danger,
                                    subtitle: "Permanently destroy all data",
                                    subtitleColor: CipherColors.danger.opacity(0.75)
                                )
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("settings_nuclear_wipe_button")
                        }
                    }

                    sectionHeader("About")
                    surfaceCard {
                        VStack(spacing: 0) {
                            settingRowContent(
                                icon: "shield",
                                title: "Encryption",
                                subtitle: "On-device AES-256 GCM encryption"
                            )

                            Divider()
                                .background(CipherColors.borderColor.opacity(0.5))
                                .padding(.horizontal, 16)

                            Button {
                                showLicensesDialog = true
                            } label: {
                                settingRowContent(
                                    icon: "book",
                                    title: "Open Source Licenses",
                                    subtitle: "Legal information and tech stack"
                                )
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("settings_licenses_button")

                            Divider()
                                .background(CipherColors.borderColor.opacity(0.5))
                                .padding(.horizontal, 16)

                            Link(destination: URL(string: "https://cipherapps.github.io/")!) {
                                settingRowContent(
                                    icon: "globe",
                                    title: "Project Website",
                                    subtitle: "cipherapps.github.io"
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    VStack(spacing: 4) {
                        Text("CipherNotes")
                            .font(.headline.weight(.bold))
                            .foregroundColor(CipherColors.heading)
                        Text("Version 2.3.0")
                            .font(.caption)
                            .foregroundColor(CipherColors.subtle)
                        Text("© 2026 CipherApps")
                            .font(.caption2)
                            .foregroundColor(CipherColors.subtle.opacity(0.6))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
                    .padding(.bottom, 24)
                }
                .padding(16)
            }
        }
        .navigationBarBackButtonHidden(true)
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    onBack()
                } label: {
                    Image(systemName: "chevron.left")
                        .foregroundColor(CipherColors.heading)
                }
                .accessibilityLabel("Back")
                .accessibilityIdentifier("settings_back_button")
            }
        }
        .toolbarBackground(CipherColors.voidBg, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .task {
            await viewModel.refresh()
        }
        .sheet(isPresented: $showExportDialog) {
            exportBackupSheet
        }
        .sheet(isPresented: $showImportPasswordDialog) {
            importPasswordSheet
        }
        .sheet(isPresented: $showWidgetNotesPicker) {
            widgetNotesPickerSheet
        }
        .alert("Set App PIN", isPresented: $showPinDialog) {
            SecureField("4-digit PIN", text: $newPinValue)
                .keyboardType(.numberPad)
                .accessibilityIdentifier("pin_setup_field")
            Button("Cancel", role: .cancel) { newPinValue = "" }
            Button("Save & Enable") {
                if newPinValue.count == 4 {
                    viewModel.setAppPin(newPinValue)
                    viewModel.setAppLock(true)
                    preferencesChanged()
                    newPinValue = ""
                }
            }
            .accessibilityIdentifier("pin_setup_save_button")
        } message: {
            Text("Enter a 4-digit PIN to secure your notes on this device.")
        }
        .alert("Remove PIN?", isPresented: $showRemovePinConfirm) {
            Button("Cancel", role: .cancel) {}
            Button("Remove", role: .destructive) {
                viewModel.setAppPin(nil)
                viewModel.setAppLock(false)
                preferencesChanged()
            }
            .accessibilityIdentifier("remove_pin_confirm_button")
        } message: {
            Text("This will disable App Lock and delete your security code. Your notes will no longer be protected by this PIN.")
        }
        .alert("Nuclear Option", isPresented: $showDeleteDialog) {
            Button("Cancel", role: .cancel) {}
            Button("Delete Everything", role: .destructive) {
                Task {
                    await viewModel.nuclearWipe()
                    preferencesChanged()
                    onNuclearWipeComplete()
                }
            }
            .accessibilityIdentifier("nuclear_wipe_confirm_button")
        } message: {
            Text("This will permanently delete ALL notes and checklists. This action cannot be undone.")
        }
        .sheet(isPresented: $showLicensesDialog) {
            licensesSheet
        }
        .sheet(isPresented: $showDocumentExporter) {
            if let data = exportDocumentData {
                DocumentExporterView(data: data, fileName: exportFileName) { result in
                    if result {
                        viewModel.uiState.statusMessage = "Backup exported successfully!"
                    }
                }
            }
        }
        .fileImporter(
            isPresented: $showDocumentImporter,
            allowedContentTypes: [.item, .data, .json],
            allowsMultipleSelection: false
        ) { result in
            handleFileImportResult(result)
        }
        .alert("CipherNotes", isPresented: Binding(
            get: { alertMessage != nil },
            set: { if !$0 { alertMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(alertMessage ?? "")
        }
    }

    // MARK: - Sub-sheets

    private var exportBackupSheet: some View {
        NavigationStack {
            ZStack {
                CipherColors.voidBg.ignoresSafeArea()
                VStack(alignment: .leading, spacing: 16) {
                    Text("Choose your preferred export format:")
                        .font(.subheadline)
                        .foregroundColor(CipherColors.subtle)

                    exportFormatRow(
                        format: "CIPHER",
                        title: "Encrypted (.cipher)",
                        subtitle: "Password protected (AES-256)",
                        identifier: "export_format_cipher"
                    )
                    exportFormatRow(
                        format: "JSON",
                        title: "Plain Text (.json)",
                        subtitle: "Unencrypted readable format",
                        identifier: "export_format_json"
                    )

                    if selectedExportFormat == "CIPHER" {
                        SecureField("Encryption Password", text: $exportPassword)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .padding(14)
                            .background(CipherColors.raisedBg)
                            .foregroundColor(CipherColors.heading)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .stroke(CipherColors.borderColor, lineWidth: 1)
                            )
                            .accessibilityIdentifier("export_password_field")
                    }

                    Spacer()

                    Button {
                        let format = selectedExportFormat
                        let pass = format == "CIPHER" ? exportPassword : nil
                        showExportDialog = false
                        Task {
                            let notes = viewModel.uiState.allNotes
                            let result = await viewModel.exportBackup(notes: notes, password: pass)
                            switch result {
                            case .success(let data):
                                exportDocumentData = data
                                exportFileName = format == "CIPHER" ? "cipher_notes_backup.cipher" : "cipher_notes_backup.json"
                                exportPassword = ""
                                showDocumentExporter = true
                            case .failure(let error):
                                alertMessage = "Export failed: \(error.localizedDescription)"
                            }
                        }
                    } label: {
                        Text("Export")
                            .font(.headline)
                            .foregroundColor(CipherColors.voidBg)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(canExport ? CipherColors.accent : CipherColors.muted)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .disabled(!canExport)
                    .accessibilityIdentifier("export_confirm_button")
                }
                .padding(20)
            }
            .navigationTitle("Export Backup")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        showExportDialog = false
                        exportPassword = ""
                    }
                    .foregroundColor(CipherColors.subtle)
                    .accessibilityIdentifier("export_cancel_button")
                }
            }
        }
        .preferredColorScheme(.dark)
        .presentationDetents([.medium, .large])
    }

    private var canExport: Bool {
        selectedExportFormat == "JSON" || !exportPassword.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func exportFormatRow(format: String, title: String, subtitle: String, identifier: String) -> some View {
        Button {
            selectedExportFormat = format
        } label: {
            HStack(spacing: 12) {
                Image(systemName: selectedExportFormat == format ? "largecircle.fill.circle" : "circle")
                    .foregroundColor(selectedExportFormat == format ? CipherColors.accent : CipherColors.subtle)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(CipherColors.heading)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundColor(CipherColors.subtle)
                }
                Spacer()
            }
            .padding(12)
            .background(CipherColors.raisedBg.opacity(0.6))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }

    private var importPasswordSheet: some View {
        NavigationStack {
            ZStack {
                CipherColors.voidBg.ignoresSafeArea()
                VStack(alignment: .leading, spacing: 16) {
                    Text("This file is password protected. Enter the password set during export:")
                        .font(.subheadline)
                        .foregroundColor(CipherColors.subtle)

                    SecureField("Password", text: $importPassword)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(14)
                        .background(CipherColors.raisedBg)
                        .foregroundColor(CipherColors.heading)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(CipherColors.borderColor, lineWidth: 1)
                        )
                        .accessibilityIdentifier("import_password_field")

                    Spacer()

                    Button {
                        let pass = importPassword
                        let data = pendingImportData
                        showImportPasswordDialog = false
                        importPassword = ""
                        if let data {
                            Task {
                                let result = await viewModel.importBackup(data: data, password: pass)
                                switch result {
                                case .success(let count):
                                    alertMessage = "Imported \(count) notes!"
                                case .failure(let error):
                                    alertMessage = error.localizedDescription
                                }
                                await viewModel.refresh()
                            }
                        }
                    } label: {
                        Text("Decrypt & Import")
                            .font(.headline)
                            .foregroundColor(CipherColors.voidBg)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(importPassword.isEmpty ? CipherColors.muted : CipherColors.accent)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .disabled(importPassword.isEmpty)
                    .accessibilityIdentifier("import_decrypt_button")
                }
                .padding(20)
            }
            .navigationTitle("Encrypted Backup")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        showImportPasswordDialog = false
                        importPassword = ""
                    }
                    .foregroundColor(CipherColors.subtle)
                    .accessibilityIdentifier("import_password_cancel_button")
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var widgetNotesPickerSheet: some View {
        WidgetNotesPickerSheet(
            allNotes: viewModel.uiState.allNotes,
            selectedIds: viewModel.uiState.selectedWidgetNoteIds,
            onSave: { updated in
                viewModel.updateSelectedWidgetNotes(updated)
                showWidgetNotesPicker = false
            },
            onCancel: {
                showWidgetNotesPicker = false
            }
        )
        .preferredColorScheme(.dark)
    }

    private var licensesSheet: some View {
        NavigationStack {
            ZStack {
                CipherColors.voidBg.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        let libs: [(String, String)] = [
                            ("CipherNotes Upstream (Android)", "MIT License — Copyright (c) 2026 CipherApps"),
                            ("CipherNotes iOS Port", "AGPL-3.0-only — Copyright (c) 2026 Anton Maurer"),
                            ("Apple CryptoKit & LocalAuthentication", "Apple SDK Frameworks"),
                            ("SwiftUI & WidgetKit", "Apple SDK Frameworks"),
                            ("SQLite3", "Public Domain")
                        ]
                        ForEach(libs, id: \.0) { name, license in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(name)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(CipherColors.accent)
                                Text(license)
                                    .font(.caption)
                                    .foregroundColor(CipherColors.subtle)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(20)
                }
            }
            .navigationTitle("Open Source Licenses")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Close") {
                        showLicensesDialog = false
                    }
                    .foregroundColor(CipherColors.accent)
                    .accessibilityIdentifier("licenses_close_button")
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - Import handling

    private func handleFileImportResult(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result, let url = urls.first else {
            return
        }
        let didAccess = url.startAccessingSecurityScopedResource()
        defer {
            if didAccess {
                url.stopAccessingSecurityScopedResource()
            }
        }
        guard let data = try? Data(contentsOf: url) else {
            alertMessage = BackupError.incorrectPasswordOrCorrupted.localizedDescription
            return
        }

        if BackupCrypto.isCipherFile(data) {
            pendingImportData = data
            showImportPasswordDialog = true
        } else {
            Task {
                let result = await viewModel.importBackup(data: data, password: nil)
                switch result {
                case .success(let count):
                    alertMessage = "Imported \(count) notes!"
                case .failure(let error):
                    if error == .passwordRequired {
                        pendingImportData = data
                        showImportPasswordDialog = true
                    } else {
                        alertMessage = error.localizedDescription
                    }
                }
                await viewModel.refresh()
            }
        }
    }

    // MARK: - Layout helpers

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.footnote.weight(.semibold))
            .foregroundColor(CipherColors.accent)
            .padding(.leading, 4)
    }

    private func surfaceCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .background(CipherColors.surfaceBg)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(CipherColors.borderColor, lineWidth: 1)
            )
    }

    private func settingRow<Trailing: View>(
        icon: String,
        title: String,
        subtitle: String,
        identifier: String,
        @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 18))
                .foregroundColor(CipherColors.accent)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body.weight(.medium))
                    .foregroundColor(CipherColors.heading)
                Text(subtitle)
                    .font(.caption)
                    .foregroundColor(CipherColors.subtle)
            }
            Spacer()
            trailing()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }

    private func settingRowContent(
        icon: String,
        iconColor: Color = CipherColors.accent,
        title: String,
        titleColor: Color = CipherColors.heading,
        subtitle: String,
        subtitleColor: Color = CipherColors.subtle
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 18))
                .foregroundColor(iconColor)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body.weight(.medium))
                    .foregroundColor(titleColor)
                Text(subtitle)
                    .font(.caption)
                    .foregroundColor(subtitleColor)
            }
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }
}

/// Modal checklist selector for choosing up to 4 pinned widget notes (upstream `showWidgetNotesPicker`).
private struct WidgetNotesPickerSheet: View {
    let allNotes: [Note]
    let selectedIds: Set<String>
    let onSave: (Set<String>) -> Void
    let onCancel: () -> Void

    @State private var tempSelectedIds: Set<String> = []

    var body: some View {
        NavigationStack {
            ZStack {
                CipherColors.voidBg.ignoresSafeArea()
                VStack(alignment: .leading, spacing: 12) {
                    Text("Choose up to 4 notes (\(tempSelectedIds.count)/4 selected):")
                        .font(.subheadline)
                        .foregroundColor(CipherColors.subtle)

                    if allNotes.isEmpty {
                        Text("No notes available. Create some notes first.")
                            .font(.footnote)
                            .foregroundColor(CipherColors.subtle)
                            .padding(.top, 16)
                    } else {
                        ScrollView {
                            VStack(spacing: 8) {
                                ForEach(allNotes) { note in
                                    let isChecked = tempSelectedIds.contains(note.id)
                                    Button {
                                        if isChecked {
                                            tempSelectedIds.remove(note.id)
                                        } else if tempSelectedIds.count < 4 {
                                            tempSelectedIds.insert(note.id)
                                        }
                                    } label: {
                                        HStack(spacing: 10) {
                                            Image(systemName: isChecked ? "checkmark.square.fill" : "square")
                                                .foregroundColor(isChecked ? CipherColors.accent : CipherColors.subtle)
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(note.displayTitle)
                                                    .font(.body.weight(.medium))
                                                    .foregroundColor(CipherColors.heading)
                                                Text(note.encrypted ? "🔒 Encrypted" : String(note.content.prefix(40)))
                                                    .font(.caption)
                                                    .foregroundColor(CipherColors.subtle)
                                                    .lineLimit(1)
                                            }
                                            Spacer()
                                        }
                                        .padding(10)
                                        .background(CipherColors.raisedBg.opacity(0.65))
                                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityIdentifier("widget_picker_note_\(note.id)")
                                }
                            }
                        }
                    }
                    Spacer()
                }
                .padding(20)
            }
            .navigationTitle("Select Notes for Widget")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                        .foregroundColor(CipherColors.subtle)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save Changes") {
                        onSave(tempSelectedIds)
                    }
                    .foregroundColor(CipherColors.accent)
                    .accessibilityIdentifier("widget_picker_save_button")
                }
            }
        }
        .onAppear {
            tempSelectedIds = selectedIds
        }
    }
}

/// UIKit document exporter supporting `UIDocumentPickerViewController(forExporting:)`.
private struct DocumentExporterView: UIViewControllerRepresentable {
    let data: Data
    let fileName: String
    let onComplete: (Bool) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onComplete: onComplete)
    }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
        try? data.write(to: tempURL, options: .atomic)
        let picker = UIDocumentPickerViewController(forExporting: [tempURL], asCopy: true)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onComplete: (Bool) -> Void

        init(onComplete: @escaping (Bool) -> Void) {
            self.onComplete = onComplete
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            onComplete(!urls.isEmpty)
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            onComplete(false)
        }
    }
}
