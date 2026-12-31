import Foundation

/// 写入安全门禁（第一期在代码层硬性拒绝一切真车写入）。
public enum WriteSafetyGuard {
    public static let minimumRecommendedVoltage = 12.4

    public static func evaluate(
        ecu: ECUDescriptor,
        ruleSet: ECUCodingRuleSet?,
        diffs: [ByteDiffEntry],
        mode: WriteExecutionMode,
        transportAllowsWrite: Bool,
        preconditions: DiagnosticPreconditionState
    ) -> WriteGuardDecision {
        var reasons: [WriteRejectionReason] = []
        var warnings: [String] = []

        // 1. 第一期真车写入硬性禁用（代码层双重校验）
        if mode == .liveVehicle || !transportAllowsWrite {
            reasons.append(.liveWriteHardDisabledPhase1)
        }

        // 2. 安全关键 ECU 拒绝写入
        if ecu.safetyClass.isCodingBlocked {
            reasons.append(.safetyCriticalECUBlocked(ecu: ecu.shortName))
        }

        // 3. 签名/锁定保护拒绝写入
        if ecu.isSignedOrLocked {
            reasons.append(.ecuSignedOrLocked(reason: ecu.lockReason ?? "控制单元存在签名保护或编码锁定"))
        }

        // 4. CAFD ID 与版本严格匹配校验
        if let ruleSet {
            if ruleSet.cafdId != ecu.cafd.id {
                reasons.append(.cafdIdMismatch(expected: ruleSet.cafdId, actual: ecu.cafd.id))
            }
            if ruleSet.cafdVersion != ecu.cafd.version {
                reasons.append(.cafdVersionMismatch(expected: ruleSet.cafdVersion, actual: ecu.cafd.version))
            }
        } else {
            warnings.append("专家模式直写未绑定 CAFD 规则集，请仔细核对每个字节偏移与掩码。")
        }

        // 5. 差异非空检查
        if diffs.isEmpty {
            reasons.append(.noChangesToWrite)
        }

        // 6. 字节偏移有效性检查
        let groupMap = Dictionary(uniqueKeysWithValues: ecu.dataGroups.map { ($0.id, $0) })
        for diff in diffs {
            guard let group = groupMap[diff.datagroup],
                  diff.byteOffset >= 0 && diff.byteOffset < group.bytes.count else {
                reasons.append(.invalidByteRange(datagroup: diff.datagroup, offset: diff.byteOffset))
                continue
            }
        }

        // 7. 诊断前置条件检查（含受影响参数自定义条件）
        if !preconditions.diagnosticModeActive {
            reasons.append(.preconditionNotMet(description: "车辆未进入 G 系诊断模式（不踩刹车连按启动键三次）"))
        }
        if preconditions.batteryVoltageVolts < minimumRecommendedVoltage {
            reasons.append(
                .preconditionNotMet(
                    description: String(
                        format: "蓄电池电压偏低（当前 %.1fV，最低要求 %.1fV）",
                        preconditions.batteryVoltageVolts,
                        minimumRecommendedVoltage
                    )
                )
            )
        }
        if !preconditions.thirdPartyCANDisconnected {
            reasons.append(.preconditionNotMet(description: "请先断开第三方 CAN / OBD 附加设备"))
        }
        if !preconditions.engineOff {
            reasons.append(.preconditionNotMet(description: "请保持发动机熄火"))
        }

        if let ruleSet {
            let affectedParamNames = Set(diffs.flatMap(\.relatedParameterNames))
            for param in ruleSet.parameters where affectedParamNames.contains(param.name) {
                if param.riskLevel == .high || param.riskLevel == .critical {
                    warnings.append("包含\(param.riskLevel.displayName)参数：\(param.name)")
                }
                for pre in param.preconditions {
                    switch pre.kind {
                    case .minVoltage:
                        if let threshold = pre.thresholdValue,
                           preconditions.batteryVoltageVolts < threshold {
                            reasons.append(
                                .preconditionNotMet(
                                    description: String(
                                        format: "%@（当前 %.1fV < %.1fV）",
                                        pre.description,
                                        preconditions.batteryVoltageVolts,
                                        threshold
                                    )
                                )
                            )
                        }
                    case .diagnosticMode, .disconnectThirdPartyCAN, .engineOff, .custom:
                        break
                    }
                }
            }
        }

        return WriteGuardDecision(
            isAllowed: reasons.isEmpty,
            reasons: reasons,
            warnings: warnings
        )
    }
}
