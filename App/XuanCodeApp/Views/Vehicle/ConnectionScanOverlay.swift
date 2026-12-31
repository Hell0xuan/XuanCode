import SwiftUI

/// 连接成功进入全屏 3D 车辆页时的品牌化光扫扫描叠加动画。
/// 约 0.95s 自动完成消隐，轻触可随时提前跳过，不阻挡用户后续交互。
struct ConnectionScanOverlay: View {
    let isDemo: Bool
    let ecuCount: Int
    let onComplete: () -> Void

    @State private var beamY: CGFloat = -0.10
    @State private var activeCheckIndex = 0
    @State private var overlayOpacity: Double = 1.0
    @State private var finished = false

    private var checks: [String] {
        [
            "VIN 与车型身份已锁定",
            "I-Level 与控制单元拓扑同步（\(ecuCount) 个 ECU）",
            isDemo ? "DEMO 演示沙盒护盾已就绪" : "真车只读护盾已激活（0x2E/0x11 拦截）"
        ]
    }

    var body: some View {
        ZStack {
            // 轻微暗幕增强扫描激光质感
            Color.black.opacity(0.24)
                .ignoresSafeArea()

            // 横向全宽激光扫描线
            GeometryReader { geo in
                let yPos = geo.size.height * beamY
                VStack(spacing: 0) {
                    LinearGradient(
                        colors: [.clear, XCTheme.accent.opacity(0.32)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: 54)

                    Rectangle()
                        .fill(
                            LinearGradient(
                                colors: [.clear, XCTheme.accent, .white, XCTheme.accent, .clear],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(height: 2.5)
                        .shadow(color: XCTheme.accent, radius: 12)
                }
                .position(x: geo.size.width * 0.5, y: yPos)
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)

            // 居中悬浮核验HUD
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(XCTheme.accent)
                        .frame(width: 7, height: 7)
                    Text("整车光扫核验完成")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                    Spacer()
                    Text("OK")
                        .font(XCType.monoSmall)
                        .foregroundStyle(XCTheme.success)
                }

                ForEach(checks.indices, id: \.self) { idx in
                    let lit = activeCheckIndex > idx
                    HStack(spacing: 8) {
                        Image(systemName: lit ? "checkmark.circle.fill" : "circle")
                            .font(.caption)
                            .foregroundStyle(lit ? XCTheme.success : Color.white.opacity(0.35))
                        Text(checks[idx])
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(lit ? Color.white : Color.white.opacity(0.45))
                    }
                    .animation(XCTheme.springQuick, value: lit)
                }
            }
            .padding(14)
            .frame(maxWidth: 296)
            .background(.ultraThinMaterial)
            .environment(\.colorScheme, .dark)
            .overlay(
                RoundedRectangle(cornerRadius: XCRadius.md, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.20), lineWidth: 0.8)
            )
            .clipShape(RoundedRectangle(cornerRadius: XCRadius.md, style: .continuous))
            .shadow(color: XCTheme.accent.opacity(0.26), radius: 22, x: 0, y: 10)
        }
        .opacity(overlayOpacity)
        .contentShape(Rectangle())
        .onTapGesture {
            dismiss()
        }
        .task {
            withAnimation(.easeInOut(duration: 0.72)) {
                beamY = 1.08
            }
            for step in 1...checks.count {
                try? await Task.sleep(nanoseconds: 160_000_000)
                guard !Task.isCancelled else { return }
                withAnimation(XCTheme.springQuick) {
                    activeCheckIndex = step
                }
            }
            try? await Task.sleep(nanoseconds: 340_000_000)
            guard !Task.isCancelled else { return }
            dismiss()
        }
    }

    private func dismiss() {
        guard !finished else { return }
        finished = true
        withAnimation(XCTheme.springStandard) {
            overlayOpacity = 0
        }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 240_000_000)
            onComplete()
        }
    }
}
