import SwiftUI
import XuanCodeCore

/// 全屏入口连接页：选择连接方式、查看三阶段光扫进度、品牌化失败重试与安全引导。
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
                    brandHeroCard
                        .xcStaggered(index: 0)

                    if appState.connectionStage.isInProgress {
                        connectionProgressCard
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    } else if case .failed(let reason) = appState.connectionStage {
                        connectionFailureCard(reason: reason)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }

                    if appState.selectedTransportKind == .demo {
                        XCDemoBanner(message: DemoVehicleFixture.disclaimer)
                            .xcStaggered(index: 1)
                    } else if appState.selectedTransportKind == .enet {
                        XCReadOnlyBanner()
                            .xcStaggered(index: 1)
                    }

                    transportSelectionSection
                        .xcStaggered(index: 2)

                    if appState.selectedTransportKind == .enet {
                        enetConfigCard
                            .transition(.opacity.combined(with: .scale(scale: 0.98)))
                    }

                    primaryActionButton
                        .xcStaggered(index: 3)

                    guideEntryCard
                        .xcStaggered(index: 4)

                    versionFooter
                        .xcStaggered(index: 5)
                }
                .padding(XCSpacing.lg)
                .padding(.bottom, 12)
            }
            .xcFullScreenCanvas()
            .navigationTitle("XuanCode")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        XCHaptics.light()
                        showGuide = true
                    } label: {
                        Label("安全引导", systemImage: "checklist")
                            .font(.subheadline.weight(.medium))
                    }
                }
            }
            .sheet(isPresented: $showGuide) {
                ConnectionGuideSheet()
            }
            .onAppear {
                VehicleModelCache.shared.preloadIfNeeded()
            }
        }
    }

    private var brandHeroCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("你的车，你做主")
                        .font(XCType.display)
                        .foregroundStyle(XCTheme.primaryText)
                    Text("2024 G28 LCI 330Li · B48")
                        .font(XCType.caption)
                        .foregroundStyle(XCTheme.secondaryText)
                }
                Spacer(minLength: 8)
                statusBadge
            }

            // 精致 G28 侧轮廓微缩视觉条
            ZStack {
                RoundedRectangle(cornerRadius: XCRadius.sm, style: .continuous)
                    .fill(XCTheme.surfaceSecondary)
                    .frame(height: 68)
                G28SideSilhouetteShape()
                    .stroke(XCTheme.accent.opacity(0.65), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
                    .frame(width: 176, height: 56)
                    .offset(y: 3)
            }

            HStack {
                Text(connectionSubtitle)
                    .font(XCType.caption)
                    .foregroundStyle(appState.statusBannerMessage != nil && !appState.connectionStage.isInProgress && !isFailed ? XCTheme.accent : XCTheme.secondaryText)
                Spacer()
                if appState.selectedTransportKind == .enet {
                    Text("只读保护")
                        .font(XCType.micro)
                        .foregroundStyle(XCTheme.secondaryText)
                }
            }
        }
        .xcCard(padding: 16, cornerRadius: XCRadius.lg, elevated: true)
    }

    private var connectionSubtitle: String {
        if let msg = appState.statusBannerMessage, !appState.connectionStage.isInProgress && !isFailed {
            return msg
        }
        switch appState.connectionStage {
        case .idle:
            return "选择连接通道并确认诊断模式就绪"
        case .probing, .readingIdentity, .scanningECUs:
            return appState.connectionStage.statusText
        case .connected:
            return "连接完成，正在启动整车光扫…"
        case .failed:
            return "连接未成功，请检查设备后重试"
        }
    }

    @ViewBuilder
    private var statusBadge: some View {
        switch appState.connectionStage {
        case .idle:
            XCBadge(text: "待连接", tone: .neutral)
        case .probing, .readingIdentity, .scanningECUs:
            XCBadge(text: "连接中", tone: .accent)
        case .connected:
            XCBadge(text: "已就绪", tone: .success)
        case .failed:
            XCBadge(text: "未连接", tone: .danger)
        }
    }

    private var connectionProgressCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                HStack(spacing: 8) {
                    Image(systemName: "wave.3.right")
                        .font(.subheadline.weight(XCTheme.iconWeight))
                        .foregroundStyle(XCTheme.accent)
                    Text(appState.connectionStage.statusText)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(XCTheme.primaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                Spacer(minLength: 6)
                XCRollingNumberText(
                    value: "\(Int(appState.connectionStage.progressValue * 100))%",
                    font: XCType.mono,
                    color: XCTheme.accent
                )
            }

            XCScanProgressBar(progress: appState.connectionStage.progressValue)

            HStack(spacing: 10) {
                progressStepItem(index: 1, title: "通道探测")
                progressStepItem(index: 2, title: "读取车辆")
                progressStepItem(index: 3, title: "扫描 ECU")
            }
        }
        .xcCard(padding: 14, cornerRadius: XCRadius.md, elevated: true)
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
            .foregroundStyle(isCompleted ? XCTheme.success : (isActive ? XCTheme.accent : XCTheme.tertiaryText))

            Text(title)
                .font(.caption2.weight(isActive ? .semibold : .regular))
                .foregroundStyle(isActive || isCompleted ? XCTheme.primaryText : XCTheme.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func connectionFailureCard(reason: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle")
                    .foregroundStyle(XCTheme.danger)
                    .font(.title3.weight(XCTheme.iconWeight))
                VStack(alignment: .leading, spacing: 4) {
                    Text("未能与车辆建立握手")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(XCTheme.danger)
                    Text(reason)
                        .font(.caption)
                        .foregroundStyle(XCTheme.primaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }

            HStack(spacing: 10) {
                Button {
                    XCHaptics.light()
                    Task { await appState.connect() }
                } label: {
                    Label("重试连接", systemImage: "arrow.clockwise")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(XCTheme.accent)
                        .foregroundStyle(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: XCRadius.sm, style: .continuous))
                }
                .buttonStyle(XCPressableCardStyle(scale: 0.97, withHaptic: false))

                if appState.selectedTransportKind != .demo {
                    Button {
                        XCHaptics.light()
                        appState.selectTransportKind(.demo)
                        Task { await appState.connect() }
                    } label: {
                        Text("体验演示车辆")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(XCTheme.surfaceSecondary)
                            .foregroundStyle(XCTheme.primaryText)
                            .clipShape(RoundedRectangle(cornerRadius: XCRadius.sm, style: .continuous))
                    }
                    .buttonStyle(XCPressableCardStyle(scale: 0.97, withHaptic: false))
                }
            }
        }
        .padding(14)
        .background(XCTheme.danger.opacity(0.08))
        .overlay(
            RoundedRectangle(cornerRadius: XCRadius.md, style: .continuous)
                .strokeBorder(XCTheme.danger.opacity(0.28), lineWidth: 0.9)
        )
        .clipShape(RoundedRectangle(cornerRadius: XCRadius.md, style: .continuous))
    }

    private var transportSelectionSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("选择连接方式")
                .font(.caption.weight(.semibold))
                .foregroundStyle(XCTheme.secondaryText)
                .padding(.horizontal, 2)

            ForEach(ConnectionTransportKind.allCases) { kind in
                let isSelected = appState.selectedTransportKind == kind
                Button {
                    XCHaptics.selection()
                    appState.selectTransportKind(kind)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: iconName(for: kind))
                            .font(.title3.weight(XCTheme.iconWeight))
                            .foregroundStyle(isSelected ? XCTheme.accent : XCTheme.secondaryText)
                            .frame(width: 30)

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
                            .foregroundStyle(isSelected ? XCTheme.accent : XCTheme.borderStrong)
                            .font(.title3)
                    }
                    .padding(14)
                    .background(XCTheme.surface)
                    .overlay(
                        RoundedRectangle(cornerRadius: XCRadius.md, style: .continuous)
                            .strokeBorder(isSelected ? XCTheme.accent : XCTheme.border, lineWidth: isSelected ? 1.5 : 0.8)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: XCRadius.md, style: .continuous))
                }
                .buttonStyle(XCPressableCardStyle(scale: 0.985, withHaptic: false))
                .disabled(appState.isBusy)
            }
        }
    }

    private func iconName(for kind: ConnectionTransportKind) -> String {
        switch kind {
        case .demo: return "car.side"
        case .enet: return "wifi.router"
        case .bleReserved: return "dot.radiowaves.left.and.right"
        }
    }

    private func description(for kind: ConnectionTransportKind) -> String {
        switch kind {
        case .demo:
            return "内置合成演示车，完整体验四大模块、3D 互动、Dry-Run 与回滚。"
        case .enet:
            return "HSFZ (6801) 与 DoIP (13400) 双探测；真车模式严格只读。"
        case .bleReserved:
            return "接口已抽象预留，真机 BLE 适配器通信将在后续接入。"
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
                    .padding(9)
                    .background(XCTheme.surfaceSecondary)
                    .clipShape(RoundedRectangle(cornerRadius: XCRadius.xs, style: .continuous))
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
            XCHaptics.medium()
            Task { await appState.connect() }
        } label: {
            HStack(spacing: 8) {
                if appState.isBusy {
                    ProgressView()
                        .tint(.white)
                } else if isFailed {
                    Image(systemName: "arrow.clockwise")
                } else {
                    Image(systemName: appState.selectedTransportKind == .demo ? "sparkles" : "cable.connector")
                }
                Text(primaryButtonTitle)
                    .font(.subheadline.weight(.semibold))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(XCTheme.accent)
            .foregroundStyle(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: XCRadius.sm, style: .continuous))
            .shadow(color: XCTheme.accent.opacity(0.28), radius: 12, x: 0, y: 5)
        }
        .buttonStyle(XCPressableCardStyle(scale: 0.98, withHaptic: false))
        .disabled(appState.isBusy)
    }

    private var primaryButtonTitle: String {
        if appState.isBusy {
            return "正在连接与扫描…"
        }
        if isFailed {
            return "重试连接"
        }
        return appState.selectedTransportKind == .demo ? "进入演示车辆" : "开始只读连接"
    }

    private var guideEntryCard: some View {
        Button {
            XCHaptics.light()
            showGuide = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "shield.checkered")
                    .font(.title3.weight(XCTheme.iconWeight))
                    .foregroundStyle(XCTheme.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text("G 系连接前安全引导")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(XCTheme.primaryText)
                    Text("诊断模式 · 蓄电池电压检查 · 断开第三方 CAN")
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
        .buttonStyle(XCPressableCardStyle(scale: 0.985, withHaptic: false))
    }

    private var versionFooter: some View {
        Text(versionFooterText)
            .font(.caption2)
            .monospacedDigit()
            .foregroundStyle(XCTheme.tertiaryText)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.top, 4)
    }

    private var versionFooterText: String {
        let shortVersion = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
            .flatMap { $0.isEmpty ? nil : $0 } ?? "0.2.0"
        let buildNumber = (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String)
            .flatMap { $0.isEmpty ? nil : $0 } ?? "5"
        return "XuanCode \(shortVersion) (\(buildNumber))"
    }
}
