import SwiftUI
import XuanCodeCore

/// 车身热点对应的编码分类抽屉：
/// - 展示该部位简介与 3D 互动演示开关（大灯/尾灯/后视镜）
/// - 列出当前数据库关联的演示编码参数（支持直接暂存并进入 Dry-Run）
/// - 提供直达对应 ECUDetailView 的工程入口
struct HotspotCategoryDrawer: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss

    let hotspot: VehicleHotspotKind

    @State private var showDryRunSheet = false

    private var linkedECU: ECUDescriptor? {
        appState.ecus.first { $0.shortName == hotspot.ecuShortName }
    }

    private var linkedRuleSet: ECUCodingRuleSet? {
        guard let ecu = linkedECU else { return nil }
        return appState.ruleSet(for: ecu)
    }

    private var matchedParameters: [CodingParameter] {
        guard let ruleSet = linkedRuleSet else { return [] }
        let preferred = ruleSet.parameters.filter { hotspot.relatedParameterIDs.contains($0.id) }
        return preferred.isEmpty ? ruleSet.parameters : preferred
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // 头部摘要
                    HStack(spacing: 12) {
                        Image(systemName: hotspot.iconName)
                            .font(.title2.weight(XCTheme.iconWeight))
                            .foregroundStyle(.white)
                            .frame(width: 46, height: 46)
                            .background(XCTheme.accent)
                            .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))

                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text("\(hotspot.title)编码分类")
                                    .font(XCType.title)
                                    .foregroundStyle(XCTheme.primaryText)
                                XCBadge(text: hotspot.ecuShortName, tone: .accent)
                            }
                            Text(hotspot.summary)
                                .font(.caption)
                                .foregroundStyle(XCTheme.secondaryText)
                        }
                        Spacer(minLength: 0)
                    }
                    .xcCard()

                    // 3D 实时互动控制（对应大灯/尾灯/后视镜）
                    hardwarePreviewControls

                    // 匹配当前数据库的编码参数
                    if let ecu = linkedECU, !matchedParameters.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("关联编码项")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(XCTheme.secondaryText)
                                Spacer()
                                if ecu.isDemoData {
                                    XCBadge(text: "DEMO 占位", tone: .accent)
                                }
                            }

                            ForEach(matchedParameters) { param in
                                parameterRow(ecu: ecu, parameter: param)
                            }

                            let diffs = appState.diffs(for: ecu)
                            if !diffs.isEmpty && appState.isDemoConnected {
                                Button {
                                    XCHaptics.medium()
                                    showDryRunSheet = true
                                } label: {
                                    HStack {
                                        Image(systemName: "play.circle.fill")
                                        Text("预览 Diff 与 Dry-Run（\(diffs.count) 处变更）")
                                            .font(.subheadline.weight(.semibold))
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(XCTheme.accent)
                                    .foregroundStyle(.white)
                                    .clipShape(RoundedRectangle(cornerRadius: XCRadius.sm, style: .continuous))
                                }
                                .buttonStyle(XCPressableCardStyle(scale: 0.98, withHaptic: false))
                            }
                        }
                    }

                    // 灵感清单
                    VStack(alignment: .leading, spacing: 8) {
                        Text("常见热门调校方向")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(XCTheme.secondaryText)
                        VStack(spacing: 6) {
                            ForEach(hotspot.showcaseItems, id: \.self) { item in
                                HStack(spacing: 8) {
                                    Circle()
                                        .fill(XCTheme.accent)
                                        .frame(width: 5, height: 5)
                                    Text(item)
                                        .font(.caption)
                                        .foregroundStyle(XCTheme.primaryText)
                                    Spacer()
                                    Text("演示")
                                        .font(XCType.micro)
                                        .foregroundStyle(XCTheme.tertiaryText)
                                }
                                .padding(.vertical, 4)
                            }
                        }
                        .xcCard(padding: 12)
                    }

                    // 直达 ECU 完整检查器
                    if let ecu = linkedECU {
                        NavigationLink {
                            ECUDetailView(ecuID: ecu.id)
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "cpu")
                                    .foregroundStyle(XCTheme.accent)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("打开 \(ecu.shortName) 完整检查器")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(XCTheme.primaryText)
                                    Text("基础开关 / 专家字节与 8-bit 比特位视图")
                                        .font(.caption2)
                                        .foregroundStyle(XCTheme.secondaryText)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(XCTheme.tertiaryText)
                            }
                            .xcCard(padding: 12)
                        }
                        .buttonStyle(XCPressableCardStyle(scale: 0.985))
                    }
                }
                .padding(16)
            }
            .background(XCTheme.canvas.ignoresSafeArea())
            .navigationTitle(hotspot.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .sheet(isPresented: $showDryRunSheet) {
                if let ecu = linkedECU {
                    WriteDryRunSheet(ecu: ecu)
                }
            }
        }
    }

    @ViewBuilder
    private var hardwarePreviewControls: some View {
        switch hotspot {
        case .headlights:
            Toggle(isOn: Binding(
                get: { appState.vehicleHardware.headlightsOn },
                set: { newVal in
                    XCHaptics.light()
                    withAnimation(XCTheme.springQuick) {
                        appState.vehicleHardware.headlightsOn = newVal
                    }
                }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("3D 大灯点亮预览")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(XCTheme.primaryText)
                    Text("实时点亮前灯组并在地面投射冷白光效")
                        .font(.caption2)
                        .foregroundStyle(XCTheme.secondaryText)
                }
            }
            .tint(XCTheme.accent)
            .xcCard(padding: 12)

        case .taillights:
            Toggle(isOn: Binding(
                get: { appState.vehicleHardware.brakeLightsOn },
                set: { newVal in
                    XCHaptics.light()
                    withAnimation(XCTheme.springQuick) {
                        appState.vehicleHardware.brakeLightsOn = newVal
                    }
                }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("3D 刹车灯 / 尾灯点亮预览")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(XCTheme.primaryText)
                    Text("实时点亮尾灯与高位刹车灯并投射红光")
                        .font(.caption2)
                        .foregroundStyle(XCTheme.secondaryText)
                }
            }
            .tint(XCTheme.danger)
            .xcCard(padding: 12)

        case .mirrors:
            Toggle(isOn: Binding(
                get: { appState.vehicleHardware.mirrorsFolded },
                set: { newVal in
                    XCHaptics.light()
                    withAnimation(XCTheme.springQuick) {
                        appState.vehicleHardware.mirrorsFolded = newVal
                    }
                }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("3D 后视镜折叠预览")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(XCTheme.primaryText)
                    Text("降级模型支持铰链实转 65°；USDZ 模型以转向灯条与浮标模拟")
                        .font(.caption2)
                        .foregroundStyle(XCTheme.secondaryText)
                }
            }
            .tint(XCTheme.caution)
            .xcCard(padding: 12)

        default:
            EmptyView()
        }
    }

    private func parameterRow(ecu: ECUDescriptor, parameter: CodingParameter) -> some View {
        let groups = appState.workingDataGroups(for: ecu)
        let currentVal: UInt8? = {
            guard let g = groups.first(where: { $0.id == parameter.datagroup }),
                  parameter.byteOffset >= 0 && parameter.byteOffset < g.bytes.count else {
                return nil
            }
            return try? BitMaskEngine.readValue(from: g.bytes[parameter.byteOffset], mask: parameter.mask)
        }()

        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(parameter.name.replacingOccurrences(of: "示例：", with: ""))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(XCTheme.primaryText)
                    Text("\(parameter.hexDataGroup)[\(parameter.byteOffset)] &\(parameter.hexMask)")
                        .font(XCType.monoSmall)
                        .foregroundStyle(XCTheme.secondaryText)
                }
                Spacer()
                XCBadge(text: parameter.riskLevel.displayName, tone: parameter.riskLevel == .low ? .success : .caution)
            }

            if !parameter.options.isEmpty {
                let selectedValue = currentVal ?? parameter.options[0].value
                Picker(parameter.name, selection: Binding(
                    get: { selectedValue },
                    set: { newValue in
                        XCHaptics.selection()
                        appState.stageParameterValue(ecu: ecu, parameter: parameter, value: newValue)
                    }
                )) {
                    ForEach(parameter.options) { opt in
                        Text(opt.label).tag(opt.value)
                    }
                }
                .pickerStyle(.segmented)
                .disabled(!appState.isDemoConnected)
            }
        }
        .xcCard(padding: 12)
    }
}
