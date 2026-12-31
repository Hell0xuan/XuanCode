import SwiftUI

/// 应用根路由：
/// - 启动默认全屏连接页（无 Tab 栏）；
/// - 连接成功后通过可中断弹簧过渡到 3D 车辆主页；
/// - 断开连接后弹簧回到连接页。
struct AppRootView: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        ZStack {
            if appState.isConnected, let identity = appState.vehicleIdentity {
                VehicleHomeView(identity: identity)
                    .transition(
                        .asymmetric(
                            insertion: .opacity
                                .combined(with: .scale(scale: 0.96))
                                .combined(with: .move(edge: .trailing)),
                            removal: .opacity
                                .combined(with: .scale(scale: 0.96))
                        )
                    )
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
            }
        }
        .animation(XCTheme.springStandard, value: appState.isConnected)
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
