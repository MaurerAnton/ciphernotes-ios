// SPDX-License-Identifier: AGPL-3.0-only

import Foundation

/// Errors thrown during backup encoding/decoding/import/export.
public enum BackupError: Error, Equatable, LocalizedError {
    case passwordRequired
    case incorrectPasswordOrCorrupted
    case invalidJsonFormat

    public var errorDescription: String? {
        switch self {
        case .passwordRequired:
            return "This backup file is password protected."
        case .incorrectPasswordOrCorrupted:
            return "Incorrect password or corrupted file!"
        case .invalidJsonFormat:
            return "Import failed: Invalid JSON file"
        }
    }
}

/// Backup envelope model matching upstream `SettingsViewModel.exportBackup` / `importBackup`:
/// `{ "version": 1, "notes": [ ... ] }`.
public struct BackupEnvelope: Codable, Equatable, Sendable {
    public let version: Int
    public let notes: [BackupNote]

    public init(version: Int = 1, notes: [BackupNote]) {
        self.version = version
        self.notes = notes
    }
}

public struct BackupNote: Codable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let content: String
    public let itemsJson: String
    public let createdAt: Int64
    public let modifiedAt: Int64
    public let encrypted: Bool
    public let ciphertext: String?
    public let type: String

    public init(note: Note) {
        self.id = note.id
        self.title = note.title
        self.content = note.content
        self.itemsJson = note.itemsJson
        self.createdAt = note.createdAt
        self.modifiedAt = note.modifiedAt
        self.encrypted = note.encrypted
        self.ciphertext = note.ciphertext
        self.type = note.type.upstreamRawValue
    }

    public func toNote(nowMillis: Int64 = Int64(Date().timeIntervalSince1970 * 1000)) -> Note {
        Note(
            id: id.isEmpty ? UUID().uuidString : id,
            type: NoteType(upstreamRawValue: type),
            title: title,
            content: content,
            itemsJson: itemsJson.isEmpty ? "[]" : itemsJson,
            encrypted: encrypted,
            ciphertext: ciphertext,
            tags: "",
            createdAt: createdAt == 0 ? nowMillis : createdAt,
            modifiedAt: modifiedAt == 0 ? nowMillis : modifiedAt
        )
    }

    enum CodingKeys: String, CodingKey {
        case id, title, content, itemsJson, createdAt, modifiedAt, encrypted, ciphertext, type
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? container.decode(String.self, forKey: .id)) ?? UUID().uuidString
        self.title = (try? container.decode(String.self, forKey: .title)) ?? ""
        self.content = (try? container.decode(String.self, forKey: .content)) ?? ""
        self.itemsJson = (try? container.decode(String.self, forKey: .itemsJson)) ?? "[]"
        self.createdAt = (try? container.decode(Int64.self, forKey: .createdAt)) ?? 0
        self.modifiedAt = (try? container.decode(Int64.self, forKey: .modifiedAt)) ?? 0
        self.encrypted = (try? container.decode(Bool.self, forKey: .encrypted)) ?? false
        if container.contains(.ciphertext), (try? container.decodeNil(forKey: .ciphertext)) == false {
            self.ciphertext = try? container.decode(String.self, forKey: .ciphertext)
        } else {
            self.ciphertext = nil
        }
        self.type = (try? container.decode(String.self, forKey: .type)) ?? NoteType.text.upstreamRawValue
    }
}

/// Upstream: `SettingsViewModel.encryptData`, `decryptData`, `isCipherFile`, `exportBackup`, `importBackup`.
/// Uses header magic "CIPHER_N" + salt(16) + iv(12) + AES-256-GCM ciphertext + tag(16)
/// with PBKDF2-HMAC-SHA256 (10,000 iterations), binary compatible with upstream Android backups.
public enum BackupCrypto {
    public static let headerMagic = Data("CIPHER_N".utf8)
    public static let saltLength = 16
    public static let ivLength = 12
    public static let pbkdf2Iterations = 10_000

    public static func isCipherFile(_ data: Data) -> Bool {
        guard data.count >= headerMagic.count else { return false }
        return data.prefix(headerMagic.count) == headerMagic
    }

    public static func encodeBackupJSON(notes: [Note]) throws -> Data {
        let envelope = BackupEnvelope(version: 1, notes: notes.map(BackupNote.init(note:)))
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(envelope)
    }

    public static func decodeBackupJSON(_ jsonData: Data) throws -> [Note] {
        guard let object = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any] else {
            throw BackupError.invalidJsonFormat
        }
        let notesArray = object["notes"] as? [[String: Any]] ?? []
        let decoder = JSONDecoder()
        let nowMillis = Int64(Date().timeIntervalSince1970 * 1000)
        var result: [Note] = []
        result.reserveCapacity(notesArray.count)
        for rawNote in notesArray {
            if let noteData = try? JSONSerialization.data(withJSONObject: rawNote),
               let decoded = try? decoder.decode(BackupNote.self, from: noteData) {
                result.append(decoded.toNote(nowMillis: nowMillis))
            }
        }
        return result
    }

    public static func encryptBackup(data: Data, password: String, cryptoManager: CryptoManager = CryptoManager()) throws -> Data {
        let encryptedBody = try cryptoManager.encryptRawData(
            data,
            password: password,
            iterations: pbkdf2Iterations
        )
        var out = Data()
        out.reserveCapacity(headerMagic.count + encryptedBody.count)
        out.append(headerMagic)
        out.append(encryptedBody)
        return out
    }

    public static func decryptBackup(data: Data, password: String, cryptoManager: CryptoManager = CryptoManager()) throws -> Data {
        guard isCipherFile(data) else {
            throw BackupError.incorrectPasswordOrCorrupted
        }
        let body = data.dropFirst(headerMagic.count)
        do {
            return try cryptoManager.decryptRawData(
                Data(body),
                password: password,
                iterations: pbkdf2Iterations
            )
        } catch {
            throw BackupError.incorrectPasswordOrCorrupted
        }
    }

    public static func exportBackupData(notes: [Note], password: String?, cryptoManager: CryptoManager = CryptoManager()) throws -> Data {
        let jsonData = try encodeBackupJSON(notes: notes)
        if let password, !password.isEmpty {
            return try encryptBackup(data: jsonData, password: password, cryptoManager: cryptoManager)
        }
        return jsonData
    }

    public static func importBackupData(data: Data, password: String?, cryptoManager: CryptoManager = CryptoManager()) throws -> [Note] {
        let jsonData: Data
        if isCipherFile(data) {
            guard let password, !password.isEmpty else {
                throw BackupError.passwordRequired
            }
            jsonData = try decryptBackup(data: data, password: password, cryptoManager: cryptoManager)
        } else {
            jsonData = data
        }
        return try decodeBackupJSON(jsonData)
    }
}
