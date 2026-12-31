import Foundation

/// 写入执行模式。第一期代码层仅允许 `.dryRunDemo`。
public enum WriteExecutionMode: String, Codable, Sendable {
    case dryRunDemo
    case liveVehicle
}

/// 写入状态机阶段。
public enum WritePhase: String, CaseIterable, Codable, Sendable {
    case idle
    case validatingGuards
    case creatingMandatoryBackup
    case computingDiff
    case awaitingSecondConfirmation
    case executingDryRunWrite
    case verifyingReadback
    case resettingECU
    case completed
    case rollingBack
    case rolledBack
    case failed

    public var displayName: String {
        switch self {
        case .idle:
            return "就绪"
        case .validatingGuards:
            return "安全门禁校验"
        case .creatingMandatoryBackup:
            return "强制创建备份"
        case .computingDiff:
            return "生成逐字节 Diff"
        case .awaitingSecondConfirmation:
            return "等待二次确认"
        case .executingDryRunWrite:
            return "执行 Dry-Run 写入"
        case .verifyingReadback:
            return "写后回读校验"
        case .resettingECU:
            return "ECU 软复位"
        case .completed:
            return "完成"
        case .rollingBack:
            return "失败自动恢复中"
        case .rolledBack:
            return "已恢复备份"
        case .failed:
            return "已拒绝 / 失败"
        }
    }
}

/// 拒绝写入的具体原因。
public enum WriteRejectionReason: Equatable, LocalizedError, Sendable {
    case liveWriteHardDisabledPhase1
    case cafdIdMismatch(expected: String, actual: String)
    case cafdVersionMismatch(expected: String, actual: String)
    case ecuSignedOrLocked(reason: String)
    case safetyCriticalECUBlocked(ecu: String)
    case preconditionNotMet(description: String)
    case noChangesToWrite
    case invalidByteRange(datagroup: UInt16, offset: Int)

    public var errorDescription: String? {
        switch self {
        case .liveWriteHardDisabledPhase1:
            return "第一期硬性禁用真车写入（仅允许只读采集与演示车 Dry-Run）。"
        case .cafdIdMismatch(let expected, let actual):
            return "CAFD ID 不匹配：规则要求 \(expected)，实际为 \(actual)。"
        case .cafdVersionMismatch(let expected, let actual):
            return "CAFD 版本不匹配：规则要求 v\(expected)，实际为 v\(actual)。"
        case .ecuSignedOrLocked(let reason):
            return "控制单元存在签名或锁定保护，拒绝写入：\(reason)"
        case .safetyCriticalECUBlocked(let ecu):
            return "安全关键控制单元（\(ecu)）禁止写入。"
        case .preconditionNotMet(let description):
            return "未满足前置条件：\(description)"
        case .noChangesToWrite:
            return "当前没有可写入的字节差异。"
        case .invalidByteRange(let datagroup, let offset):
            return String(format: "字节偏移越界：datagroup 0x%04X offset %d", datagroup, offset)
        }
    }
}

/// 安全门禁判定结果。
public struct WriteGuardDecision: Equatable, Sendable {
    public let isAllowed: Bool
    public let reasons: [WriteRejectionReason]
    public let warnings: [String]

    public init(isAllowed: Bool, reasons: [WriteRejectionReason], warnings: [String] = []) {
        self.isAllowed = isAllowed
        self.reasons = reasons
        self.warnings = warnings
    }
}

/// 写入状态机单步日志。
public struct WriteStepLog: Identifiable, Equatable, Codable, Sendable {
    public let id: UUID
    public let timestamp: Date
    public let phase: WritePhase
    public let message: String
    public let succeeded: Bool

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        phase: WritePhase,
        message: String,
        succeeded: Bool
    ) {
        self.id = id
        self.timestamp = timestamp
        self.phase = phase
        self.message = message
        self.succeeded = succeeded
    }
}

/// 写入计划。
public struct WritePlan: Equatable, Sendable {
    public let ecu: ECUDescriptor
    public let ruleSet: ECUCodingRuleSet?
    public let originalDataGroups: [DataGroupSnapshot]
    public let targetDataGroups: [DataGroupSnapshot]
    public let diffs: [ByteDiffEntry]
    public let mode: WriteExecutionMode
    public let vehicleVIN: String
    public let iLevel: String

    public init(
        ecu: ECUDescriptor,
        ruleSet: ECUCodingRuleSet?,
        originalDataGroups: [DataGroupSnapshot],
        targetDataGroups: [DataGroupSnapshot],
        diffs: [ByteDiffEntry],
        mode: WriteExecutionMode,
        vehicleVIN: String,
        iLevel: String
    ) {
        self.ecu = ecu
        self.ruleSet = ruleSet
        self.originalDataGroups = originalDataGroups
        self.targetDataGroups = targetDataGroups
        self.diffs = diffs
        self.mode = mode
        self.vehicleVIN = vehicleVIN
        self.iLevel = iLevel
    }
}

/// 准备完成、等待用户二次确认的会话。
public struct PreparedWriteSession: Sendable {
    public let plan: WritePlan
    public let backup: ECUBackup
    public let diffs: [ByteDiffEntry]
    public let stepLogs: [WriteStepLog]
    public let warnings: [String]

    public init(
        plan: WritePlan,
        backup: ECUBackup,
        diffs: [ByteDiffEntry],
        stepLogs: [WriteStepLog],
        warnings: [String]
    ) {
        self.plan = plan
        self.backup = backup
        self.diffs = diffs
        self.stepLogs = stepLogs
        self.warnings = warnings
    }
}

/// 写入执行结果。
public struct WriteOutcome: Equatable, Sendable {
    public let finalPhase: WritePhase
    public let backup: ECUBackup?
    public let diffs: [ByteDiffEntry]
    public let stepLogs: [WriteStepLog]
    public let restoredAfterFailure: Bool
    public let errorMessage: String?

    public init(
        finalPhase: WritePhase,
        backup: ECUBackup?,
        diffs: [ByteDiffEntry],
        stepLogs: [WriteStepLog],
        restoredAfterFailure: Bool,
        errorMessage: String? = nil
    ) {
        self.finalPhase = finalPhase
        self.backup = backup
        self.diffs = diffs
        self.stepLogs = stepLogs
        self.restoredAfterFailure = restoredAfterFailure
        self.errorMessage = errorMessage
    }
}
