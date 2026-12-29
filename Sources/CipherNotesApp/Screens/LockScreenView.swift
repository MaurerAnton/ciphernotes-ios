// SPDX-License-Identifier: AGPL-3.0-only

import SwiftUI
import CipherNotesCore

/// Upstream: `MainActivity.kt` `LockScreen` composable (PIN keypad + biometric trigger)
/// combined with `LockScreen.kt`.
public struct LockScreenView: View {
    public let correctPin: String?
    public let biometricEnabled: Bool
    public let onUnlockRequest: () -> Void
    public let onAuthenticated: () -> Void

    @State private var enteredPin: String = ""
    @State private var didTriggerBiometric = false

    public init(
        correctPin: String?,
        biometricEnabled: Bool,
        onUnlockRequest: @escaping () -> Void,
        onAuthenticated: @escaping () -> Void
    ) {
        self.correctPin = correctPin
        self.biometricEnabled = biometricEnabled
        self.onUnlockRequest = onUnlockRequest
        self.onAuthenticated = onAuthenticated
    }

    private let rows: [[String]] = [
        ["1", "2", "3"],
        ["4", "5", "6"],
        ["7", "8", "9"],
        ["", "0", "C"]
    ]

    public var body: some View {
        ZStack {
            CipherColors.voidBg.ignoresSafeArea()

            VStack(spacing: 24) {
                Spacer()

                VStack(spacing: 16) {
                    Button {
                        if biometricEnabled {
                            onUnlockRequest()
                        }
                    } label: {
                        Image(systemName: "touchid")
                            .font(.system(size: 54))
                            .foregroundColor(biometricEnabled ? CipherColors.accent : CipherColors.accent.opacity(0.25))
                            .frame(width: 84, height: 84)
                    }
                    .buttonStyle(.plain)
                    .disabled(!biometricEnabled)
                    .accessibilityLabel("Biometric Lock")
                    .accessibilityIdentifier("app_lock_biometric_icon")

                    Text("CipherNotes Locked")
                        .font(.title2.weight(.bold))
                        .foregroundColor(CipherColors.heading)
                        .accessibilityIdentifier("app_lock_title")

                    HStack(spacing: 16) {
                        ForEach(0..<4, id: \.self) { index in
                            let filled = index < enteredPin.count
                            Circle()
                                .fill(filled ? CipherColors.accent : CipherColors.accent.opacity(0.15))
                                .frame(width: 16, height: 16)
                                .overlay(
                                    Circle()
                                        .stroke(filled ? Color.clear : CipherColors.accent, lineWidth: 1)
                                )
                        }
                    }
                    .padding(.top, 8)
                }

                Spacer()

                VStack(spacing: 14) {
                    ForEach(rows, id: \.self) { row in
                        HStack(spacing: 24) {
                            ForEach(row, id: \.self) { digit in
                                if digit.isEmpty {
                                    Color.clear.frame(width: 64, height: 64)
                                } else {
                                    Button {
                                        handleDigit(digit)
                                    } label: {
                                        Text(digit)
                                            .font(.title2.weight(.semibold))
                                            .foregroundColor(CipherColors.heading)
                                            .frame(width: 64, height: 64)
                                            .background(CipherColors.raisedBg)
                                            .clipShape(Circle())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityIdentifier("pin_key_\(digit)")
                                }
                            }
                        }
                    }
                }

                if biometricEnabled {
                    Button {
                        onUnlockRequest()
                    } label: {
                        Text("Use Biometrics")
                            .font(.subheadline.weight(.medium))
                            .foregroundColor(CipherColors.accent)
                    }
                    .accessibilityIdentifier("app_lock_use_biometrics_button")
                } else {
                    Spacer().frame(height: 44)
                }

                Spacer(minLength: 16)
            }
            .padding(24)
        }
        .onAppear {
            if biometricEnabled && !didTriggerBiometric {
                didTriggerBiometric = true
                onUnlockRequest()
            }
        }
    }

    private func handleDigit(_ digit: String) {
        if digit == "C" {
            if !enteredPin.isEmpty {
                enteredPin.removeLast()
            }
            return
        }
        guard enteredPin.count < 4 else { return }
        enteredPin.append(digit)
        if enteredPin.count == 4 {
            if correctPin == nil || enteredPin == correctPin {
                enteredPin = ""
                onAuthenticated()
            } else {
                enteredPin = ""
            }
        }
    }
}
