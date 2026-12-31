import SwiftUI

/// 车辆健康体检报告页（支持一键分享文本报告）。
struct VehicleHealthReportView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // 报告抬头
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("XuanCode 车辆体检报告")
                                    .font(XCType.title)
                                    .foregroundStyle(XCTheme.primaryText)
                                Text(appState.lastHealthScanDate.formatted(date: .long, time: .shortened))
                                    .font(.caption2)
                                    .foregroundStyle(XCTheme.secondaryText)
                            }
                            Spacer()
                            XCBadge(text: "DEMO", tone: .accent)
                        }

                        Divider().overlay(XCTheme.border)

                        HStack {
                            reportMeta(title: "综合评分", value: "\(appState.healthScore) / 100")
                            Spacer()
                            reportMeta(
                                title: "VIN（打码）",
                                value: appState.vehicleIdentity.map { VINMasker.mask($0.vin) } ?? "未连接"
                            )
                            Spacer()
                            reportMeta(title: "在线 ECU", value: "\(appState.ecus.count) 个")
                        }
                    }
                    .xcCard(padding: 16, cornerRadius: XCRadius.lg, elevated: true)

                    // 控制单元矩阵
                    VStack(alignment: .leading, spacing: 8) {
                        Text("控制单元通信快照")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(XCTheme.secondaryText)
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                            ForEach(appState.ecus) { ecu in
                                HStack {
                                    Circle()
                                        .fill(ecu.safetyClass.isCodingBlocked ? XCTheme.caution : XCTheme.success)
                                        .frame(width: 6, height: 6)
                                    Text(ecu.shortName)
                                        .font(XCType.monoSmall)
                                        .foregroundStyle(XCTheme.primaryText)
                                    Spacer()
                                    Text(ecu.hexAddress)
                                        .font(.system(size: 9, design: .monospaced))
                                        .foregroundStyle(XCTheme.tertiaryText)
                                }
                                .padding(10)
                                .background(XCTheme.surfaceSecondary)
                                .clipShape(RoundedRectangle(cornerRadius: XCRadius.xs, style: .continuous))
                            }
                        }
                        .xcCard(padding: 12)
                    }

                    // 故障码与费用汇总
                    VStack(alignment: .leading, spacing: 8) {
                        Text("故障解读与检修建议")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(XCTheme.secondaryText)
                        VStack(spacing: 10) {
                            ForEach(appState.dtcRecords) { dtc in
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text("\(dtc.code) · \(dtc.title)")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(XCTheme.primaryText)
                                        Spacer()
                                        Text(dtc.estimatedCostRange)
                                            .font(XCType.monoSmall)
                                            .foregroundStyle(XCTheme.accent)
                                    }
                                    Text(dtc.plainExplanation)
                                        .font(.caption2)
                                        .foregroundStyle(XCTheme.secondaryText)
                                }
                                if dtc.id != appState.dtcRecords.last?.id {
                                    Divider().overlay(XCTheme.border)
                                }
                            }
                        }
                        .xcCard(padding: 12)
                    }

                    // 保养计划摘要
                    VStack(alignment: .leading, spacing: 8) {
                        Text("近期保养计划")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(XCTheme.secondaryText)
                        VStack(spacing: 8) {
                            ForEach(appState.maintenanceItems) { item in
                                HStack {
                                    Text(item.title)
                                        .font(.caption)
                                        .foregroundStyle(XCTheme.primaryText)
                                    Spacer()
                                    Text("剩 \(item.remainingKM) km / \(item.remainingDays) 天")
                                        .font(XCType.monoSmall)
                                        .foregroundStyle(item.isUrgent ? XCTheme.caution : XCTheme.secondaryText)
                                }
                            }
                        }
                        .xcCard(padding: 12)
                    }

                    Text("说明：本报告中故障码解读、维修费用区间与 CBS 保养数值为 DEMO 演示占位数据，不替代专业维修站实车检测。")
                        .font(.caption2)
                        .foregroundStyle(XCTheme.tertiaryText)
                        .padding(.horizontal, 4)
                }
                .padding(16)
            }
            .background(XCTheme.canvas.ignoresSafeArea())
            .navigationTitle("健康报告")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    ShareLink(item: appState.generateHealthReportText()) {
                        Label("导出", systemImage: "square.and.arrow.up")
                            .font(.subheadline)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
    }

    private func reportMeta(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(XCType.micro)
                .foregroundStyle(XCTheme.tertiaryText)
            Text(value)
                .font(XCType.monoSmall)
                .foregroundStyle(XCTheme.primaryText)
        }
    }
}
