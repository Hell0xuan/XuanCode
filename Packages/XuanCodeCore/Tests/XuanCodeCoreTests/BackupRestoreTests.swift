import XCTest
@testable import XuanCodeCore

final class BackupRestoreTests: XCTestCase {
    func testBackupIntegrityAndTamperDetection() {
        let groups = [DataGroupSnapshot(id: 0x3000, name: "DEMO", bytes: [0x01, 0x02, 0x03], isDemoPlaceholder: true)]
        let backup = ECUBackup(
            vehicleVIN: "DEMO0G28LCI330LI0",
            iLevel: "S18A-24-07-530",
            ecuShortName: "BDC_BODY3",
            ecuAddress: 0x40,
            cafd: CAFDSignature(id: "CAFD_DEMO_BDC3_01", version: "001.004.002"),
            dataGroups: groups,
            isDemoData: true
        )
        XCTAssertTrue(backup.verifyIntegrity())

        var tamperedGroups = groups
        tamperedGroups[0].bytes[0] = 0xFF
        let tampered = ECUBackup(
            id: backup.id,
            createdAt: backup.createdAt,
            vehicleVIN: backup.vehicleVIN,
            iLevel: backup.iLevel,
            ecuShortName: backup.ecuShortName,
            ecuAddress: backup.ecuAddress,
            cafd: backup.cafd,
            dataGroups: tamperedGroups,
            sha256Checksum: backup.sha256Checksum,
            isDemoData: true
        )
        XCTAssertFalse(tampered.verifyIntegrity())
    }

    func testFileBackupStoreSaveReloadAndRestore() async throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("xuancode-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = FileBackupStore(directoryURL: tempDir)
        let transport = DemoTransport()
        _ = try await transport.connect()

        let original = try await transport.readCodingData(ecuAddress: 0x40)
        let backup = ECUBackup(
            vehicleVIN: "DEMO0G28LCI330LI0",
            iLevel: "S18A-24-07-530",
            ecuShortName: "BDC_BODY3",
            ecuAddress: 0x40,
            cafd: CAFDSignature(id: "CAFD_DEMO_BDC3_01", version: "001.004.002"),
            dataGroups: original,
            isDemoData: true,
            note: "unit-test"
        )
        try await store.save(backup)

        let listed = try await store.listBackups(forECU: "BDC_BODY3")
        XCTAssertEqual(listed.count, 1)
        let loaded = try await store.load(id: backup.id)
        XCTAssertEqual(loaded.sha256Checksum, backup.sha256Checksum)

        // 修改演示车字节
        var modified = original
        modified[0].bytes[0] ^= 0x01
        try await transport.dryRunWriteCodingData(ecuAddress: 0x40, dataGroups: modified)
        let afterModify = try await transport.readCodingData(ecuAddress: 0x40)
        XCTAssertNotEqual(afterModify, original)

        // 恢复备份并验证逐字节一致
        try await transport.restoreCodingData(ecuAddress: 0x40, dataGroups: loaded.dataGroups)
        let afterRestore = try await transport.readCodingData(ecuAddress: 0x40)
        XCTAssertEqual(afterRestore, original)

        // 导出 JSON 可解码
        let exported = try store.exportJSON(for: backup)
        XCTAssertFalse(exported.isEmpty)
    }
}
