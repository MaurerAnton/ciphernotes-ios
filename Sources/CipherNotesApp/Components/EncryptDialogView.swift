// SPDX-License-Identifier: AGPL-3.0-only

import SwiftUI
import CipherNotesCore

/// Upstream: `dev.cipher.notes.ui.components.EncryptDialog`
public struct EncryptDialogView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var password = ""
    @State private var confirmPassword = ""
    @State private var enableBiometric = false

    public let onEncrypt: (String, Bool) -> Void
    private let isBiometricAvailable: Bool

    public init(
        isBiometricAvailable: Bool = BiometricHelper.isBiometricAvailable(),
        onEncrypt: @escaping (String, Bool) -> Void
    ) {
        self.isBiometricAvailable = isBiometricAvailable
        self.onEncrypt = onEncrypt
    }

    private var canSubmit: Bool {
        !password.isEmpty && password == confirmPassword
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                CipherColors.voidBg.ignoresSafeArea()

                VStack(alignment: .leading, spacing: 16) {
                    Text("Set a password to lock this note with AES-256-GCM. You'll need it every time you open it.")
                        .font(.subheadline)
                        .foregroundColor(CipherColors.subtle)

                    SecureField("Password", text: $password)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(14)
                        .background(CipherColors.raisedBg)
                        .foregroundColor(CipherColors.heading)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(CipherColors.borderColor, lineWidth: 1)
                        )
                        .accessibilityIdentifier("encrypt_password_field")

                    SecureField("Confirm Password", text: $confirmPassword)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(14)
                        .background(CipherColors.raisedBg)
                        .foregroundColor(CipherColors.heading)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(CipherColors.borderColor, lineWidth: 1)
                        )
                        .accessibilityIdentifier("encrypt_confirm_field")

                    if isBiometricAvailable {
                        Button {
                            enableBiometric.toggle()
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: enableBiometric ? "checkmark.square.fill" : "square")
                                    .foregroundColor(enableBiometric ? CipherColors.accent : CipherColors.subtle)
                                Text("Unlock with Biometrics")
                                    .font(.subheadline)
                                    .foregroundColor(CipherColors.heading)
                                Spacer()
                            }
                            .padding(.vertical, 4)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("encrypt_biometric_toggle")
                    }

                    Spacer()

                    Button {
                        let capturedPassword = password
                        let capturedBiometric = enableBiometric
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                            onEncrypt(capturedPassword, capturedBiometric)
                        }
                    } label: {
                        Text("Encrypt")
                            .font(.headline)
                            .foregroundColor(CipherColors.voidBg)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(canSubmit ? CipherColors.accent : CipherColors.muted)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .disabled(!canSubmit)
                    .accessibilityIdentifier("encrypt_confirm_button")
                }
                .padding(20)
            }
            .navigationTitle("Encrypt Note")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                    .foregroundColor(CipherColors.subtle)
                    .accessibilityIdentifier("encrypt_cancel_button")
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
