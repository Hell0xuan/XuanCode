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

    // 布局偏好与旗舰状态
    @Published var useGridLayout = false
    @Published var hasFinishedLaunchSplash = false
    @Published var showConnectionScanOverlay = false
    @Published var activeTab: MainTab = .studio
    @Published var vehicleHardware = VehicleHardwareDemoState()
    @Published var selectedHotspot: VehicleHotspotKind?
    @Published var activePresetID: String?
    @Published var codingTimeline: [CodingTimelineEvent] = CodingTimelineEvent.makeInitialDemoEvents()
    @Published var dtcRecords: [DemoDTCRecord] = DemoDTCRecord.initialDemoRecords
    @Published var maintenanceItems: [MaintenanceItem] = MaintenanceItem.initialDemoItems
    @Published var drivingLogs: [DrivingLogEntry] = DrivingLogEntry.initialDemoLogs
    @Published var checkedRetrofitPartIDs: Set<String> = []
    @Published var studioSearchQuery: String = ""
    @Published var showStudioDrawer = false
    @Published var studioInitialSection: Int = 0
    @Published var forceProceduralFallbackPreview = false
    @Published var isHealthScanning = false
    @Published var lastHealthScanDate: Date = Date()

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
                activeTab = .studio
                showConnectionScanOverlay = true
                statusBannerMessage = identity.isDemoData
                    ? "已连接演示车辆（非真车数据）"
                    : "已连接真车（第一期只读模式：\(proto.displayName)）"
            }
            XCHaptics.success()
            await refreshPacketLogs()
        } catch {
            withAnimation(XCTheme.springQuick) {
                connectionState = .failed(error.localizedDescription)
                connectionStage = .failed(error.localizedDescription)
                vehicleIdentity = nil
                ecus = []
            }
            XCHaptics.error()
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
            showConnectionScanOverlay = false
            selectedHotspot = nil
            showStudioDrawer = false
            activeTab = .studio
            statusBannerMessage = "已断开连接"
        }
        XCHaptics.soft()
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

    // MARK: - 旗舰模块动作（开机动画 / 预设包 / 时间线 / 健康报告 / 实验室联动）

    func completeLaunchSplash() {
        guard !hasFinishedLaunchSplash else { return }
        withAnimation(XCTheme.springStandard) {
            hasFinishedLaunchSplash = true
        }
    }

    func openStudioWorkspace(section: Int = 0, searchQuery: String? = nil) {
        if let searchQuery {
            studioSearchQuery = searchQuery
        }
        studioInitialSection = section
        withAnimation(XCTheme.springStandard) {
            activeTab = .studio
            selectedHotspot = nil
            showStudioDrawer = true
        }
        XCHaptics.light()
    }

    func applyStylePreset(_ preset: StylePresetPack) {
        let previousHardware = vehicleHardware
        withAnimation(XCTheme.springStandard) {
            vehicleHardware = preset.previewHardware
            activePresetID = preset.id
        }

        if isDemoConnected {
            var stagedSummaries: [String] = []
            for target in preset.targets {
                guard let ecu = ecus.first(where: { $0.shortName == target.ecuShortName }),
                      let param = ruleSet(for: ecu)?.parameters.first(where: { $0.id == target.parameterID }) else {
                    continue
                }
                stageParameterValue(ecu: ecu, parameter: param, value: target.value)
                stagedSummaries.append(target.summary)
            }

            let shortHash = String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(8)).uppercased()
            let event = CodingTimelineEvent(
                title: "应用「\(preset.name) \(preset.englishName)」预设包",
                subtitle: "已暂存 \(stagedSummaries.count) 项演示参数 · 联动 3D 外观",
                diffSummary: stagedSummaries.prefix(2).joined(separator: " · "),
                checksumShort: shortHash,
                isRollback: false,
                snapshotHardware: previousHardware,
                snapshotPresetID: activePresetID
            )
            withAnimation(XCTheme.springStandard) {
                codingTimeline.insert(event, at: 0)
                statusBannerMessage = "已应用「\(preset.name)」预设包（DEMO 暂存）"
            }
            XCHaptics.success()
        } else {
            lastErrorMessage = "当前为真车只读模式：已仅预览「\(preset.name)」的 3D 外观效果，未修改任何车辆字节。"
            XCHaptics.warning()
        }
    }

    func rollbackTimeline(to event: CodingTimelineEvent) {
        guard isDemoConnected else {
            lastErrorMessage = "第一期真车只读模式禁止回滚写入，仅支持导出备份。"
            XCHaptics.warning()
            return
        }
        withAnimation(XCTheme.springStandard) {
            stagedDataGroupsByECU.removeAll()
            vehicleHardware = event.snapshotHardware
            activePresetID = event.snapshotPresetID
            let rollbackHash = String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(8)).uppercased()
            let log = CodingTimelineEvent(
                title: "已回滚至：\(event.title)",
                subtitle: "DEMO 状态回滚 · 清除当前未提交暂存",
                diffSummary: "基准校验码 \(event.checksumShort) → 新快照 \(rollbackHash)",
                checksumShort: rollbackHash,
                isRollback: true,
                snapshotHardware: event.snapshotHardware,
                snapshotPresetID: event.snapshotPresetID
            )
            codingTimeline.insert(log, at: 0)
            statusBannerMessage = "已演示回滚至「\(event.title)」"
        }
        XCHaptics.success()
    }

    func recordDryRunTimelineEntry(ecu: ECUDescriptor, outcome: WriteOutcome) {
        let title: String
        let diffText: String
        if outcome.finalPhase == .completed {
            title = "\(ecu.shortName) Dry-Run 完成"
            diffText = "共 \(outcome.diffs.count) 处字节变更，已通过回读校验"
        } else if outcome.finalPhase == .rolledBack {
            title = "\(ecu.shortName) Dry-Run 自动回滚"
            diffText = "检测到回读差异，已恢复备份 \(outcome.backup?.shortChecksum ?? "N/A")"
        } else {
            title = "\(ecu.shortName) Dry-Run 终止"
            diffText = outcome.errorMessage ?? "执行未完成"
        }
        let entry = CodingTimelineEvent(
            title: title,
            subtitle: "\(ecu.shortName) · \(ecu.cafd.formatted)",
            diffSummary: diffText,
            checksumShort: outcome.backup?.shortChecksum.uppercased() ?? "N/A",
            isRollback: outcome.finalPhase == .rolledBack,
            snapshotHardware: vehicleHardware,
            snapshotPresetID: activePresetID
        )
        withAnimation(XCTheme.springStandard) {
            codingTimeline.insert(entry, at: 0)
        }
    }

    // MARK: - 健康模块计算与报告导出

    var healthScore: Int {
        let base = 100
        let dtcPenalty = dtcRecords
            .filter { !$0.isAcknowledged }
            .reduce(0) { $0 + $1.severity.penaltyScore }
        let voltagePenalty = preconditions.batteryVoltageVolts < 12.2 ? 6 : (preconditions.batteryVoltageVolts < 12.4 ? 2 : 0)
        let maintenancePenalty = maintenanceItems.filter(\.isUrgent).count * 2
        return max(45, min(100, base - dtcPenalty - voltagePenalty - maintenancePenalty))
    }

    var activeDTCCount: Int {
        dtcRecords.filter { !$0.isAcknowledged }.count
    }

    func toggleAcknowledgeDTC(id: String) {
        guard let idx = dtcRecords.firstIndex(where: { $0.id == id }) else { return }
        withAnimation(XCTheme.springQuick) {
            dtcRecords[idx].isAcknowledged.toggle()
        }
        XCHaptics.selection()
    }

    func rescanHealthDemo() async {
        guard !isHealthScanning else { return }
        withAnimation(XCTheme.springQuick) {
            isHealthScanning = true
        }
        XCHaptics.light()
        try? await Task.sleep(nanoseconds: 650_000_000)
        withAnimation(XCTheme.springStandard) {
            lastHealthScanDate = Date()
            isHealthScanning = false
        }
        XCHaptics.success()
    }

    func generateHealthReportText() -> String {
        let vin = vehicleIdentity.map { VINMasker.mask($0.vin) } ?? "未连接"
        let model = vehicleIdentity?.modelDescription ?? "2024 G28 LCI 330Li · B48"
        let iLevel = vehicleIdentity?.iLevel.current ?? "未知"
        let dateStr = lastHealthScanDate.formatted(date: .abbreviated, time: .shortened)

        var lines: [String] = [
            "XuanCode 车辆健康体检报告（DEMO 演示数据）",
            "========================================",
            "生成时间：\(dateStr)",
            "车型：\(model)",
            "VIN（打码）：\(vin)",
            "I-Level：\(iLevel)",
            "健康综合评分：\(healthScore) / 100",
            "静态参考电压：\(String(format: "%.1fV", preconditions.batteryVoltageVolts))",
            "在线控制单元：\(ecus.count) 个",
            "",
            "一、故障码大白话解读（共 \(dtcRecords.count) 条）"
        ]
        for dtc in dtcRecords {
            let state = dtc.isAcknowledged ? "[已阅]" : "[待关注]"
            lines.append("- \(state) \(dtc.code) (\(dtc.ecuShortName) · \(dtc.severity.label))：\(dtc.title)")
            lines.append("  解读：\(dtc.plainExplanation)")
            lines.append("  预估费用（演示）：\(dtc.estimatedCostRange)")
        }
        lines.append("")
        lines.append("二、CBS 保养提醒")
        for item in maintenanceItems {
            lines.append("- \(item.title)：剩余 \(item.remainingKM) km / \(item.remainingDays) 天（\(item.note)）")
        }
        lines.append("")
        lines.append("注：本报告含演示占位数据，真车维修决策请以实车诊断仪读取与专业技师检查为准。")
        return lines.joined(separator: "\n")
    }

    func toggleRetrofitPart(_ partID: String) {
        withAnimation(XCTheme.springQuick) {
            if checkedRetrofitPartIDs.contains(partID) {
                checkedRetrofitPartIDs.remove(partID)
            } else {
                checkedRetrofitPartIDs.insert(partID)
            }
        }
        XCHaptics.selection()
    }
}
