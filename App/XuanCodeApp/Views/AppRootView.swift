import SwiftUI

/// 应用根路由：
/// 1. 品牌开机动画（X 光线扫过车身，0 秒起可跳过）
/// 2. 全屏连接页
/// 3. 已连接四大模块主壳 + 连接成功光扫叠加动画
struct AppRootView: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        ZStack {
            (!appState.hasFinishedLaunchSplash ? Color.black : XCTheme.canvas)
                .ignoresSafeArea()

            if !appState.hasFinishedLaunchSplash {
                BrandSplashView {
                    appState.completeLaunchSplash()
                }
                .transition(.opacity)
                .zIndex(3)
            } else if appState.isConnected, let identity = appState.vehicleIdentity {
                MainTabShellView(identity: identity)
                    .transition(
                        .asymmetric(
                            insertion: .opacity
                                .combined(with: .scale(scale: 0.97))
                                .combined(with: .move(edge: .trailing)),
                            removal: .opacity
                                .combined(with: .scale(scale: 0.97))
                        )
                    )
                    .zIndex(1)

                if appState.showConnectionScanOverlay {
                    ConnectionScanOverlay(
                        isDemo: identity.isDemoData,
                        ecuCount: appState.ecus.count
                    ) {
                        appState.showConnectionScanOverlay = false
                    }
                    .transition(.opacity)
                    .zIndex(2)
                }
            } else {
                ConnectionView()
                    .transition(
                        .asymmetric(
                            insertion: .opacity
                                .combined(with: .move(edge: .leading)),
                            removal: .opacity
                                .combined(with: .scale(scale: 0.97))
                        )
                    )
                    .zIndex(0)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(XCTheme.springStandard, value: appState.hasFinishedLaunchSplash)
        .animation(XCTheme.springStandard, value: appState.isConnected)
        .task {
            // 让出首帧给开机动画渲染后，立即在后台预加载并缓存 3D 车辆模型
            try? await Task.sleep(nanoseconds: 50_000_000)
            VehicleModelCache.shared.preloadIfNeeded()
        }
        .alert("操作提示", isPresented: Binding(
            get: { appState.lastErrorMessage != nil },
            set: { if !$0 { appState.lastErrorMessage = nil } }
        )) {
            Button("确定", role: .cancel) {
                appState.lastErrorMessage = nil
            }
        } message: {
            Text(appState.lastErrorMessage ?? "")
        }
    }
}
