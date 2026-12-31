import SwiftUI
import XuanCodeCore

/// 全屏入口连接页：选择连接方式、查看三阶段连接进度、失败内联重试与安全引导。
struct ConnectionView: View {
    @EnvironmentObject private var appState: AppState
    @State private var showGuide = false

    private var isFailed: Bool {
        if case .failed = appState.connectionStage { return true }
        return false
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    brandHeaderCard

                    if appState.connectionStage.isInProgress {
                        connectionProgressCard
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    } else if case .failed(let reason) = appState.connectionStage {
                        connectionFailureCard(reason: reason)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }

                    if appState.selectedTransportKind == .demo {
                        XCDemoBanner(message: DemoVehicleFixture.disclaimer)
                    } else if appState.selectedTransportKind == .enet {
                        XCReadOnlyBanner()
                    }

                    transportSelectionSection

                    if appState.selectedTransportKind == .enet {
                        enetConfigCard
                    }

                    primaryActionButton

                    guideEntryCard
                }
                .padding(16)
            }
            .background(XCTheme.canvas.ignoresSafeArea())
            .navigationTitle("XuanCode")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showGuide = true
                    } label: {
                        Label("连接引导", systemImage: "checklist")
                    }
                }
            }
            .sheet(isPresented: $showGuide) {
                ConnectionGuideSheet()
            }
        }
    }

    private var brandHeaderCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("2024 G28 LCI 330Li · B48")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(XCTheme.primaryText)
                    Text(connectionSubtitle)
                        .font(.caption)
                        .foregroundStyle(XCTheme.secondaryText)
                }
                Spacer(minLength: 8)
                statusBadge
            }

            if let msg = appState.statusBannerMessage, !appState.connectionStage.isInProgress && !isFailed {
                Text(msg)
                    .font(.caption)
                    .foregroundStyle(XCTheme.accent)
            }
        }
        .xcCard()
    }

    private var connectionSubtitle: String {
        switch appState.connectionStage {
        case .idle:
            return "选择连接通道并确认诊断模式就绪后开始连接"
        case .probing, .readingIdentity, .scanningECUs:
            return appState.connectionStage.statusText
        case .connected:
            return "连接完成，正在进入车辆概览…"
        case .failed:
            return "连接未成功，请检查设备后重试"
        }
    }

    @ViewBuilder
    private var statusBadge: some View {
        switch appState.connectionStage {
        case .idle:
            XCBadge(text: "未连接", tone: .neutral)
        case .probing, .readingIdentity, .scanningECUs:
            XCBadge(text: "连接中", tone: .accent)
        case .connected:
            XCBadge(text: "已连接", tone: .success)
        case .failed:
            XCBadge(text: "连接失败", tone: .danger)
        }
    }

    private var connectionProgressCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                HStack(spacing: 8) {
                    ProgressView()
                        .scaleEffect(0.85)
                    Text(appState.connectionStage.statusText)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(XCTheme.primaryText)
                }
                Spacer()
                Text("\(Int(appState.connectionStage.progressValue * 100))%")
                    .font(.system(.caption, design: .monospaced).weight(.bold))
                    .foregroundStyle(XCTheme.accent)
            }

            ProgressView(value: appState.connectionStage.progressValue)
                .tint(XCTheme.accent)

            HStack(spacing: 10) {
                progressStepItem(index: 1, title: "通道探测")
                progressStepItem(index: 2, title: "读取车辆")
                progressStepItem(index: 3, title: "扫描 ECU")
            }
        }
        .xcCard()
    }

    private func progressStepItem(index: Int, title: String) -> some View {
        let current = appState.connectionStage.stepIndex
        let isCompleted = current > index
        let isActive = current == index

        return HStack(spacing: 5) {
            Image(
                systemName: isCompleted
                    ? "checkmark.circle.fill"
                    : (isActive ? "circle.dotted.circle.fill" : "circle")
            )
            .font(.caption)
            .foregroundStyle(isCompleted ? Color.green : (isActive ? XCTheme.accent : XCTheme.secondaryText))

            Text(title)
                .font(.caption2.weight(isActive ? .semibold : .regular))
                .foregroundStyle(isActive || isCompleted ? XCTheme.primaryText : XCTheme.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func connectionFailureCard(reason: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
                    .font(.title3)
                VStack(alignment: .leading, spacing: 4) {
                    Text("连接失败")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.red)
                    Text(reason)
                        .font(.caption)
                        .foregroundStyle(XCTheme.primaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }

            HStack(spacing: 10) {
                Button {
                    Task { await appState.connect() }
                } label: {
                    Label("重试连接", systemImage: "arrow.clockwise")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(XCTheme.accent)
                        .foregroundStyle(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }

                if appState.selectedTransportKind != .demo {
                    Button {
                        appState.selectTransportKind(.demo)
                        Task { await appState.connect() }
                    } label: {
                        Text("切换至演示车辆体验")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(XCTheme.surfaceSecondary)
                            .foregroundStyle(XCTheme.primaryText)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
            }
        }
        .padding(14)
        .background(Color.red.opacity(0.07))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.red.opacity(0.28), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var transportSelectionSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("选择连接方式")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(XCTheme.secondaryText)

            ForEach(ConnectionTransportKind.allCases) { kind in
                let isSelected = appState.selectedTransportKind == kind
                Button {
                    appState.selectTransportKind(kind)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: iconName(for: kind))
                            .font(.title3)
                            .foregroundStyle(isSelected ? XCTheme.accent : XCTheme.secondaryText)
                            .frame(width: 28)

                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(kind.displayName)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(XCTheme.primaryText)
                                XCBadge(
                                    text: kind.shortTag,
                                    tone: kind == .demo ? .accent : (kind == .enet ? .neutral : .caution)
                                )
                            }
                            Text(description(for: kind))
                                .font(.caption)
                                .foregroundStyle(XCTheme.secondaryText)
                                .multilineTextAlignment(.leading)
                        }
                        Spacer()
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(isSelected ? XCTheme.accent : XCTheme.border)
                            .font(.title3)
                    }
                    .padding(14)
                    .background(XCTheme.surface)
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(isSelected ? XCTheme.accent : XCTheme.border, lineWidth: isSelected ? 1.5 : 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(appState.isBusy)
            }
        }
    }

    private func iconName(for kind: ConnectionTransportKind) -> String {
        switch kind {
        case .demo: return "car.side.fill"
        case .enet: return "wifi.router"
        case .bleReserved: return "dot.radiowaves.left.and.right"
        }
    }

    private func description(for kind: ConnectionTransportKind) -> String {
        switch kind {
        case .demo:
            return "内置合成演示车，走同一连接流程并标注演示车辆，支持备份、Diff、Dry-Run 与回滚。"
        case .enet:
            return "HSFZ (6801) 与 DoIP (13400) 双探测；第一期严格只读。"
        case .bleReserved:
            return "接口已抽象预留，真机 BLE 适配器通信将于第二期接入。"
        }
    }

    private var enetConfigCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("ENET 双探测配置")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(XCTheme.primaryText)

            HStack {
                Text("网关地址")
                    .font(.caption)
                    .foregroundStyle(XCTheme.secondaryText)
                    .frame(width: 72, alignment: .leading)
                TextField("169.254.199.99", text: $appState.enetConfig.host)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .font(.system(.subheadline, design: .monospaced))
                    .padding(8)
                    .background(XCTheme.surfaceSecondary)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("HSFZ 端口")
                        .font(.caption)
                        .foregroundStyle(XCTheme.secondaryText)
                    Text("\(appState.enetConfig.hsfzPort)")
                        .font(.system(.subheadline, design: .monospaced))
                        .foregroundStyle(XCTheme.primaryText)
                }
                Spacer()
                VStack(alignment: .leading, spacing: 4) {
                    Text("DoIP 端口")
                        .font(.caption)
                        .foregroundStyle(XCTheme.secondaryText)
                    Text("\(appState.enetConfig.doipPort)")
                        .font(.system(.subheadline, design: .monospaced))
                        .foregroundStyle(XCTheme.primaryText)
                }
                Spacer()
                VStack(alignment: .leading, spacing: 4) {
                    Text("诊断仪地址")
                        .font(.caption)
                        .foregroundStyle(XCTheme.secondaryText)
                    Text(String(format: "0x%04X", appState.enetConfig.testerAddress))
                        .font(.system(.subheadline, design: .monospaced))
                        .foregroundStyle(XCTheme.primaryText)
                }
            }
        }
        .xcCard()
    }

    private var primaryActionButton: some View {
        Button {
            Task { await appState.connect() }
        } label: {
            HStack(spacing: 8) {
                if appState.isBusy {
                    ProgressView()
                        .tint(.white)
                } else if isFailed {
                    Image(systemName: "arrow.clockwise")
                }
                Text(primaryButtonTitle)
                    .font(.subheadline.weight(.semibold))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(XCTheme.accent)
            .foregroundStyle(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .disabled(appState.isBusy)
    }

    private var primaryButtonTitle: String {
        if appState.isBusy {
            return "正在连接…"
        }
        if isFailed {
            return "重试连接"
        }
        return appState.selectedTransportKind == .demo ? "连接演示车辆" : "开始只读连接"
    }

    private var guideEntryCard: some View {
        Button {
            showGuide = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "shield.checkered")
                    .font(.title3)
                    .foregroundStyle(XCTheme.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text("G 系连接前安全引导")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(XCTheme.primaryText)
                    Text("诊断模式（不踩刹车连按启动键三次）· 电压检查 · 断开第三方 CAN")
                        .font(.caption)
                        .foregroundStyle(XCTheme.secondaryText)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(XCTheme.secondaryText)
            }
            .xcCard()
        }
        .buttonStyle(.plain)
    }
}
