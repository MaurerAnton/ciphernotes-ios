// SPDX-License-Identifier: AGPL-3.0-only

import CommonCrypto
import CryptoKit
import Foundation
import Security

/// Errors thrown by cryptographic operations.
public enum CryptoError: Error, Equatable, LocalizedError {
    case invalidKeyLength
    case keyDerivationFailed(Int32)
    case invalidCiphertextFormat
    case decryptionFailed
    case invalidPlaintextEncoding

    public var errorDescription: String? {
        switch self {
        case .invalidKeyLength:
            return "Invalid derived key length."
        case .keyDerivationFailed(let status):
            return "PBKDF2 key derivation failed (status \(status))."
        case .invalidCiphertextFormat:
            return "Ciphertext is malformed or truncated."
        case .decryptionFailed:
            return "Decryption failed. Wrong password or corrupted ciphertext."
        case .invalidPlaintextEncoding:
            return "Decrypted payload is not valid UTF-8 text."
        }
    }
}

/// Abstraction over Keychain storage so unit tests and simulator runs can operate deterministically.
public protocol KeychainStoring: AnyObject {
    func setData(_ data: Data, service: String, account: String) -> Bool
    func getData(service: String, account: String) -> Data?
    func removeData(service: String, account: String)
    func contains(service: String, account: String) -> Bool
}

/// Production Keychain store backed by Security framework generic password items.
/// Falls back to UserDefaults only when simulator unsigned entitlements reject Keychain access (-34018).
public final class SystemKeychainStore: KeychainStoring {
    private let fallbackPrefix = "com.maureranton.ciphernotes.keychain_fallback."

    public init() {}

    public func setData(_ data: Data, service: String, account: String) -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]

        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]

        let updateStatus = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if updateStatus == errSecSuccess {
            return true
        }

        var addQuery = query
        addQuery[kSecValueData as String] = data
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
        if addStatus == errSecSuccess {
            return true
        }

        if addStatus == errSecMissingEntitlement || addStatus == -34018 {
            UserDefaults.standard.set(data, forKey: fallbackPrefix + service + "." + account)
            return true
        }
        return false
    }

    public func getData(service: String, account: String) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecSuccess, let data = result as? Data {
            return data
        }
        return UserDefaults.standard.data(forKey: fallbackPrefix + service + "." + account)
    }

    public func removeData(service: String, account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
        UserDefaults.standard.removeObject(forKey: fallbackPrefix + service + "." + account)
    }

    public func contains(service: String, account: String) -> Bool {
        getData(service: service, account: account) != nil
    }
}

/// Thread-safe in-memory keychain store for deterministic testing.
public final class InMemoryKeychainStore: KeychainStoring {
    private let lock = NSLock()
    private var storage: [String: Data] = [:]

    public init() {}

    private func key(service: String, account: String) -> String {
        "\(service)::\(account)"
    }

    public func setData(_ data: Data, service: String, account: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        storage[key(service: service, account: account)] = data
        return true
    }

    public func getData(service: String, account: String) -> Data? {
        lock.lock()
        defer { lock.unlock() }
        return storage[key(service: service, account: account)]
    }

    public func removeData(service: String, account: String) {
        lock.lock()
        defer { lock.unlock() }
        storage.removeValue(forKey: key(service: service, account: account))
    }

    public func contains(service: String, account: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return storage[key(service: service, account: account)] != nil
    }
}

/// Upstream: `dev.cipher.notes.crypto.CryptoManager`
/// AES-256-GCM with PBKDF2-HMAC-SHA256 (200,000 iterations), wire-compatible with Android:
/// Base64(salt[16] || iv[12] || ciphertext || tag[16]).
public final class CryptoManager {
    public static let saltLength = 16
    public static let ivLength = 12
    public static let gcmTagLength = 16
    public static let pbkdf2Iterations = 200_000
    public static let pbkdf2KeyLengthBytes = 32

    private static let keychainService = "dev.cipher.notes.biometric_passwords"
    private static let passAccountPrefix = "pass_"

    private let keychain: KeychainStoring

    public init(keychain: KeychainStoring = SystemKeychainStore()) {
        self.keychain = keychain
    }

    /// Encrypts plaintext UTF-8 string using the upstream default 200,000 PBKDF2 iterations.
    public func encrypt(plaintext: String, password: String) throws -> String {
        let plainBytes = Data(plaintext.utf8)
        let combined = try encryptRawData(plainBytes, password: password, iterations: Self.pbkdf2Iterations)
        return combined.base64EncodedString()
    }

    /// Decrypts Base64(salt || iv || ciphertext || tag) using upstream default 200,000 PBKDF2 iterations.
    public func decrypt(cipherB64: String, password: String) throws -> String {
        guard let combined = Data(base64Encoded: cipherB64, options: []) else {
            throw CryptoError.invalidCiphertextFormat
        }
        let plainBytes = try decryptRawData(
            combined,
            password: password,
            iterations: Self.pbkdf2Iterations
        )
        guard let plaintext = String(data: plainBytes, encoding: .utf8) else {
            throw CryptoError.invalidPlaintextEncoding
        }
        return plaintext
    }

    /// Low-level raw byte encryption producing salt(16) || iv(12) || ciphertext || tag(16).
    public func encryptRawData(
        _ plaintext: Data,
        password: String,
        iterations: Int = CryptoManager.pbkdf2Iterations
    ) throws -> Data {
        let salt = Self.randomBytes(count: Self.saltLength)
        let iv = Self.randomBytes(count: Self.ivLength)
        let key = try deriveKey(password: password, salt: salt, iterations: iterations, keyByteLength: Self.pbkdf2KeyLengthBytes)
        let nonce = try AES.GCM.Nonce(data: iv)
        let sealedBox = try AES.GCM.seal(plaintext, using: key, nonce: nonce)
        var combined = Data()
        combined.reserveCapacity(Self.saltLength + Self.ivLength + sealedBox.ciphertext.count + sealedBox.tag.count)
        combined.append(salt)
        combined.append(iv)
        combined.append(sealedBox.ciphertext)
        combined.append(sealedBox.tag)
        return combined
    }

    /// Low-level raw byte decryption accepting salt(16) || iv(12) || ciphertext || tag(16).
    public func decryptRawData(
        _ combined: Data,
        password: String,
        iterations: Int = CryptoManager.pbkdf2Iterations
    ) throws -> Data {
        let minimumLength = Self.saltLength + Self.ivLength + Self.gcmTagLength
        guard combined.count >= minimumLength else {
            throw CryptoError.invalidCiphertextFormat
        }

        let salt = combined.subdata(in: 0..<Self.saltLength)
        let iv = combined.subdata(in: Self.saltLength..<(Self.saltLength + Self.ivLength))
        let tagStart = combined.count - Self.gcmTagLength
        let ciphertext = combined.subdata(in: (Self.saltLength + Self.ivLength)..<tagStart)
        let tag = combined.subdata(in: tagStart..<combined.count)

        let key = try deriveKey(password: password, salt: salt, iterations: iterations, keyByteLength: Self.pbkdf2KeyLengthBytes)
        let nonce = try AES.GCM.Nonce(data: iv)
        let sealedBox = try AES.GCM.SealedBox(nonce: nonce, ciphertext: ciphertext, tag: tag)
        do {
            return try AES.GCM.open(sealedBox, using: key)
        } catch {
            throw CryptoError.decryptionFailed
        }
    }

    /// Derives an AES-256 SymmetricKey via PBKDF2-HMAC-SHA256.
    public func deriveKey(
        password: String,
        salt: Data,
        iterations: Int = CryptoManager.pbkdf2Iterations,
        keyByteLength: Int = CryptoManager.pbkdf2KeyLengthBytes
    ) throws -> SymmetricKey {
        guard keyByteLength > 0 else {
            throw CryptoError.invalidKeyLength
        }
        var derived = [UInt8](repeating: 0, count: keyByteLength)
        let status: Int32 = password.withCString { passwordPtr in
            salt.withUnsafeBytes { saltPtr in
                let saltBase = saltPtr.bindMemory(to: UInt8.self).baseAddress
                return CCKeyDerivationPBKDF(
                    CCPBKDFAlgorithm(kCCPBKDF2),
                    passwordPtr,
                    strlen(passwordPtr),
                    saltBase,
                    salt.count,
                    CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                    UInt32(iterations),
                    &derived,
                    derived.count
                )
            }
        }
        guard status == kCCSuccess else {
            throw CryptoError.keyDerivationFailed(status)
        }
        return SymmetricKey(data: Data(derived))
    }

    // MARK: - Biometric-stored passwords (upstream: EncryptedSharedPreferences note password cache)

    public func savePasswordForBiometric(noteId: String, password: String) {
        let data = Data(password.utf8)
        _ = keychain.setData(data, service: Self.keychainService, account: Self.passAccountPrefix + noteId)
    }

    public func getPasswordFromBiometric(noteId: String) -> String? {
        guard let data = keychain.getData(service: Self.keychainService, account: Self.passAccountPrefix + noteId) else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    public func removeBiometricPassword(noteId: String) {
        keychain.removeData(service: Self.keychainService, account: Self.passAccountPrefix + noteId)
    }

    public func hasBiometricPassword(noteId: String) -> Bool {
        keychain.contains(service: Self.keychainService, account: Self.passAccountPrefix + noteId)
    }

    // MARK: - Helpers

    public static func randomBytes(count: Int) -> Data {
        var bytes = [UInt8](repeating: 0, count: count)
        let status = SecRandomCopyBytes(kSecRandomDefault, count, &bytes)
        if status != errSecSuccess {
            for idx in 0..<count {
                bytes[idx] = UInt8.random(in: 0...255)
            }
        }
        return Data(bytes)
    }
}
