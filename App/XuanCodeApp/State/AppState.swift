import Foundation
import SwiftUI
import XuanCodeCore

/// 应用层连接流程阶段（用于全屏连接页进度展示与失败重试）。
enum ConnectionStage: Equatable {
    case idle
    case probing(String)
    case readingIdentity
    case scanningECUs
    case connected
    case failed(String)

    /// 当前步骤序号（0: 空闲/失败，1: 探测，2: 读取识别信息，3: 扫描 ECU，4: 完成）。
    var stepIndex: Int {
        switch self {
        case .idle, .failed:
            return 0
        case .probing:
            return 1
        case .readingIdentity:
            return 2
        case .scanningECUs:
            return 3
        case .connected:
            return 4
        }
    }

    var progressValue: Double {
        switch self {
        case .idle, .failed:
            return 0.0
        case .probing:
            return 0.30
        case .readingIdentity:
            return 0.65
        case .scanningECUs:
            return 0.88
        case .connected:
            return 1.0
        }
    }

    var statusText: String {
        switch self {
        case .idle:
            return "未连接"
        case .probing(let target):
            return "正在探测 \(target)…"
        case .readingIdentity:
            return "正在读取车辆识别信息（VIN / I-Level）…"
        case .scanningECUs:
            return "正在扫描在线控制单元（ECU）…"
        case .connected:
            return "连接完成"
        case .failed(let reason):
            return reason
        }
    }

    var isInProgress: Bool {
        switch self {
        case .probing, .readingIdentity, .scanningECUs:
            return true
        default:
            return false
        }
    }
}

@MainActor
final class AppState: ObservableObject {
    // 连接与传输层
    @Published var selectedTransportKind: ConnectionTransportKind = .demo
    @Published var connectionState: TransportConnectionState = .disconnected
    @Published var connectionStage: ConnectionStage = .idle
    @Published var enetConfig = ENETConfiguration()
    @Published var vehicleIdentity: VehicleIdentity?
    @Published var ecus: [ECUDescriptor] = []
    @Published var isBusy = false
    @Published var statusBannerMessage: String?
    @Published var lastErrorMessage: String?

    // 诊断前置条件（连接引导与安全门禁联动）
    @Published var preconditions: DiagnosticPreconditionState = .demoReady

    // 编码数据库与暂存变更
    @Published var databases: [CodingDatabase] = [DemoCodingDatabase.makeDefault()]
    @Published var activeDatabaseID: String = DemoCodingDatabase.makeDefault().id
    @Published var stagedDataGroupsByECU: [String: [DataGroupSnapshot]] = [:]

    // 备份与原始报文日志
    @Published var backups: [ECUBackup] = []
    @Published var packetLogs: [RawPacketLogEntry] = []

    // 布局偏好
    @Published var useGridLayout = false

    // 核心服务实例
    private let packetLogger = PacketLogRecorder()
    private let writeStateMachine = WriteStateMachine()
    private let backupStore: FileBackupStore
    private var activeTransport: (any DiagnosticTransport)?

    init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        self.backupStore = FileBackupStore(directoryURL: docs.appendingPathComponent("XuanCodeBackups", isDirectory: true))
        Task {
            await reloadBackups()
        }
    }

    var activeDatabase: CodingDatabase? {
        databases.first { $0.id == activeDatabaseID } ?? databases.first
    }

    var isConnected: Bool {
        if case .connected = connectionState { return true }
        return false
    }

    var isDemoConnected: Bool {
        activeTransport?.isDemoTransport == true
    }

    var currentTransportAllowsWrite: Bool {
        (activeTransport?.allowsWriteOperations == true) && (activeTransport?.isDemoTransport == true)
    }

    // MARK: - 连接管理

    func selectTransportKind(_ kind: ConnectionTransportKind) {
        withAnimation(XCTheme.springQuick) {
            selectedTransportKind = kind
            if case .failed = connectionState {
                connectionState = .disconnected
            }
            if case .failed = connectionStage {
                connectionStage = .idle
            }
        }
    }

    func connect() async {
        guard !isBusy else { return }
        isBusy = true
        lastErrorMessage = nil
        statusBannerMessage = nil

        defer { isBusy = false }

        if let existing = activeTransport {
            await existing.disconnect()
        }

        let transport: any DiagnosticTransport
        switch selectedTransportKind {
        case .demo:
            transport = DemoTransport(packetLogger: packetLogger)
            preconditions = .demoReady
        case .enet:
            transport = ENETTransport(configuration: enetConfig, packetLogger: packetLogger)
            preconditions = .liveInitialUnchecked
        case .bleReserved:
            transport = BLEOBDTransportPlaceholder(packetLogger: packetLogger)
            preconditions = .liveInitialUnchecked
        }

        activeTransport = transport
        let isDemo = transport.isDemoTransport

        withAnimation(XCTheme.springQuick) {
            connectionState = .probing(selectedTransportKind.displayName)
            connectionStage = .probing(selectedTransportKind.displayName)
        }

        do {
            let proto = try await transport.connect()
            if isDemo {
                try? await Task.sleep(nanoseconds: 180_000_000)
            }

            withAnimation(XCTheme.springQuick) {
                connectionStage = .readingIdentity
            }
            let identity = try await transport.readVehicleIdentity()
            if isDemo {
                try? await Task.sleep(nanoseconds: 180_000_000)
            }

            withAnimation(XCTheme.springQuick) {
                connectionStage = .scanningECUs
            }
            let scanned = try await transport.scanECUs()
            if isDemo {
                try? await Task.sleep(nanoseconds: 180_000_000)
            }

            withAnimation(XCTheme.springStandard) {
                connectionState = .connected(proto)
                connectionStage = .connected
                vehicleIdentity = identity
                ecus = scanned
                stagedDataGroupsByECU.removeAll()
                statusBannerMessage = identity.isDemoData
                    ? "已连接演示车辆（非真车数据）"
                    : "已连接真车（第一期只读模式：\(proto.displayName)）"
            }
            await refreshPacketLogs()
        } catch {
            withAnimation(XCTheme.springQuick) {
                connectionState = .failed(error.localizedDescription)
                connectionStage = .failed(error.localizedDescription)
                vehicleIdentity = nil
                ecus = []
            }
            await refreshPacketLogs()
        }
    }

    func disconnect() async {
        if let transport = activeTransport {
            await transport.disconnect()
        }
        activeTransport = nil
        withAnimation(XCTheme.springStandard) {
            connectionState = .disconnected
            connectionStage = .idle
            vehicleIdentity = nil
            ecus = []
            stagedDataGroupsByECU.removeAll()
            statusBannerMessage = "已断开连接"
        }
        await refreshPacketLogs()
    }

    func refreshECUData(for ecu: ECUDescriptor) async {
        guard let transport = activeTransport else { return }
        do {
            let groups = try await transport.readCodingData(ecuAddress: ecu.logicalAddress)
            if let idx = ecus.firstIndex(where: { $0.id == ecu.id }) {
                ecus[idx].dataGroups = groups
            }
            await refreshPacketLogs()
        } catch {
            lastErrorMessage = error.localizedDescription
        }
    }

    // MARK: - 暂存编码修改与 Diff

    func ruleSet(for ecu: ECUDescriptor) -> ECUCodingRuleSet? {
        activeDatabase?.ecuRuleSets.first { $0.ecu == ecu.shortName }
    }

    func workingDataGroups(for ecu: ECUDescriptor) -> [DataGroupSnapshot] {
        stagedDataGroupsByECU[ecu.id] ?? ecu.dataGroups
    }

    func diffs(for ecu: ECUDescriptor) -> [ByteDiffEntry] {
        guard let staged = stagedDataGroupsByECU[ecu.id] else { return [] }
        return BitMaskEngine.diffDataGroups(
            original: ecu.dataGroups,
            modified: staged,
            parameters: ruleSet(for: ecu)?.parameters ?? []
        )
    }

    func stageParameterValue(ecu: ECUDescriptor, parameter: CodingParameter, value: UInt8) {
        guard isDemoConnected else {
            lastErrorMessage = "第一期真车模式禁止修改字节，仅支持读取与备份。"
            return
        }
        var groups = workingDataGroups(for: ecu)
        guard let gIdx = groups.firstIndex(where: { $0.id == parameter.datagroup }) else {
            lastErrorMessage = String(format: "未在 %@ 中找到 datagroup %@", ecu.shortName, parameter.hexDataGroup)
            return
        }
        do {
            groups[gIdx].bytes = try BitMaskEngine.updateBytes(
                groups[gIdx].bytes,
                offset: parameter.byteOffset,
                mask: parameter.mask,
                value: value
            )
            withAnimation(XCTheme.springQuick) {
                stagedDataGroupsByECU[ecu.id] = groups
            }
        } catch {
            lastErrorMessage = error.localizedDescription
        }
    }

    func stageToggleBit(ecu: ECUDescriptor, datagroupID: UInt16, byteOffset: Int, bitIndex: Int) {
        guard isDemoConnected else {
            lastErrorMessage = "第一期真车模式禁止修改字节，仅支持查看。"
            return
        }
        var groups = workingDataGroups(for: ecu)
        guard let gIdx = groups.firstIndex(where: { $0.id == datagroupID }),
              byteOffset >= 0 && byteOffset < groups[gIdx].bytes.count else {
            return
        }
        groups[gIdx].bytes[byteOffset] = BitMaskEngine.toggleBit(in: groups[gIdx].bytes[byteOffset], bitIndex: bitIndex)
        withAnimation(XCTheme.springQuick) {
            stagedDataGroupsByECU[ecu.id] = groups
        }
    }

    func discardStagedChanges(for ecu: ECUDescriptor) {
        withAnimation(XCTheme.springQuick) {
            stagedDataGroupsByECU.removeValue(forKey: ecu.id)
        }
    }

    // MARK: - Dry-Run 写入状态机

    func prepareDryRun(for ecu: ECUDescriptor) async throws -> PreparedWriteSession {
        guard let transport = activeTransport else {
            throw TransportError.notConnected
        }
        let target = workingDataGroups(for: ecu)
        let diffList = BitMaskEngine.diffDataGroups(
            original: ecu.dataGroups,
            modified: target,
            parameters: ruleSet(for: ecu)?.parameters ?? []
        )
        let plan = WritePlan(
            ecu: ecu,
            ruleSet: ruleSet(for: ecu),
            originalDataGroups: ecu.dataGroups,
            targetDataGroups: target,
            diffs: diffList,
            mode: transport.isDemoTransport ? .dryRunDemo : .liveVehicle,
            vehicleVIN: vehicleIdentity?.vin ?? "UNKNOWN",
            iLevel: vehicleIdentity?.iLevel.current ?? "UNKNOWN"
        )
        let session = try await writeStateMachine.prepareDryRun(
            plan: plan,
            transport: transport,
            backupStore: backupStore,
            preconditions: preconditions
        )
        await reloadBackups()
        return session
    }

    func executeDryRun(
        session: PreparedWriteSession,
        simulateReadbackMismatch: Bool
    ) async -> WriteOutcome {
        guard let transport = activeTransport else {
            return WriteOutcome(
                finalPhase: .failed,
                backup: session.backup,
                diffs: session.diffs,
                stepLogs: session.stepLogs,
                restoredAfterFailure: false,
                errorMessage: TransportError.notConnected.errorDescription
            )
        }
        let outcome = await writeStateMachine.confirmAndExecuteDryRun(
            session: session,
            transport: transport,
            simulateReadbackMismatch: simulateReadbackMismatch
        )
        if let updated = try? await transport.readCodingData(ecuAddress: session.plan.ecu.logicalAddress),
           let idx = ecus.firstIndex(where: { $0.id == session.plan.ecu.id }) {
            ecus[idx].dataGroups = updated
            if outcome.finalPhase == .completed || outcome.finalPhase == .rolledBack {
                stagedDataGroupsByECU.removeValue(forKey: session.plan.ecu.id)
            }
        }
        await refreshPacketLogs()
        await reloadBackups()
        return outcome
    }

    // MARK: - 备份与恢复

    func createBackup(for ecu: ECUDescriptor, note: String = "手动备份") async {
        let backup = ECUBackup(
            vehicleVIN: vehicleIdentity?.vin ?? "UNKNOWN",
            iLevel: vehicleIdentity?.iLevel.current ?? "UNKNOWN",
            ecuShortName: ecu.shortName,
            ecuAddress: ecu.logicalAddress,
            cafd: ecu.cafd,
            dataGroups: ecu.dataGroups,
            isDemoData: ecu.isDemoData,
            note: note
        )
        do {
            try await backupStore.save(backup)
            await reloadBackups()
            statusBannerMessage = "已创建 \(ecu.shortName) 备份（SHA-256: \(backup.shortChecksum)…）"
        } catch {
            lastErrorMessage = error.localizedDescription
        }
    }

    func reloadBackups() async {
        if let list = try? await backupStore.listBackups(forECU: nil) {
            backups = list
        }
    }

    func restore(backup: ECUBackup) async {
        guard let transport = activeTransport else {
            lastErrorMessage = "请先连接车辆或演示车辆再执行恢复。"
            return
        }
        guard transport.isDemoTransport else {
            lastErrorMessage = "第一期真车模式禁止向车辆写回数据，备份仅支持导出保存。"
            return
        }
        do {
            guard backup.verifyIntegrity() else {
                throw BackupStoreError.corruptedChecksum(backup.id)
            }
            try await transport.restoreCodingData(
                ecuAddress: backup.ecuAddress,
                dataGroups: backup.dataGroups
            )
            if let idx = ecus.firstIndex(where: { $0.logicalAddress == backup.ecuAddress }) {
                ecus[idx].dataGroups = backup.dataGroups
                stagedDataGroupsByECU.removeValue(forKey: ecus[idx].id)
            }
            await refreshPacketLogs()
            statusBannerMessage = "已在演示车中恢复 \(backup.ecuShortName) 备份。"
        } catch {
            lastErrorMessage = error.localizedDescription
        }
    }

    func deleteBackup(_ backup: ECUBackup) async {
        try? await backupStore.delete(id: backup.id)
        await reloadBackups()
    }

    func exportBackupFileURL(for backup: ECUBackup) -> URL? {
        guard let data = try? backupStore.exportJSON(for: backup) else { return nil }
        let fileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("XuanCode_\(backup.ecuShortName)_\(backup.shortChecksum).json")
        do {
            try data.write(to: fileURL, options: .atomic)
            return fileURL
        } catch {
            return nil
        }
    }

    // MARK: - 编码数据库导入

    func importDatabase(data: Data, fileName: String?) {
        do {
            let db = try DatabaseImporter.importDatabase(from: data, format: .auto, fileName: fileName)
            withAnimation(XCTheme.springStandard) {
                if let existingIdx = databases.firstIndex(where: { $0.id == db.id }) {
                    databases[existingIdx] = db
                } else {
                    databases.append(db)
                }
                activeDatabaseID = db.id
                statusBannerMessage = "已导入数据库：\(db.name)（\(db.totalParameterCount) 项参数）"
            }
        } catch {
            lastErrorMessage = error.localizedDescription
        }
    }

    func loadBuiltInSampleYAML() {
        importDatabase(data: Data(DemoCodingDatabase.sampleYAMLString.utf8), fileName: "sample.yaml")
    }

    func loadBuiltInSampleJSON() {
        importDatabase(data: Data(DemoCodingDatabase.sampleJSONString.utf8), fileName: "sample.json")
    }

    // MARK: - 报文日志

    func refreshPacketLogs() async {
        packetLogs = await packetLogger.allEntries().reversed()
    }

    func clearPacketLogs() async {
        await packetLogger.clear()
        packetLogs = []
    }

    func exportLogsFileURL() async -> URL? {
        let text = await packetLogger.exportText()
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("XuanCode_PacketLog_\(Int(Date().timeIntervalSince1970)).log")
        do {
            try Data(text.utf8).write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }
}
