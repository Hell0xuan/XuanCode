import CryptoKit
import Foundation

/// 单比特变化记录。
public struct BitChange: Identifiable, Equatable, Codable, Sendable {
    public var id: Int { bitIndex }
    public let bitIndex: Int
    public let oldBit: Bool
    public let newBit: Bool

    public init(bitIndex: Int, oldBit: Bool, newBit: Bool) {
        self.bitIndex = bitIndex
        self.oldBit = oldBit
        self.newBit = newBit
    }
}

/// 逐字节差异条目。
public struct ByteDiffEntry: Identifiable, Equatable, Codable, Sendable {
    public var id: String {
        "\(datagroup)-\(byteOffset)"
    }
    public let datagroup: UInt16
    public let byteOffset: Int
    public let oldValue: UInt8
    public let newValue: UInt8
    public let bitChanges: [BitChange]
    public let relatedParameterNames: [String]

    public init(
        datagroup: UInt16,
        byteOffset: Int,
        oldValue: UInt8,
        newValue: UInt8,
        bitChanges: [BitChange],
        relatedParameterNames: [String] = []
    ) {
        self.datagroup = datagroup
        self.byteOffset = byteOffset
        self.oldValue = oldValue
        self.newValue = newValue
        self.bitChanges = bitChanges
        self.relatedParameterNames = relatedParameterNames
    }

    public var hexDataGroup: String { String(format: "0x%04X", datagroup) }
    public var hexOldValue: String { String(format: "0x%02X", oldValue) }
    public var hexNewValue: String { String(format: "0x%02X", newValue) }
}

/// ECU 编码备份（带 SHA-256 完整性校验）。
public struct ECUBackup: Identifiable, Equatable, Codable, Sendable {
    public let id: UUID
    public let createdAt: Date
    public let vehicleVIN: String
    public let iLevel: String
    public let ecuShortName: String
    public let ecuAddress: UInt16
    public let cafd: CAFDSignature
    public let dataGroups: [DataGroupSnapshot]
    public let sha256Checksum: String
    public let isDemoData: Bool
    public let note: String

    public init(
        id: UUID = UUID(),
        createdAt: Date = Date(),
        vehicleVIN: String,
        iLevel: String,
        ecuShortName: String,
        ecuAddress: UInt16,
        cafd: CAFDSignature,
        dataGroups: [DataGroupSnapshot],
        sha256Checksum: String? = nil,
        isDemoData: Bool,
        note: String = ""
    ) {
        self.id = id
        self.createdAt = createdAt
        self.vehicleVIN = vehicleVIN
        self.iLevel = iLevel
        self.ecuShortName = ecuShortName
        self.ecuAddress = ecuAddress
        self.cafd = cafd
        self.dataGroups = dataGroups
        self.sha256Checksum = sha256Checksum ?? Self.computeChecksum(dataGroups: dataGroups)
        self.isDemoData = isDemoData
        self.note = note
    }

    /// 对所有数据组 ID 与原始字节做确定性 SHA-256 校验。
    public static func computeChecksum(dataGroups: [DataGroupSnapshot]) -> String {
        var hasher = SHA256()
        let sorted = dataGroups.sorted { $0.id < $1.id }
        for group in sorted {
            var idBE = group.id.bigEndian
            withUnsafeBytes(of: &idBE) { hasher.update(bufferPointer: $0) }
            var lengthBE = UInt32(group.bytes.count).bigEndian
            withUnsafeBytes(of: &lengthBE) { hasher.update(bufferPointer: $0) }
            hasher.update(data: Data(group.bytes))
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    public func verifyIntegrity() -> Bool {
        Self.computeChecksum(dataGroups: dataGroups) == sha256Checksum
    }

    public var shortChecksum: String {
        String(sha256Checksum.prefix(12))
    }
}

public enum BackupStoreError: LocalizedError, Sendable {
    case backupNotFound(UUID)
    case corruptedChecksum(UUID)
    case ioFailed(String)

    public var errorDescription: String? {
        switch self {
        case .backupNotFound(let id):
            return "未找到备份记录：\(id.uuidString)"
        case .corruptedChecksum(let id):
            return "备份校验失败（SHA-256 不匹配）：\(id.uuidString)"
        case .ioFailed(let message):
            return "备份读写失败：\(message)"
        }
    }
}

/// 备份持久化抽象接口。
public protocol BackupStoreProtocol: Sendable {
    func save(_ backup: ECUBackup) async throws
    func listBackups(forECU shortName: String?) async throws -> [ECUBackup]
    func load(id: UUID) async throws -> ECUBackup
    func delete(id: UUID) async throws
    func exportJSON(for backup: ECUBackup) throws -> Data
}

/// 基于本地 JSON 文件的备份仓库。
public actor FileBackupStore: BackupStoreProtocol {
    public let directoryURL: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(directoryURL: URL) {
        self.directoryURL = directoryURL

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        self.encoder = encoder

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self.decoder = decoder
    }

    private func ensureDirectory() throws {
        do {
            try FileManager.default.createDirectory(
                at: directoryURL,
                withIntermediateDirectories: true
            )
        } catch {
            throw BackupStoreError.ioFailed(error.localizedDescription)
        }
    }

    private func fileURL(for id: UUID) -> URL {
        directoryURL.appendingPathComponent("backup-\(id.uuidString).json")
    }

    public func save(_ backup: ECUBackup) async throws {
        try ensureDirectory()
        do {
            let data = try encoder.encode(backup)
            try data.write(to: fileURL(for: backup.id), options: .atomic)
        } catch {
            throw BackupStoreError.ioFailed(error.localizedDescription)
        }
    }

    public func listBackups(forECU shortName: String? = nil) async throws -> [ECUBackup] {
        try ensureDirectory()
        let fm = FileManager.default
        let files: [URL]
        do {
            files = try fm.contentsOfDirectory(
                at: directoryURL,
                includingPropertiesForKeys: nil
            ).filter { $0.pathExtension.lowercased() == "json" && $0.lastPathComponent.hasPrefix("backup-") }
        } catch {
            throw BackupStoreError.ioFailed(error.localizedDescription)
        }

        var items: [ECUBackup] = []
        for url in files {
            if let data = try? Data(contentsOf: url),
               let backup = try? decoder.decode(ECUBackup.self, from: data) {
                if let shortName, backup.ecuShortName != shortName {
                    continue
                }
                items.append(backup)
            }
        }
        return items.sorted { $0.createdAt > $1.createdAt }
    }

    public func load(id: UUID) async throws -> ECUBackup {
        let url = fileURL(for: id)
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw BackupStoreError.backupNotFound(id)
        }
        let backup: ECUBackup
        do {
            let data = try Data(contentsOf: url)
            backup = try decoder.decode(ECUBackup.self, from: data)
        } catch {
            throw BackupStoreError.ioFailed(error.localizedDescription)
        }
        guard backup.verifyIntegrity() else {
            throw BackupStoreError.corruptedChecksum(id)
        }
        return backup
    }

    public func delete(id: UUID) async throws {
        let url = fileURL(for: id)
        guard FileManager.default.fileExists(atPath: url.path) else {
            return
        }
        do {
            try FileManager.default.removeItem(at: url)
        } catch {
            throw BackupStoreError.ioFailed(error.localizedDescription)
        }
    }

    nonisolated public func exportJSON(for backup: ECUBackup) throws -> Data {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        return try enc.encode(backup)
    }
}
