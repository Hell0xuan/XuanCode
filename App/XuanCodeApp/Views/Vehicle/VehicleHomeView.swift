import SwiftUI
import XuanCodeCore

/// VIN 打码工具（默认遮盖中段字符，避免截屏/分享泄露敏感车架号）。
enum VINMasker {
    static func mask(_ vin: String) -> String {
        let trimmed = vin.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "••••" }
        if trimmed.count > 8 {
            return "\(trimmed.prefix(4))••••••\(trimmed.suffix(4))"
        }
        if trimmed.count > 4 {
            return "\(trimmed.prefix(2))••••\(trimmed.suffix(2))"
        }
        return "••••"
    }
}

/// 车辆主页二级路由（供车辆详情抽屉与 Studio 工作室复用）。
enum VehicleRoute: Hashable {
    case ecuList
    case backups
    case packetLogs
}

/// 全屏 3D 车辆首页（Studio 模块主舞台）：
/// - 车占满画面、无缝影棚地面 + 车底柔和阴影
/// - 顶部毛玻璃车辆信息浮层卡片 + 纯文字「断开」按钮
/// - 车身 7 大热点点击打开对应编码分类抽屉，绝对不挡拖动旋转
/// - 底部浮层支持车漆 5 色预览、大灯/刹车灯/后视镜折叠互动与 Studio 工作室入口
struct VehicleHomeView: View {
    @EnvironmentObject private var appState: AppState
    let identity: VehicleIdentity
    var isActive: Bool = true

    @State private var loadState: VehicleModelLoadState = VehicleModelCache.shared.isReady ? .loadedUSDZ : .loading
    @State private var resetToken = 0
    @State private var focusRequest: CameraFocusRequest?
    @State private var focusCounter = 0
    @State private var focusedHotspot: VehicleHotspotKind?
    @State private var showVehicleInfoSheet = false
    @State private var revealVIN = false

    var body: some View {
        ZStack {
            // 全屏 3D 车辆影棚舞台
            Vehicle3DStageView(
                hardwareState: appState.vehicleHardware,
                isActive: isActive,
                resetToken: resetToken,
                focusRequest: focusRequest,
                focusedHotspot: focusedHotspot,
                forceProceduralFallback: appState.forceProceduralFallbackPreview,
                loadState: $loadState,
                onHotspotTapped: { hotspot in
                    handleHotspotTap(hotspot)
                },
                onClearFocusedHotspot: {
                    withAnimation(XCTheme.springQuick) {
                        focusedHotspot = nil
                    }
                }
            )
            .ignoresSafeArea()

            // 浮层 UI（使用 Spacer 留出中间全屏车身拖动热区）
            VStack(spacing: 10) {
                topOverlayBar
                    .padding(.horizontal, 14)
                    .padding(.top, 8)

                if loadState.isFallback {
                    HStack {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(XCTheme.caution)
                                .frame(width: 6, height: 6)
                            Text("低多边形降级模型")
                                .font(XCType.micro)
                                .foregroundStyle(XCTheme.primaryText)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(.ultraThinMaterial)
                        .clipShape(Capsule())
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .allowsHitTesting(false)
                }

                Spacer(minLength: 0)

                bottomControlsOverlay
                    .padding(.horizontal, 14)
                    .padding(.bottom, 74)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .sheet(item: $appState.selectedHotspot) { hotspot in
            HotspotCategoryDrawer(hotspot: hotspot)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $appState.showStudioDrawer) {
            StudioWorkspaceSheet(initialSection: appState.studioInitialSection)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showVehicleInfoSheet) {
            vehicleDetailSheet
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }

    // MARK: - 顶部信息浮层

    private var topOverlayBar: some View {
        HStack(alignment: .center, spacing: 10) {
            Button {
                XCHaptics.light()
                showVehicleInfoSheet = true
            } label: {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(cleanDemoSuffix(identity.modelDescription))
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(XCTheme.primaryText)
                                .lineLimit(1)
                                .minimumScaleFactor(0.76)

                            XCBadge(
                                text: identity.isDemoData ? "DEMO" : "只读",
                                tone: identity.isDemoData ? .accent : .success
                            )
                            .fixedSize()
                        }
                        HStack(spacing: 6) {
                            Text("\(cleanDemoSuffix(identity.chassisCode)) · \(appState.ecus.count) ECU")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(XCTheme.secondaryText)
                                .lineLimit(1)
                            Image(systemName: "chevron.down")
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(XCTheme.tertiaryText)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .xcGlassCard(padding: 0, cornerRadius: XCRadius.md)
            }
            .buttonStyle(XCPressableCardStyle(scale: 0.97, withHaptic: false))

            Spacer(minLength: 4)

            // 复位 3D 视角
            Button {
                XCHaptics.light()
                withAnimation(XCTheme.springQuick) {
                    focusedHotspot = nil
                    resetToken += 1
                }
            } label: {
                Image(systemName: "arrow.counterclockwise")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(XCTheme.primaryText)
                    .frame(width: 36, height: 36)
                    .xcGlassCard(padding: 0, cornerRadius: XCRadius.pill)
            }
            .buttonStyle(XCPressableCardStyle(scale: 0.93, withHaptic: false))
            .accessibilityLabel("重置 3D 视角")

            // 纯文字红色断开按钮
            Button {
                Task { await appState.disconnect() }
            } label: {
                Text("断开")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(XCTheme.danger)
                    .underline(false)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .xcGlassCard(padding: 0, cornerRadius: XCRadius.pill)
            }
            .buttonStyle(XCPressableCardStyle(scale: 0.95, withHaptic: false))
        }
    }

    // MARK: - 底部外观操控 + Studio 入口浮层

    private var bottomControlsOverlay: some View {
        VStack(spacing: 8) {
            // 车漆 5 色 + 大灯/刹车灯/后视镜折叠互动条
            HStack(spacing: 10) {
                HStack(spacing: 7) {
                    ForEach(VehiclePaintOption.allCases) { paint in
                        let selected = appState.vehicleHardware.paint == paint
                        Button {
                            XCHaptics.selection()
                            withAnimation(XCTheme.springQuick) {
                                appState.vehicleHardware.paint = paint
                            }
                        } label: {
                            Circle()
                                .fill(paint.swatchColor)
                                .frame(width: 22, height: 22)
                                .overlay(
                                    Circle()
                                        .strokeBorder(
                                            selected ? XCTheme.accent : Color.white.opacity(paint.isLightColor ? 0.55 : 0.30),
                                            lineWidth: selected ? 2.2 : 0.8
                                        )
                                )
                                .scaleEffect(selected ? 1.12 : 1.0)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(paint.displayName)车漆")
                    }
                }

                Divider()
                    .frame(height: 18)
                    .overlay(XCTheme.borderStrong.opacity(0.6))

                HStack(spacing: 6) {
                    hardwareToggleButton(
                        icon: "headlight.high.beam",
                        isOn: appState.vehicleHardware.headlightsOn,
                        activeColor: XCTheme.accent,
                        label: "大灯"
                    ) {
                        appState.vehicleHardware.headlightsOn.toggle()
                        focusedHotspot = .headlights
                        focusCamera(yaw: 0.52, pitch: 0.20)
                    }

                    hardwareToggleButton(
                        icon: "car.rear.waves.up",
                        isOn: appState.vehicleHardware.brakeLightsOn,
                        activeColor: XCTheme.danger,
                        label: "刹车灯"
                    ) {
                        appState.vehicleHardware.brakeLightsOn.toggle()
                        focusedHotspot = .taillights
                        focusCamera(yaw: 2.66, pitch: 0.21)
                    }

                    hardwareToggleButton(
                        icon: "mirror.side.right",
                        isOn: appState.vehicleHardware.mirrorsFolded,
                        activeColor: XCTheme.caution,
                        label: "折耳"
                    ) {
                        appState.vehicleHardware.mirrorsFolded.toggle()
                        focusedHotspot = .mirrors
                        focusCamera(yaw: 1.24, pitch: 0.24)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .xcGlassCard(padding: 10, cornerRadius: XCRadius.lg)

            // 一句话编码搜索 + Studio 工作室入口
            Button {
                appState.openStudioWorkspace(section: 0)
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .font(.subheadline.weight(XCTheme.iconWeight))
                        .foregroundStyle(XCTheme.accent)
                    Text("一句话搜索编码、预设包或时间线…")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(XCTheme.secondaryText)
                        .lineLimit(1)
                    Spacer()
                    Text("Studio")
                        .font(XCType.micro.weight(.bold))
                        .foregroundStyle(XCTheme.accent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(XCTheme.accentSoft)
                        .clipShape(Capsule())
                }
                .xcGlassCard(padding: 11, cornerRadius: XCRadius.pill)
            }
            .buttonStyle(XCPressableCardStyle(scale: 0.985, withHaptic: false))
        }
        .frame(maxWidth: 460)
    }

    private func hardwareToggleButton(
        icon: String,
        isOn: Bool,
        activeColor: Color,
        label: String,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            XCHaptics.light()
            withAnimation(XCTheme.springQuick) {
                action()
            }
        } label: {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(isOn ? .white : XCTheme.primaryText)
                .frame(width: 32, height: 30)
                .background(isOn ? activeColor : XCTheme.surfaceSecondary.opacity(0.65))
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(XCPressableCardStyle(scale: 0.92, withHaptic: false))
        .accessibilityLabel(label)
    }

    // MARK: - 车辆详情浮层（含工程入口：ECU/备份/日志/降级自测）

    private var vehicleDetailSheet: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    if identity.isDemoData {
                        XCDemoBanner(message: "车漆（当前：\(appState.vehicleHardware.paint.displayName)）、灯光与热点演示仅作用于本地 3D 场景预览。")
                    } else {
                        XCReadOnlyBanner()
                    }

                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        vinCard
                        infoTile(title: "I-Level", value: cleanDemoSuffix(identity.iLevel.current), mono: true)
                        infoTile(title: "在线 ECU", value: "\(appState.ecus.count) 个", mono: false)
                        infoTile(title: "连接通道", value: identity.activeProtocol.displayName, mono: false)
                    }

                    VStack(spacing: 8) {
                        NavigationLink {
                            ECUListView(embedInNavigationStack: false)
                        } label: {
                            detailRow(icon: "cpu", title: "控制单元列表（ECU）", subtitle: "\(appState.ecus.count) 个在线模块 · 字节/位检查器")
                        }
                        .buttonStyle(XCPressableCardStyle(scale: 0.985))

                        NavigationLink {
                            DatabaseAndBackupView(embedInNavigationStack: false, initialSection: .backups)
                        } label: {
                            detailRow(icon: "externaldrive.badge.checkmark", title: "编码库与 SHA-256 备份", subtitle: "\(appState.databases.count) 个库 · \(appState.backups.count) 份备份")
                        }
                        .buttonStyle(XCPressableCardStyle(scale: 0.985))

                        NavigationLink {
                            PacketLogView(embedInNavigationStack: false)
                        } label: {
                            detailRow(icon: "list.bullet.rectangle", title: "原始报文日志", subtitle: "\(appState.packetLogs.count) 条 HSFZ/DoIP/UDS 记录")
                        }
                        .buttonStyle(XCPressableCardStyle(scale: 0.985))
                    }

                    Toggle(isOn: $appState.forceProceduralFallbackPreview) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("模拟 3D 模型失败降级")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(XCTheme.primaryText)
                            Text("开启后强制切换低多边形降级轿车，验证后视镜真实铰链折叠与异常降级路径。")
                                .font(.caption2)
                                .foregroundStyle(XCTheme.secondaryText)
                        }
                    }
                    .tint(XCTheme.accent)
                    .xcCard()

                    Button {
                        showVehicleInfoSheet = false
                        Task { await appState.disconnect() }
                    } label: {
                        Label("断开连接，返回连接页", systemImage: "cable.connector.slash")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(XCTheme.surfaceSecondary)
                            .foregroundStyle(XCTheme.danger)
                            .clipShape(RoundedRectangle(cornerRadius: XCRadius.sm, style: .continuous))
                    }
                    .buttonStyle(XCPressableCardStyle(scale: 0.98))
                }
                .padding(16)
            }
            .xcFullScreenCanvas()
            .navigationTitle("车辆档案")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { showVehicleInfoSheet = false }
                        .fontWeight(.semibold)
                }
            }
        }
    }

    private var vinCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("VIN")
                    .font(XCType.micro)
                    .foregroundStyle(XCTheme.secondaryText)
                Spacer()
                Button {
                    XCHaptics.selection()
                    withAnimation(XCTheme.springQuick) { revealVIN.toggle() }
                } label: {
                    Image(systemName: revealVIN ? "eye.slash" : "eye")
                        .font(.caption2)
                        .foregroundStyle(XCTheme.secondaryText)
                }
                .buttonStyle(.plain)
            }
            Text(revealVIN ? identity.vin : VINMasker.mask(identity.vin))
                .font(XCType.monoSmall)
                .foregroundStyle(XCTheme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
        }
        .frame(maxWidth: .infinity, minHeight: 62, alignment: .topLeading)
        .xcCard(padding: 12)
    }

    private func infoTile(title: String, value: String, mono: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(XCType.micro)
                .foregroundStyle(XCTheme.secondaryText)
            Text(value)
                .font(mono ? XCType.monoSmall : .caption.weight(.semibold))
                .foregroundStyle(XCTheme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
        }
        .frame(maxWidth: .infinity, minHeight: 62, alignment: .topLeading)
        .xcCard(padding: 12)
    }

    private func detailRow(icon: String, title: String, subtitle: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.body.weight(XCTheme.iconWeight))
                .foregroundStyle(XCTheme.accent)
                .frame(width: 34, height: 34)
                .background(XCTheme.accentSoft)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(XCTheme.primaryText)
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(XCTheme.secondaryText)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(XCTheme.tertiaryText)
        }
        .xcCard(padding: 12)
    }

    // MARK: - 辅助

    private func handleHotspotTap(_ hotspot: VehicleHotspotKind) {
        if focusedHotspot == hotspot {
            // 二次点击已选中光点或其标签，打开对应编码分类抽屉
            openHotspot(hotspot)
        } else {
            // 首次点击仅聚焦该部位并显示标签，保持画面干净不遮挡
            let view = hotspot.focusView
            withAnimation(XCTheme.springQuick) {
                focusedHotspot = hotspot
            }
            focusCamera(yaw: view.yaw, pitch: view.pitch)
        }
    }

    private func openHotspot(_ hotspot: VehicleHotspotKind) {
        let view = hotspot.focusView
        focusCamera(yaw: view.yaw, pitch: view.pitch)
        withAnimation(XCTheme.springDrawer) {
            focusedHotspot = hotspot
            appState.selectedHotspot = hotspot
        }
    }

    private func focusCamera(yaw: Float, pitch: Float) {
        focusCounter += 1
        focusRequest = CameraFocusRequest(id: focusCounter, yaw: yaw, pitch: pitch, distance: nil)
    }

    private func cleanDemoSuffix(_ raw: String) -> String {
        let cleaned = raw
            .replacingOccurrences(of: "（演示车辆）", with: "")
            .replacingOccurrences(of: "(演示车辆)", with: "")
            .replacingOccurrences(of: " (DEMO)", with: "")
            .replacingOccurrences(of: "(DEMO)", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? raw : cleaned
    }
}
