import SwiftUI

/// Health 健康模块主页：
/// - 健康评分大数字（滚动计数 + 精度圆环 + 四维子项）
/// - 故障码大白话解读卡片（含维修费用预估演示、展开详情、标记已阅）
/// - CBS 保养提醒
/// - 车辆健康报告页入口
struct HealthHomeView: View {
    @EnvironmentObject private var appState: AppState
    @State private var expandedDTCIDs: Set<String> = []
    @State private var showReportSheet = false

    private var scoreColor: Color {
        let s = appState.healthScore
        if s >= 88 { return XCTheme.success }
        if s >= 72 { return XCTheme.accent }
        return XCTheme.caution
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    scoreHeroCard
                        .xcStaggered(index: 0)

                    if appState.isHealthScanning {
                        XCBrandedStateView(
                            style: .loading,
                            icon: "waveform.path.ecg",
                            title: "正在执行全车健康复检…",
                            subtitle: "校验 BDC_BODY3、KOMBI、IHKA4 演示状态与蓄电池电压"
                        )
                        .xcCard()
                    } else {
                        dtcSection
                            .xcStaggered(index: 1)

                        maintenanceSection
                            .xcStaggered(index: 2)

                        reportEntryButton
                            .xcStaggered(index: 3)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 96)
            }
            .background(XCTheme.canvas.ignoresSafeArea())
            .navigationTitle("Health 健康")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await appState.rescanHealthDemo() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.subheadline.weight(.medium))
                    }
                    .disabled(appState.isHealthScanning)
                    .accessibilityLabel("重新扫描")
                }
            }
            .sheet(isPresented: $showReportSheet) {
                VehicleHealthReportView()
            }
        }
    }

    private var scoreHeroCard: some View {
        VStack(spacing: 16) {
            HStack(spacing: 18) {
                ZStack {
                    Circle()
                        .stroke(XCTheme.surfaceSecondary, lineWidth: 10)
                    Circle()
                        .trim(from: 0, to: CGFloat(appState.healthScore) / 100.0)
                        .stroke(
                            scoreColor,
                            style: StrokeStyle(lineWidth: 10, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .animation(XCTheme.springStandard, value: appState.healthScore)

                    VStack(spacing: 0) {
                        XCRollingNumberText(
                            value: "\(appState.healthScore)",
                            font: XCType.heroNumber,
                            color: XCTheme.primaryText
                        )
                        Text("健康评分")
                            .font(XCType.micro)
                            .foregroundStyle(XCTheme.secondaryText)
                    }
                }
                .frame(width: 124, height: 124)

                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Text(appState.healthScore >= 88 ? "整车状态良好" : "建议关注提示项")
                            .font(XCType.title)
                            .foregroundStyle(XCTheme.primaryText)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    HStack(spacing: 6) {
                        XCBadge(text: "DEMO", tone: .accent)
                        Text("\(appState.activeDTCCount) 项待关注")
                            .font(.caption)
                            .foregroundStyle(XCTheme.secondaryText)
                    }
                    Text("上次复检：\(appState.lastHealthScanDate.formatted(date: .omitted, time: .shortened))")
                        .font(.caption2)
                        .foregroundStyle(XCTheme.tertiaryText)

                    Button {
                        Task { await appState.rescanHealthDemo() }
                    } label: {
                        Label("一键体检", systemImage: "stethoscope")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(XCTheme.accent)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(XCPressableCardStyle(scale: 0.95, withHaptic: false))
                    .disabled(appState.isHealthScanning)
                }
                Spacer(minLength: 0)
            }

            Divider().overlay(XCTheme.border)

            // 四维状态摘要
            HStack(spacing: 8) {
                subMetric(title: "动力系统", value: "正常", color: XCTheme.success)
                subMetric(title: "车身电子", value: "2 提示", color: XCTheme.caution)
                subMetric(
                    title: "参考电压",
                    value: String(format: "%.1fV", appState.preconditions.batteryVoltageVolts),
                    color: appState.preconditions.batteryVoltageVolts >= 12.4 ? XCTheme.success : XCTheme.caution
                )
                subMetric(title: "底盘安全", value: "正常", color: XCTheme.success)
            }
        }
        .xcCard(padding: 16, cornerRadius: XCRadius.lg, elevated: true)
    }

    private func subMetric(title: String, value: String, color: Color) -> some View {
        VStack(spacing: 3) {
            Text(title)
                .font(XCType.micro)
                .foregroundStyle(XCTheme.secondaryText)
            HStack(spacing: 4) {
                Circle()
                    .fill(color)
                    .frame(width: 5, height: 5)
                Text(value)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(XCTheme.primaryText)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(XCTheme.surfaceSecondary)
        .clipShape(RoundedRectangle(cornerRadius: XCRadius.xs, style: .continuous))
    }

    // MARK: - 故障码大白话解读

    private var dtcSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("故障码大白话解读")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(XCTheme.secondaryText)
                Spacer()
                Text("费用为演示预估")
                    .font(XCType.micro)
                    .foregroundStyle(XCTheme.tertiaryText)
            }

            ForEach(appState.dtcRecords) { record in
                let expanded = expandedDTCIDs.contains(record.id)
                VStack(alignment: .leading, spacing: 8) {
                    Button {
                        XCHaptics.light()
                        withAnimation(XCTheme.springQuick) {
                            if expanded {
                                expandedDTCIDs.remove(record.id)
                            } else {
                                expandedDTCIDs.insert(record.id)
                            }
                        }
                    } label: {
                        HStack(alignment: .top, spacing: 10) {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(record.code)
                                        .font(XCType.mono)
                                        .foregroundStyle(record.isAcknowledged ? XCTheme.secondaryText : XCTheme.accent)
                                    XCBadge(text: record.ecuShortName, tone: .neutral)
                                    XCBadge(
                                        text: record.isAcknowledged ? "已阅" : record.severity.label,
                                        tone: record.isAcknowledged ? .success : record.severity.tone
                                    )
                                }
                                Text(record.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(record.isAcknowledged ? XCTheme.secondaryText : XCTheme.primaryText)
                                    .multilineTextAlignment(.leading)
                            }
                            Spacer()
                            Image(systemName: expanded ? "chevron.up" : "chevron.down")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(XCTheme.tertiaryText)
                                .padding(.top, 4)
                        }
                    }
                    .buttonStyle(.plain)

                    Text(record.plainExplanation)
                        .font(.caption)
                        .foregroundStyle(XCTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack {
                        Label("预估费用：\(record.estimatedCostRange)", systemImage: "yensign.circle")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(XCTheme.primaryText)
                        Spacer()
                        Button {
                            appState.toggleAcknowledgeDTC(id: record.id)
                        } label: {
                            Text(record.isAcknowledged ? "恢复提醒" : "标记已阅")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(XCTheme.accent)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(XCTheme.accentSoft)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }

                    if expanded {
                        VStack(alignment: .leading, spacing: 6) {
                            Divider().overlay(XCTheme.border)
                            Text("常见原因")
                                .font(XCType.micro)
                                .foregroundStyle(XCTheme.secondaryText)
                            ForEach(record.possibleCauses, id: \.self) { cause in
                                Text("• \(cause)")
                                    .font(.caption2)
                                    .foregroundStyle(XCTheme.primaryText)
                            }
                            Text("行车影响：\(record.drivingImpact)")
                                .font(.caption2)
                                .foregroundStyle(XCTheme.secondaryText)
                            Text("建议时机：\(record.recommendedTiming)")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(XCTheme.accent)
                        }
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
                .opacity(record.isAcknowledged ? 0.72 : 1.0)
                .xcCard(padding: 13)
            }
        }
    }

    // MARK: - CBS 保养提醒

    private var maintenanceSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("保养提醒（CBS 模拟）")
                .font(.caption.weight(.semibold))
                .foregroundStyle(XCTheme.secondaryText)

            VStack(spacing: 12) {
                ForEach(appState.maintenanceItems) { item in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Image(systemName: item.iconName)
                                .font(.caption.weight(XCTheme.iconWeight))
                                .foregroundStyle(item.isUrgent ? XCTheme.caution : XCTheme.accent)
                                .frame(width: 20)
                            Text(item.title)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(XCTheme.primaryText)
                            Spacer()
                            Text("剩 \(item.remainingKM) km")
                                .font(XCType.monoSmall)
                                .foregroundStyle(item.isUrgent ? XCTheme.caution : XCTheme.primaryText)
                        }

                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(XCTheme.surfaceSecondary)
                                Capsule()
                                    .fill(item.isUrgent ? XCTheme.caution : XCTheme.accent)
                                    .frame(width: max(8, geo.size.width * item.remainingRatio))
                            }
                        }
                        .frame(height: 5)

                        HStack {
                            Text(item.note)
                                .font(.caption2)
                                .foregroundStyle(XCTheme.secondaryText)
                            Spacer()
                            Text("约 \(item.remainingDays) 天")
                                .font(.caption2)
                                .foregroundStyle(XCTheme.tertiaryText)
                        }
                    }
                }
            }
            .xcCard(padding: 14)
        }
    }

    private var reportEntryButton: some View {
        Button {
            XCHaptics.medium()
            showReportSheet = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "doc.text.magnifyingglass")
                Text("生成车辆健康报告")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(XCTheme.accent)
            .foregroundStyle(.white)
            .clipShape(RoundedRectangle(cornerRadius: XCRadius.sm, style: .continuous))
        }
        .buttonStyle(XCPressableCardStyle(scale: 0.98, withHaptic: false))
    }
}
