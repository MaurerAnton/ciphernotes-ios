// SPDX-License-Identifier: AGPL-3.0-only

import Foundation
import LocalAuthentication

/// Upstream: `dev.cipher.notes.crypto.BiometricHelper`
public enum BiometricHelper {
    public static func isBiometricAvailable() -> Bool {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            return false
        }
        return true
    }

    public static func biometricKindDescription() -> String {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            return "Not available"
        }
        switch context.biometryType {
        case .faceID:
            return "Face ID"
        case .touchID:
            return "Touch ID"
        case .opticID:
            return "Optic ID"
        case .none:
            return "Biometrics"
        @unknown default:
            return "Biometrics"
        }
    }
}

/// Abstraction over LocalAuthentication prompt so ViewModels can be unit tested without hardware prompts.
public protocol BiometricAuthenticating: AnyObject {
    func canAuthenticate() -> Bool
    func authenticate(
        title: String,
        subtitle: String,
        fallbackButtonTitle: String,
        completion: @escaping (Bool, String?) -> Void
    )
}

/// Production LocalAuthentication implementation.
public final class BiometricPromptManager: BiometricAuthenticating {
    public init() {}

    public func canAuthenticate() -> Bool {
        BiometricHelper.isBiometricAvailable()
    }

    public func authenticate(
        title: String = "Biometric Authentication",
        subtitle: String = "Confirm your identity to continue",
        fallbackButtonTitle: String = "Use Password",
        completion: @escaping (Bool, String?) -> Void
    ) {
        let context = LAContext()
        context.localizedFallbackTitle = fallbackButtonTitle
        var policyError: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &policyError) else {
            let message = policyError?.localizedDescription ?? "Biometric authentication is not available."
            DispatchQueue.main.async {
                completion(false, message)
            }
            return
        }

        context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "\(title) — \(subtitle)") { success, error in
            DispatchQueue.main.async {
                if success {
                    completion(true, nil)
                } else {
                    completion(false, error?.localizedDescription ?? "Authentication failed. Try again.")
                }
            }
        }
    }
}
