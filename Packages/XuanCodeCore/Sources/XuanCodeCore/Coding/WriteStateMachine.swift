import Foundation

public enum WriteStateMachineError: Error, LocalizedError, Sendable {
    case rejected(WriteGuardDecision)
    case liveWriteBlockedInPhase1

    public var errorDescription: String? {
        switch self {
        case .rejected(let decision):
            return decision.reasons.compactMap(\.errorDescription).joined(separator: "\n")
        case .liveWriteBlockedInPhase1:
            return WriteRejectionReason.liveWriteHardDisabledPhase1.errorDescription
        }
    }
}

/// 写入状态机（第一期仅支持演示车 Dry-Run 流程）：
/// 安全门禁校验 -> 强制备份 -> 逐字节 Diff -> 二次确认 -> Dry-Run 写入 -> 写后回读校验 -> ECU 软复位 -> 失败自动回滚恢复。
public actor WriteStateMachine {
    public init() {}

    /// 阶段 1：执行安全门禁、强制备份并生成逐字节 Diff，停留在等待二次确认阶段。
    public func prepareDryRun(
        plan: WritePlan,
        transport: any DiagnosticTransport,
        backupStore: any BackupStoreProtocol,
        preconditions: DiagnosticPreconditionState
    ) async throws -> PreparedWriteSession {
        var logs: [WriteStepLog] = []

        // 1. 安全门禁校验
        let computedDiffs = plan.diffs.isEmpty
            ? BitMaskEngine.diffDataGroups(
                original: plan.originalDataGroups,
                modified: plan.targetDataGroups,
                parameters: plan.ruleSet?.parameters ?? []
            )
            : plan.diffs

        let decision = WriteSafetyGuard.evaluate(
            ecu: plan.ecu,
            ruleSet: plan.ruleSet,
            diffs: computedDiffs,
            mode: plan.mode,
            transportAllowsWrite: transport.allowsWriteOperations && transport.isDemoTransport,
            preconditions: preconditions
        )

        guard decision.isAllowed else {
            let reasonText = decision.reasons.compactMap(\.errorDescription).joined(separator: "；")
            logs.append(WriteStepLog(phase: .validatingGuards, message: "安全门禁拒绝：\(reasonText)", succeeded: false))
            throw WriteStateMachineError.rejected(decision)
        }
        logs.append(WriteStepLog(phase: .validatingGuards, message: "安全门禁校验通过（CAFD/锁定/安全分级/前置条件）。", succeeded: true))

        // 2. 强制创建写前备份（带 SHA-256）
        let backup = ECUBackup(
            vehicleVIN: plan.vehicleVIN,
            iLevel: plan.iLevel,
            ecuShortName: plan.ecu.shortName,
            ecuAddress: plan.ecu.logicalAddress,
            cafd: plan.ecu.cafd,
            dataGroups: plan.originalDataGroups,
            isDemoData: plan.ecu.isDemoData,
            note: "Dry-Run 写前强制备份"
        )
        try await backupStore.save(backup)
        logs.append(
            WriteStepLog(
                phase: .creatingMandatoryBackup,
                message: "强制备份已保存（SHA-256: \(backup.shortChecksum)…）。",
                succeeded: true
            )
        )

        // 3. Diff 汇总
        logs.append(
            WriteStepLog(
                phase: .computingDiff,
                message: "已生成 \(computedDiffs.count) 处逐字节差异，等待用户二次确认。",
                succeeded: true
            )
        )

        let preparedPlan = WritePlan(
            ecu: plan.ecu,
            ruleSet: plan.ruleSet,
            originalDataGroups: plan.originalDataGroups,
            targetDataGroups: plan.targetDataGroups,
            diffs: computedDiffs,
            mode: plan.mode,
            vehicleVIN: plan.vehicleVIN,
            iLevel: plan.iLevel
        )

        return PreparedWriteSession(
            plan: preparedPlan,
            backup: backup,
            diffs: computedDiffs,
            stepLogs: logs,
            warnings: decision.warnings
        )
    }

    /// 阶段 2：在用户二次确认后执行 Dry-Run 写入、回读校验、ECU 软复位与失败自动回滚。
    public func confirmAndExecuteDryRun(
        session: PreparedWriteSession,
        transport: any DiagnosticTransport,
        simulateReadbackMismatch: Bool = false
    ) async -> WriteOutcome {
        var logs = session.stepLogs

        // 第三层硬性保护：再次拦截任何非演示车通道
        guard session.plan.mode == .dryRunDemo,
              transport.isDemoTransport,
              transport.allowsWriteOperations else {
            let message = WriteRejectionReason.liveWriteHardDisabledPhase1.errorDescription ?? "真车写入已硬性禁用"
            logs.append(WriteStepLog(phase: .failed, message: message, succeeded: false))
            return WriteOutcome(
                finalPhase: .failed,
                backup: session.backup,
                diffs: session.diffs,
                stepLogs: logs,
                restoredAfterFailure: false,
                errorMessage: message
            )
        }

        logs.append(
            WriteStepLog(
                phase: .awaitingSecondConfirmation,
                message: "用户已完成二次确认，启动演示车 Dry-Run 写入。",
                succeeded: true
            )
        )

        // 1. 执行 Dry-Run 写入
        do {
            try await transport.dryRunWriteCodingData(
                ecuAddress: session.plan.ecu.logicalAddress,
                dataGroups: session.plan.targetDataGroups
            )
            logs.append(
                WriteStepLog(
                    phase: .executingDryRunWrite,
                    message: "Dry-Run 写入指令已执行（\(session.diffs.count) 处变更）。",
                    succeeded: true
                )
            )
        } catch {
            logs.append(WriteStepLog(phase: .executingDryRunWrite, message: "写入失败：\(error.localizedDescription)", succeeded: false))
            return await rollback(session: session, transport: transport, logs: logs, reason: error.localizedDescription)
        }

        // 2. 写后回读校验
        do {
            var readback = try await transport.readCodingData(ecuAddress: session.plan.ecu.logicalAddress)
            if simulateReadbackMismatch, !readback.isEmpty, !readback[0].bytes.isEmpty {
                readback[0].bytes[0] ^= 0xFF
            }

            let mismatch = BitMaskEngine.diffDataGroups(
                original: session.plan.targetDataGroups,
                modified: readback
            )
            guard mismatch.isEmpty else {
                let reason = "回读校验发现 \(mismatch.count) 处字节不一致，触发自动恢复。"
                logs.append(WriteStepLog(phase: .verifyingReadback, message: reason, succeeded: false))
                return await rollback(session: session, transport: transport, logs: logs, reason: reason)
            }
            logs.append(WriteStepLog(phase: .verifyingReadback, message: "写后回读逐字节校验 100% 一致。", succeeded: true))
        } catch {
            let reason = "回读校验异常：\(error.localizedDescription)"
            logs.append(WriteStepLog(phase: .verifyingReadback, message: reason, succeeded: false))
            return await rollback(session: session, transport: transport, logs: logs, reason: reason)
        }

        // 3. ECU 软复位（模拟 0x11 0x03）
        do {
            try await transport.dryRunResetECU(ecuAddress: session.plan.ecu.logicalAddress, resetType: .softReset)
            logs.append(WriteStepLog(phase: .resettingECU, message: "已执行模拟 ECU 软复位（UDS 0x11 0x03）。", succeeded: true))
        } catch {
            let reason = "ECU 复位异常：\(error.localizedDescription)"
            logs.append(WriteStepLog(phase: .resettingECU, message: reason, succeeded: false))
            return await rollback(session: session, transport: transport, logs: logs, reason: reason)
        }

        logs.append(WriteStepLog(phase: .completed, message: "Dry-Run 全流程完成（未向任何真实车辆发送写入报文）。", succeeded: true))
        return WriteOutcome(
            finalPhase: .completed,
            backup: session.backup,
            diffs: session.diffs,
            stepLogs: logs,
            restoredAfterFailure: false
        )
    }

    private func rollback(
        session: PreparedWriteSession,
        transport: any DiagnosticTransport,
        logs initialLogs: [WriteStepLog],
        reason: String
    ) async -> WriteOutcome {
        var logs = initialLogs
        logs.append(WriteStepLog(phase: .rollingBack, message: "开始使用强制备份 \(session.backup.shortChecksum)… 自动恢复。", succeeded: true))

        do {
            try await transport.restoreCodingData(
                ecuAddress: session.plan.ecu.logicalAddress,
                dataGroups: session.backup.dataGroups
            )
            let restored = try await transport.readCodingData(ecuAddress: session.plan.ecu.logicalAddress)
            let remainingDiff = BitMaskEngine.diffDataGroups(
                original: session.backup.dataGroups,
                modified: restored
            )
            guard remainingDiff.isEmpty else {
                logs.append(WriteStepLog(phase: .failed, message: "恢复后校验仍存在差异。", succeeded: false))
                return WriteOutcome(
                    finalPhase: .failed,
                    backup: session.backup,
                    diffs: session.diffs,
                    stepLogs: logs,
                    restoredAfterFailure: false,
                    errorMessage: "自动恢复校验失败：\(reason)"
                )
            }
            logs.append(WriteStepLog(phase: .rolledBack, message: "已成功恢复写前备份并通过逐字节校验。", succeeded: true))
            return WriteOutcome(
                finalPhase: .rolledBack,
                backup: session.backup,
                diffs: session.diffs,
                stepLogs: logs,
                restoredAfterFailure: true,
                errorMessage: reason
            )
        } catch {
            logs.append(WriteStepLog(phase: .failed, message: "自动恢复失败：\(error.localizedDescription)", succeeded: false))
            return WriteOutcome(
                finalPhase: .failed,
                backup: session.backup,
                diffs: session.diffs,
                stepLogs: logs,
                restoredAfterFailure: false,
                errorMessage: "\(reason) / 恢复失败：\(error.localizedDescription)"
            )
        }
    }
}
