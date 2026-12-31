import SwiftUI
import XuanCodeCore

/// 已连接后的四大模块底部导航壳：
/// - 保持全屏 3D 车辆首页常驻内存，切换 Tab 不重载 USDZ 模型
/// - 横屏进入 Drive 驾驶舱时，底部导航自动收敛为极简紧凑切换条
struct MainTabShellView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.colorScheme) private var colorScheme
    let identity: VehicleIdentity

    @Namespace private var tabNamespace

    private var shellBackgroundColor: Color {
        if appState.activeTab == .studio {
            return colorScheme == .dark ? XCTheme.studioBackdropColorDark : XCTheme.studioBackdropColorLight
        }
        return XCTheme.canvas
    }

    var body: some View {
        GeometryReader { geo in
            let isCompactLandscape = appState.activeTab == .drive && geo.size.width > geo.size.height

            ZStack(alignment: .bottom) {
                shellBackgroundColor
                    .ignoresSafeArea()

                // Studio 全屏 3D 车辆首页常驻保活
                VehicleHomeView(identity: identity, isActive: appState.activeTab == .studio)
                    .opacity(appState.activeTab == .studio ? 1 : 0)
                    .allowsHitTesting(appState.activeTab == .studio)
                    .accessibilityHidden(appState.activeTab != .studio)

                if appState.activeTab == .health {
                    HealthHomeView()
                        .transition(.opacity.combined(with: .move(edge: .trailing)))
                } else if appState.activeTab == .drive {
                    DriveCockpitView()
                        .transition(.opacity.combined(with: .scale(scale: 0.985)))
                } else if appState.activeTab == .lab {
                    LabHomeView()
                        .transition(.opacity.combined(with: .move(edge: .trailing)))
                }

                bottomDock(compact: isCompactLandscape)
                    .padding(.bottom, isCompactLandscape ? 6 : 8)
                    .padding(.horizontal, isCompactLandscape ? 16 : 14)
            }
            .animation(XCTheme.springQuick, value: appState.activeTab)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea(.keyboard, edges: .bottom)
    }

    private func bottomDock(compact: Bool) -> some View {
        HStack(spacing: compact ? 4 : 6) {
            ForEach(MainTab.allCases) { tab in
                let isSelected = appState.activeTab == tab
                Button {
                    guard appState.activeTab != tab else { return }
                    XCHaptics.selection()
                    withAnimation(XCTheme.springQuick) {
                        appState.activeTab = tab
                    }
                } label: {
                    Group {
                        if compact {
                            HStack(spacing: 5) {
                                Image(systemName: tab.iconName)
                                    .font(.system(size: 13, weight: isSelected ? .semibold : XCTheme.iconWeight))
                                if isSelected {
                                    Text(tab.title)
                                        .font(.caption2.weight(.semibold))
                                        .lineLimit(1)
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                        } else {
                            VStack(spacing: 2) {
                                Image(systemName: tab.iconName)
                                    .font(.system(size: 16, weight: isSelected ? .semibold : XCTheme.iconWeight))
                                Text(tab.title)
                                    .font(.system(size: 10, weight: isSelected ? .semibold : .medium))
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                        }
                    }
                    .foregroundStyle(isSelected ? XCTheme.accent : XCTheme.secondaryText)
                    .background {
                        if isSelected {
                            Capsule()
                                .fill(XCTheme.accentSoft)
                                .matchedGeometryEffect(id: "activeTabPill", in: tabNamespace)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(tab.title) \(tab.englishTitle)")
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, compact ? 5 : 6)
        .background(.ultraThinMaterial)
        .overlay(
            Capsule()
                .strokeBorder(XCTheme.border.opacity(0.9), lineWidth: 0.8)
        )
        .clipShape(Capsule())
        .shadow(color: Color.black.opacity(0.14), radius: 18, x: 0, y: 8)
        .frame(maxWidth: compact ? 280 : 420)
    }
}
