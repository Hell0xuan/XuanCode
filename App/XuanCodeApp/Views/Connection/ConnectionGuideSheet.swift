import SwiftUI
import XuanCodeCore

struct ConnectionGuideSheet: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    guideStepCard(
                        number: "01",
                        title: "进入 G 系诊断模式",
                        detail: "不要踩刹车踏板，在主驾位连续快速按压启动键三次（PAD 诊断模式）。仪表盘会出现诊断就绪提示，确保发动机保持熄火。",
                        isChecked: $appState.preconditions.diagnosticModeActive
                    )

                    voltageCheckCard

                    guideStepCard(
                        number: "03",
                        title: "断开第三方 CAN / OBD 设备",
                        detail: "请先拔除任何第三方 OBD 盒子、CAN 过滤器、外挂排气阀门控制器或非原厂仪表盒子，避免总线报文冲突或通信中断。",
                        isChecked: $appState.preconditions.thirdPartyCANDisconnected
                    )

                    guideStepCard(
                        number: "04",
                        title: "保持发动机熄火与档位安全",
                        detail: "车辆处于 P 档、拉起电子手刹、关闭空调大负荷电器与座椅加热，确认发动机完全熄火。",
                        isChecked: $appState.preconditions.engineOff
                    )

                    VStack(alignment: .leading, spacing: 6) {
                        Text("ENET 物理连接提示")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(XCTheme.primaryText)
                        Text("• 有线 ENET：使用 Lightning/USB-C 转以太网适配器连接 OBD-ENET 线缆，关闭蜂窝移动数据，确认本机已获得 169.254.x.x 链路本地地址。")
                            .font(.caption)
                            .foregroundStyle(XCTheme.secondaryText)
                        Text("• Wi-Fi ENET：连接适配器热点后，在“连接”页填入适配器网关 IP；XuanCode 将自动执行 HSFZ (6801) 与 DoIP (13400) 双探测。")
                            .font(.caption)
                            .foregroundStyle(XCTheme.secondaryText)
                    }
                    .xcCard()
                }
                .padding(16)
            }
            .background(XCTheme.canvas.ignoresSafeArea())
            .navigationTitle("G 系连接前引导")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
    }

    private var voltageCheckCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Text("02")
                    .font(.system(.caption, design: .monospaced).weight(.bold))
                    .foregroundStyle(XCTheme.accent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(XCTheme.accent.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

                VStack(alignment: .leading, spacing: 4) {
                    Text("蓄电池电量 / 电压检查")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(XCTheme.primaryText)
                    Text("静态读取建议 ≥ 12.4V；未来执行真车写入时强烈建议连接外接稳压充电电源（≥ 13.0V）。")
                        .font(.caption)
                        .foregroundStyle(XCTheme.secondaryText)
                }
                Spacer()
                XCBadge(
                    text: String(format: "%.1fV", appState.preconditions.batteryVoltageVolts),
                    tone: appState.preconditions.batteryVoltageVolts >= 12.4 ? .success : .danger
                )
            }

            Slider(
                value: $appState.preconditions.batteryVoltageVolts,
                in: 11.2...14.6,
                step: 0.1
            )
            .tint(appState.preconditions.batteryVoltageVolts >= 12.4 ? XCTheme.accent : .red)

            Text("当前为人工登记/演示电压滑块（用于前置条件门禁演练，真车自动测压将在后续阶段接入）。")
                .font(.caption2)
                .foregroundStyle(XCTheme.secondaryText)
        }
        .xcCard()
    }

    private func guideStepCard(
        number: String,
        title: String,
        detail: String,
        isChecked: Binding<Bool>
    ) -> some View {
        Toggle(isOn: isChecked) {
            HStack(alignment: .top, spacing: 10) {
                Text(number)
                    .font(.system(.caption, design: .monospaced).weight(.bold))
                    .foregroundStyle(XCTheme.accent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(XCTheme.accent.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(XCTheme.primaryText)
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(XCTheme.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .tint(XCTheme.accent)
        .xcCard()
    }
}
