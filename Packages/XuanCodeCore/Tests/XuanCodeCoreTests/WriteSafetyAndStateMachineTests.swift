import XCTest
@testable import XuanCodeCore

final class WriteSafetyAndStateMachineTests: XCTestCase {
    private func makeTempStore() -> (FileBackupStore, URL) {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("xuancode-sm-\(UUID().uuidString)")
        return (FileBackupStore(directoryURL: url), url)
    }

    func testRejectsCAFDVersionMismatch() {
        let ecu = DemoVehicleFixture.makeDemoECUs().first { $0.shortName == "BDC_BODY3" }!
        let wrongRuleSet = ECUCodingRuleSet(
            id: "mismatch",
            ecu: ecu.shortName,
            cafdId: ecu.cafd.id,
            cafdVersion: "999.999.999",
            parameters: []
        )
        let diff = [ByteDiffEntry(datagroup: 0x3000, byteOffset: 0, oldValue: 0x01, newValue: 0x00, bitChanges: [])]
        let decision = WriteSafetyGuard.evaluate(
            ecu: ecu,
            ruleSet: wrongRuleSet,
            diffs: diff,
            mode: .dryRunDemo,
            transportAllowsWrite: true,
            preconditions: .demoReady
        )
        XCTAssertFalse(decision.isAllowed)
        XCTAssertTrue(
            decision.reasons.contains(.cafdVersionMismatch(expected: "999.999.999", actual: ecu.cafd.version))
        )
    }

    func testRejectsSignedOrLockedECUAndSafetyCriticalECU() {
        let ecus = DemoVehicleFixture.makeDemoECUs()
        let dme = ecus.first { $0.shortName == "DME_B48" }!
        let acsm = ecus.first { $0.shortName == "ACSM5" }!
        let diff = [ByteDiffEntry(datagroup: 0x3100, byteOffset: 0, oldValue: 0xA5, newValue: 0xA4, bitChanges: [])]

        let dmeDecision = WriteSafetyGuard.evaluate(
            ecu: dme,
            ruleSet: nil,
            diffs: diff,
            mode: .dryRunDemo,
            transportAllowsWrite: true,
            preconditions: .demoReady
        )
        XCTAssertFalse(dmeDecision.isAllowed)
        XCTAssertTrue(dmeDecision.reasons.contains {
            if case .ecuSignedOrLocked = $0 { return true }
            return false
        })

        let acsmDiff = [ByteDiffEntry(datagroup: 0x3200, byteOffset: 0, oldValue: 0xFF, newValue: 0xFE, bitChanges: [])]
        let acsmDecision = WriteSafetyGuard.evaluate(
            ecu: acsm,
            ruleSet: nil,
            diffs: acsmDiff,
            mode: .dryRunDemo,
            transportAllowsWrite: true,
            preconditions: .demoReady
        )
        XCTAssertFalse(acsmDecision.isAllowed)
        XCTAssertTrue(acsmDecision.reasons.contains(.safetyCriticalECUBlocked(ecu: "ACSM5")))
    }

    func testLiveVehicleWriteHardDisabledInPhase1() async throws {
        let enet = ENETTransport()
        XCTAssertFalse(enet.allowsWriteOperations)
        XCTAssertFalse(enet.isDemoTransport)

        let ble = BLEOBDTransportPlaceholder()
        XCTAssertFalse(ble.allowsWriteOperations)
        XCTAssertFalse(ble.isDemoTransport)

        do {
            try await enet.dryRunWriteCodingData(ecuAddress: 0x40, dataGroups: [])
            XCTFail("ENETTransport must reject writes in Phase 1")
        } catch {
            XCTAssertEqual(error as? TransportError, .liveWriteDisabledInPhase1)
        }

        do {
            try await enet.dryRunResetECU(ecuAddress: 0x40, resetType: .softReset)
            XCTFail("ENETTransport must reject ECU reset in Phase 1")
        } catch {
            XCTAssertEqual(error as? TransportError, .liveWriteDisabledInPhase1)
        }

        do {
            _ = try await enet.sendReadOnlyUDS(targetAddress: 0x40, request: .writeDataByIdentifier(did: 0x3000, data: Data([0x01])))
            XCTFail("ENETTransport sendReadOnlyUDS must reject 0x2E")
        } catch {
            XCTAssertEqual(error as? TransportError, .liveWriteDisabledInPhase1)
        }

        do {
            try await ble.dryRunWriteCodingData(ecuAddress: 0x40, dataGroups: [])
            XCTFail("BLE placeholder must reject writes in Phase 1")
        } catch {
            XCTAssertEqual(error as? TransportError, .liveWriteDisabledInPhase1)
        }
    }

    func testDryRunStateMachineHappyPath() async throws {
        let (store, tempURL) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: tempURL) }

        let transport = DemoTransport()
        _ = try await transport.connect()
        let ecus = try await transport.scanECUs()
        let bdc = ecus.first { $0.shortName == "BDC_BODY3" }!
        let db = DemoCodingDatabase.makeDefault()
        let ruleSet = db.ecuRuleSets.first { $0.ecu == "BDC_BODY3" }!

        var target = bdc.dataGroups
        target[0].bytes = try BitMaskEngine.updateBytes(target[0].bytes, offset: 0, mask: 0x01, value: 0x00)
        let diffs = BitMaskEngine.diffDataGroups(original: bdc.dataGroups, modified: target, parameters: ruleSet.parameters)

        let plan = WritePlan(
            ecu: bdc,
            ruleSet: ruleSet,
            originalDataGroups: bdc.dataGroups,
            targetDataGroups: target,
            diffs: diffs,
            mode: .dryRunDemo,
            vehicleVIN: DemoVehicleFixture.demoIdentity.vin,
            iLevel: DemoVehicleFixture.demoIdentity.iLevel.current
        )

        let sm = WriteStateMachine()
        let session = try await sm.prepareDryRun(
            plan: plan,
            transport: transport,
            backupStore: store,
            preconditions: .demoReady
        )
        XCTAssertTrue(session.backup.verifyIntegrity())

        let outcome = await sm.confirmAndExecuteDryRun(session: session, transport: transport)
        XCTAssertEqual(outcome.finalPhase, .completed)
        XCTAssertFalse(outcome.restoredAfterFailure)

        let after = try await transport.readCodingData(ecuAddress: bdc.logicalAddress)
        XCTAssertEqual(after, target)
    }

    func testDryRunStateMachineAutoRollbackOnReadbackMismatch() async throws {
        let (store, tempURL) = makeTempStore()
        defer { try? FileManager.default.removeItem(at: tempURL) }

        let transport = DemoTransport()
        _ = try await transport.connect()
        let ecus = try await transport.scanECUs()
        let bdc = ecus.first { $0.shortName == "BDC_BODY3" }!

        var target = bdc.dataGroups
        target[0].bytes[0] ^= 0x01
        let diffs = BitMaskEngine.diffDataGroups(original: bdc.dataGroups, modified: target)

        let plan = WritePlan(
            ecu: bdc,
            ruleSet: nil,
            originalDataGroups: bdc.dataGroups,
            targetDataGroups: target,
            diffs: diffs,
            mode: .dryRunDemo,
            vehicleVIN: DemoVehicleFixture.demoIdentity.vin,
            iLevel: DemoVehicleFixture.demoIdentity.iLevel.current
        )

        let sm = WriteStateMachine()
        let session = try await sm.prepareDryRun(
            plan: plan,
            transport: transport,
            backupStore: store,
            preconditions: .demoReady
        )

        let outcome = await sm.confirmAndExecuteDryRun(
            session: session,
            transport: transport,
            simulateReadbackMismatch: true
        )
        XCTAssertEqual(outcome.finalPhase, .rolledBack)
        XCTAssertTrue(outcome.restoredAfterFailure)

        let restored = try await transport.readCodingData(ecuAddress: bdc.logicalAddress)
        XCTAssertEqual(restored, bdc.dataGroups)
    }
}
