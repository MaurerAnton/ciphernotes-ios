// SPDX-License-Identifier: AGPL-3.0-only

import XCTest
@testable import CipherNotesCore

final class CryptoManagerTests: XCTestCase {
    private var keychain: InMemoryKeychainStore!
    private var crypto: CryptoManager!

    override func setUp() {
        super.setUp()
        keychain = InMemoryKeychainStore()
        crypto = CryptoManager(keychain: keychain)
    }

    func testEncryptAndDecryptRoundTrip() throws {
        let plaintext = "Secret note content with unicode: café, 日本語, 🔐"
        let password = "StrongPassword!2026"

        let ciphertext = try crypto.encrypt(plaintext: plaintext, password: password)
        XCTAssertNotEqual(ciphertext, plaintext)
        XCTAssertFalse(ciphertext.contains("Secret"))

        let decrypted = try crypto.decrypt(cipherB64: ciphertext, password: password)
        XCTAssertEqual(decrypted, plaintext)
    }

    func testEncryptProducesUniqueSaltAndIVEachCall() throws {
        let first = try crypto.encrypt(plaintext: "same message", password: "same-password")
        let second = try crypto.encrypt(plaintext: "same message", password: "same-password")

        XCTAssertNotEqual(first, second)

        let combined1 = try XCTUnwrap(Data(base64Encoded: first))
        let combined2 = try XCTUnwrap(Data(base64Encoded: second))
        XCTAssertEqual(combined1.count, combined2.count)

        let salt1 = combined1.prefix(CryptoManager.saltLength)
        let salt2 = combined2.prefix(CryptoManager.saltLength)
        XCTAssertNotEqual(salt1, salt2)

        let ivStart = CryptoManager.saltLength
        let iv1 = combined1.subdata(in: ivStart..<(ivStart + CryptoManager.ivLength))
        let iv2 = combined2.subdata(in: ivStart..<(ivStart + CryptoManager.ivLength))
        XCTAssertNotEqual(iv1, iv2)
    }

    func testDecryptWithWrongPasswordThrows() throws {
        let ciphertext = try crypto.encrypt(plaintext: "top secret", password: "correct")
        XCTAssertThrowsError(try crypto.decrypt(cipherB64: ciphertext, password: "wrong")) { error in
            XCTAssertEqual(error as? CryptoError, .decryptionFailed)
        }
    }

    func testDecryptMalformedBase64ThrowsInvalidFormat() {
        XCTAssertThrowsError(try crypto.decrypt(cipherB64: "!!!not-base64!!!", password: "any")) { error in
            XCTAssertEqual(error as? CryptoError, .invalidCiphertextFormat)
        }
    }

    func testDecryptTruncatedPayloadThrowsInvalidFormat() throws {
        let shortData = Data(repeating: 0xAA, count: 20)
        XCTAssertThrowsError(try crypto.decrypt(cipherB64: shortData.base64EncodedString(), password: "any")) { error in
            XCTAssertEqual(error as? CryptoError, .invalidCiphertextFormat)
        }
    }

    func testWireFormatHeaderSaltIVTagLengths() throws {
        let ciphertext = try crypto.encrypt(plaintext: "a", password: "pw")
        let combined = try XCTUnwrap(Data(base64Encoded: ciphertext))
        // 16 salt + 12 iv + 1 plaintext byte + 16 gcm tag = 45 bytes
        XCTAssertEqual(combined.count, CryptoManager.saltLength + CryptoManager.ivLength + 1 + CryptoManager.gcmTagLength)
    }

    func testDeterministicVectorWithFixedSaltAndIV() throws {
        let salt = Data((0..<16).map { UInt8($0) })
        let iv = Data((0..<12).map { UInt8(0x10 + $0) })
        let key1 = try crypto.deriveKey(password: "vector-pass", salt: salt, iterations: 16, keyByteLength: 32)
        let key2 = try crypto.deriveKey(password: "vector-pass", salt: salt, iterations: 16, keyByteLength: 32)
        XCTAssertEqual(key1.withUnsafeBytes { Data($0) }, key2.withUnsafeBytes { Data($0) })

        let differentSalt = Data((0..<16).map { UInt8(0xFF - $0) })
        let key3 = try crypto.deriveKey(password: "vector-pass", salt: differentSalt, iterations: 16, keyByteLength: 32)
        XCTAssertNotEqual(key1.withUnsafeBytes { Data($0) }, key3.withUnsafeBytes { Data($0) })
    }

    func testBiometricPasswordStorageLifecycle() throws {
        let noteId = "note-123"
        XCTAssertFalse(crypto.hasBiometricPassword(noteId: noteId))
        XCTAssertNil(crypto.getPasswordFromBiometric(noteId: noteId))

        crypto.savePasswordForBiometric(noteId: noteId, password: "vault-password")
        XCTAssertTrue(crypto.hasBiometricPassword(noteId: noteId))
        XCTAssertEqual(crypto.getPasswordFromBiometric(noteId: noteId), "vault-password")

        crypto.savePasswordForBiometric(noteId: noteId, password: "updated-password")
        XCTAssertEqual(crypto.getPasswordFromBiometric(noteId: noteId), "updated-password")

        crypto.removeBiometricPassword(noteId: noteId)
        XCTAssertFalse(crypto.hasBiometricPassword(noteId: noteId))
        XCTAssertNil(crypto.getPasswordFromBiometric(noteId: noteId))
    }

    func testRandomBytesLengths() {
        XCTAssertEqual(CryptoManager.randomBytes(count: 16).count, 16)
        XCTAssertEqual(CryptoManager.randomBytes(count: 12).count, 12)
        XCTAssertEqual(CryptoManager.randomBytes(count: 32).count, 32)
    }
}
