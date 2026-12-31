import SwiftUI
import XuanCodeCore

struct ECUDetailView: View {
    @EnvironmentObject private var appState: AppState
    let ecuID: String

    @State private var mode: InspectorMode = .basic
    @State private var showDryRunSheet = false

    private enum InspectorMode: String, CaseIterable, Identifiable {
        case basic = "基础模式"
        case expert = "专家模式"
        var id: String { rawValue }
    }

    private var ecu: ECUDescriptor? {
        appState.ecus.first { $0.id == ecuID }
    }

    var body: some View {
        Group {
            if let ecu {
                content(for: ecu)
            } else {
                Text("未找到该控制单元")
                    .foregroundStyle(XCTheme.secondaryText)
            }
        }
        .background(XCTheme.canvas.ignoresSafeArea())
        .navigationTitle(ecu?.shortName ?? "控制单元")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func content(for ecu: ECUDescriptor) -> some View {
        let diffs = appState.diffs(for: ecu)
        let ruleSet = appState.ruleSet(for: ecu)

        return ScrollView {
            VStack(spacing: 14) {
                ecuHeaderCard(ecu, ruleSet: ruleSet)

                Picker("模式", selection: $mode.animation(XCTheme.springQuick)) {
                    ForEach(InspectorMode.allCases) { item in
                        Text(item.rawValue).tag(item)
                    }
                }
                .pickerStyle(.segmented)

                if mode == .basic {
                    basicModeView(ecu: ecu, ruleSet: ruleSet)
                } else {
                    ExpertByteInspectorView(ecu: ecu)
                }

                actionBar(ecu: ecu, diffs: diffs)
            }
            .padding(16)
        }
        .sheet(isPresented: $showDryRunSheet) {
            WriteDryRunSheet(ecu: ecu)
        }
    }

    private func ecuHeaderCard(_ ecu: ECUDescriptor, ruleSet: ECUCodingRuleSet?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(ecu.displayName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(XCTheme.primaryText)
                    Text("地址 \(ecu.hexAddress) · \(ecu.cafd.formatted)")
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(XCTheme.secondaryText)
                }
                Spacer()
                if ecu.isDemoData {
                    XCBadge(text: "DEMO", tone: .accent)
                }
            }

            HStack(spacing: 6) {
                XCBadge(
                    text: ecu.safetyClass.displayName,
                    tone: ecu.safetyClass.isCodingBlocked ? .danger : .neutral
                )
                if ecu.isSignedOrLocked {
                    XCBadge(text: "签名/锁定禁写", tone: .caution)
                }
                if let ruleSet {
                    let matched = ruleSet.cafdId == ecu.cafd.id && ruleSet.cafdVersion == ecu.cafd.version
                    XCBadge(
                        text: matched ? "CAFD 版本匹配" : "CAFD 版本不匹配",
                        tone: matched ? .success : .danger
                    )
                }
            }

            if let reason = ecu.lockReason {
                Text(reason)
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
        .xcCard()
    }

    @ViewBuilder
    private func basicModeView(ecu: ECUDescriptor, ruleSet: ECUCodingRuleSet?) -> some View {
        if let ruleSet {
            let basicParams = ruleSet.parameters.filter(\.isBasicModeExposed)
            if basicParams.isEmpty {
                placeholderCard("当前规则集没有基础模式开关，可切换至“专家模式”查看字节/位。")
            } else {
                VStack(spacing: 10) {
                    ForEach(basicParams) { param in
                        parameterCard(ecu: ecu, parameter: param)
                    }
                }
            }
        } else {
            placeholderCard("当前数据库未包含 \(ecu.shortName) 的规则集。请在“数据与备份”导入对应 JSON/YAML 数据库，或切换“专家模式”查看原始字节。")
        }
    }

    private func parameterCard(ecu: ECUDescriptor, parameter: CodingParameter) -> some View {
        let groups = appState.workingDataGroups(for: ecu)
        let currentVal: UInt8? = {
            guard let g = groups.first(where: { $0.id == parameter.datagroup }),
                  parameter.byteOffset >= 0 && parameter.byteOffset < g.bytes.count else {
                return nil
            }
            return try? BitMaskEngine.readValue(from: g.bytes[parameter.byteOffset], mask: parameter.mask)
        }()

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(parameter.name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(XCTheme.primaryText)
                        if parameter.isDemoPlaceholder {
                            XCBadge(text: "占位", tone: .accent)
                        }
                    }
                    Text(parameter.description)
                        .font(.caption)
                        .foregroundStyle(XCTheme.secondaryText)
                }
                Spacer()
                XCBadge(text: parameter.riskLevel.displayName, tone: riskTone(parameter.riskLevel))
            }

            HStack(spacing: 8) {
                Text("DG \(parameter.hexDataGroup)")
                Text("Byte \(parameter.byteOffset)")
                Text("Mask \(parameter.hexMask)")
            }
            .font(.system(.caption2, design: .monospaced))
            .foregroundStyle(XCTheme.secondaryText)

            if !parameter.options.isEmpty {
                let selectedValue = currentVal ?? parameter.options[0].value
                Picker(parameter.name, selection: Binding(
                    get: { selectedValue },
                    set: { newValue in
                        appState.stageParameterValue(ecu: ecu, parameter: parameter, value: newValue)
                    }
                )) {
                    ForEach(parameter.options) { opt in
                        Text("\(opt.label) (\(opt.hexValue))").tag(opt.value)
                    }
                }
                .pickerStyle(.segmented)
                .disabled(!appState.isDemoConnected)
            }
        }
        .xcCard()
    }

    private func riskTone(_ risk: RiskLevel) -> XCBadge.Tone {
        switch risk {
        case .low: return .success
        case .medium: return .accent
        case .high: return .caution
        case .critical: return .danger
        }
    }

    private func actionBar(ecu: ECUDescriptor, diffs: [ByteDiffEntry]) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    Task { await appState.createBackup(for: ecu, note: "详情页手动备份") }
                } label: {
                    Label("立即备份", systemImage: "square.and.arrow.down")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(XCTheme.surfaceSecondary)
                        .foregroundStyle(XCTheme.primaryText)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                if !diffs.isEmpty {
                    Button {
                        appState.discardStagedChanges(for: ecu)
                    } label: {
                        Text("撤销暂存")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(XCTheme.surfaceSecondary)
                            .foregroundStyle(XCTheme.secondaryText)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                }
            }

            Button {
                showDryRunSheet = true
            } label: {
                HStack {
                    Image(systemName: appState.isDemoConnected ? "play.circle.fill" : "lock.fill")
                    Text(
                        appState.isDemoConnected
                            ? "Diff 预览与 Dry-Run 流程（\(diffs.count) 处变更）"
                            : "第一期真车只读（点击查看拦截报告）"
                    )
                }
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(diffs.isEmpty && appState.isDemoConnected ? XCTheme.surfaceSecondary : XCTheme.accent)
                .foregroundStyle(diffs.isEmpty && appState.isDemoConnected ? XCTheme.secondaryText : Color.white)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .disabled(diffs.isEmpty && appState.isDemoConnected)
        }
    }

    private func placeholderCard(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(XCTheme.secondaryText)
            .frame(maxWidth: .infinity, alignment: .leading)
            .xcCard()
    }
}
