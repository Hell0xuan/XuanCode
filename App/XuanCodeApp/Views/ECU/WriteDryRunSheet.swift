import SwiftUI
import XuanCodeCore

struct WriteDryRunSheet: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss

    let ecu: ECUDescriptor

    @State private var session: PreparedWriteSession?
    @State private var outcome: WriteOutcome?
    @State private var rejectionText: String?
    @State private var secondConfirmChecked = false
    @State private var simulateReadbackMismatch = false
    @State private var isRunning = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if appState.isDemoConnected {
                        XCDemoBanner(message: "本流程仅在内置演示车内存态执行 Dry-Run，不会向任何真实车辆发送写入或复位报文。")
                    } else {
                        XCReadOnlyBanner()
                    }

                    if let rejectionText {
                        rejectionCard(rejectionText)
                    } else if let outcome {
                        outcomeCard(outcome)
                    } else if let session {
                        confirmationView(session)
                    } else {
                        XCBrandedStateView(
                            style: .loading,
                            icon: "shield.checkered",
                            title: "正在校验安全门禁",
                            subtitle: "自动创建写前强制备份并生成逐字节 Diff 预览"
                        )
                        .xcCard()
                    }
                }
                .padding(16)
            }
            .background(XCTheme.canvas.ignoresSafeArea())
            .navigationTitle("Dry-Run 写入状态机")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { dismiss() }
                }
            }
            .task {
                await prepare()
            }
        }
    }

    private func prepare() async {
        isRunning = true
        defer { isRunning = false }
        do {
            let prepared = try await appState.prepareDryRun(for: ecu)
            withAnimation(XCTheme.springStandard) {
                session = prepared
            }
        } catch {
            withAnimation(XCTheme.springQuick) {
                rejectionText = error.localizedDescription
            }
        }
    }

    private func rejectionCard(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "xmark.shield.fill")
                    .foregroundStyle(.red)
                    .font(.title3)
                Text("安全门禁已拒绝写入")
                    .font(.headline)
                    .foregroundStyle(.red)
            }
            Text(message)
                .font(.caption)
                .foregroundStyle(XCTheme.primaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .xcCard()
    }

    private func confirmationView(_ session: PreparedWriteSession) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            // 强制备份状态
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: "checkmark.seal.fill")
                        .foregroundStyle(.green)
                    Text("已创建写前强制备份")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(XCTheme.primaryText)
                }
                Text("SHA-256: \(session.backup.shortChecksum)… · 共 \(session.backup.dataGroups.count) 个数据组")
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(XCTheme.secondaryText)
            }
            .xcCard()

            // 警告
            if !session.warnings.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("风险提示")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.orange)
                    ForEach(session.warnings, id: \.self) { w in
                        Text("• \(w)")
                            .font(.caption)
                            .foregroundStyle(XCTheme.secondaryText)
                    }
                }
                .xcCard()
            }

            // 逐字节 Diff 预览
            VStack(alignment: .leading, spacing: 8) {
                Text("逐字节 Diff 预览（\(session.diffs.count) 处）")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(XCTheme.primaryText)

                ForEach(session.diffs) { diff in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("\(diff.hexDataGroup) [Byte \(diff.byteOffset)]")
                                .font(.system(.caption, design: .monospaced).weight(.semibold))
                                .foregroundStyle(XCTheme.primaryText)
                            Spacer()
                            Text("\(diff.hexOldValue) → \(diff.hexNewValue)")
                                .font(.system(.caption, design: .monospaced).weight(.bold))
                                .foregroundStyle(XCTheme.accent)
                        }
                        if !diff.relatedParameterNames.isEmpty {
                            Text(diff.relatedParameterNames.joined(separator: "、"))
                                .font(.caption2)
                                .foregroundStyle(XCTheme.secondaryText)
                        }
                        Text(
                            diff.bitChanges
                                .map { "b\($0.bitIndex): \($0.oldBit ? 1 : 0)→\($0.newBit ? 1 : 0)" }
                                .joined(separator: "  ")
                        )
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(XCTheme.secondaryText)
                    }
                    .padding(10)
                    .background(XCTheme.surfaceSecondary)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }
            .xcCard()

            // 测试故障回滚开关
            Toggle(isOn: $simulateReadbackMismatch) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("模拟写后回读校验失败")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(XCTheme.primaryText)
                    Text("开启后可验证状态机自动恢复写前备份的闭环。")
                        .font(.caption2)
                        .foregroundStyle(XCTheme.secondaryText)
                }
            }
            .tint(.orange)
            .xcCard()

            // 二次确认
            Toggle(isOn: $secondConfirmChecked) {
                Text("我已核对以上逐字节差异与强制备份校验码，确认执行 Dry-Run 写入演练。")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(XCTheme.primaryText)
            }
            .tint(XCTheme.accent)
            .xcCard()

            Button {
                Task {
                    isRunning = true
                    let result = await appState.executeDryRun(
                        session: session,
                        simulateReadbackMismatch: simulateReadbackMismatch
                    )
                    appState.recordDryRunTimelineEntry(ecu: ecu, outcome: result)
                    if result.finalPhase == .completed {
                        XCHaptics.success()
                    } else if result.finalPhase == .rolledBack {
                        XCHaptics.warning()
                    } else {
                        XCHaptics.error()
                    }
                    withAnimation(XCTheme.springStandard) {
                        outcome = result
                        isRunning = false
                    }
                }
            } label: {
                HStack {
                    if isRunning { ProgressView().tint(.white) }
                    Text("确认执行 Dry-Run（写入 → 回读 → 复位）")
                        .font(.subheadline.weight(.semibold))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(secondConfirmChecked ? XCTheme.accent : XCTheme.surfaceSecondary)
                .foregroundStyle(secondConfirmChecked ? Color.white : XCTheme.secondaryText)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .disabled(!secondConfirmChecked || isRunning)
        }
    }

    private func outcomeCard(_ outcome: WriteOutcome) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: outcome.finalPhase == .completed ? "checkmark.circle.fill" : "arrow.uturn.backward.circle.fill")
                    .font(.title2)
                    .foregroundStyle(outcome.finalPhase == .completed ? .green : .orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text(outcome.finalPhase.displayName)
                        .font(.headline)
                        .foregroundStyle(XCTheme.primaryText)
                    if outcome.restoredAfterFailure {
                        Text("检测到校验异常，已自动恢复写前备份并通过逐字节校验。")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }
            }
            .xcCard()

            VStack(alignment: .leading, spacing: 8) {
                Text("状态机执行轨迹")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(XCTheme.primaryText)
                ForEach(outcome.stepLogs) { log in
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: log.succeeded ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(log.succeeded ? .green : .red)
                            .padding(.top, 2)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(log.phase.displayName)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(XCTheme.primaryText)
                            Text(log.message)
                                .font(.caption2)
                                .foregroundStyle(XCTheme.secondaryText)
                        }
                    }
                }
            }
            .xcCard()
        }
    }
}
