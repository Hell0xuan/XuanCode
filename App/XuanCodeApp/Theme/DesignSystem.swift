import SwiftUI
import UIKit

/// XuanCode 设计系统：
/// - 浅色模式：冷灰白画布 + 单一蓝强调色
/// - 深色模式：纯黑底色 + 高对比黑白层次
/// - 动效：全部使用可中断弹簧，响应时长 <= 300ms
enum XCTheme {
    static let canvas = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.0, green: 0.0, blue: 0.0, alpha: 1.0)
            : UIColor(red: 0.957, green: 0.965, blue: 0.976, alpha: 1.0) // #F4F6F9
    })

    static let surface = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.055, green: 0.055, blue: 0.055, alpha: 1.0) // #0E0E0E
            : UIColor.white
    })

    static let surfaceSecondary = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.11, green: 0.11, blue: 0.11, alpha: 1.0) // #1C1C1C
            : UIColor(red: 0.925, green: 0.941, blue: 0.961, alpha: 1.0) // #ECF0F5
    })

    static let border = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.15, green: 0.15, blue: 0.15, alpha: 1.0) // #262626
            : UIColor(red: 0.863, green: 0.886, blue: 0.918, alpha: 1.0) // #DCE2EA
    })

    static let primaryText = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor.white
            : UIColor(red: 0.067, green: 0.094, blue: 0.153, alpha: 1.0) // #111827
    })

    static let secondaryText = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.62, green: 0.62, blue: 0.62, alpha: 1.0)
            : UIColor(red: 0.365, green: 0.412, blue: 0.478, alpha: 1.0) // #5D697A
    })

    /// 单一强调蓝（深色模式略提亮保证对比度）
    static let accent = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.180, green: 0.502, blue: 1.0, alpha: 1.0) // #2E80FF
            : UIColor(red: 0.000, green: 0.400, blue: 1.0, alpha: 1.0) // #0066FF
    })

    /// 可中断、<= 300ms 弹簧动效
    static let springQuick = Animation.spring(response: 0.22, dampingFraction: 0.88, blendDuration: 0)
    static let springStandard = Animation.spring(response: 0.28, dampingFraction: 0.86, blendDuration: 0)
}

struct XCCardModifier: ViewModifier {
    var padding: CGFloat = 14

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(XCTheme.surface)
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(XCTheme.border, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

extension View {
    func xcCard(padding: CGFloat = 14) -> some View {
        modifier(XCCardModifier(padding: padding))
    }
}

struct XCBadge: View {
    enum Tone {
        case accent
        case neutral
        case caution
        case danger
        case success
    }

    let text: String
    var tone: Tone = .neutral

    private var foreground: Color {
        switch tone {
        case .accent: return XCTheme.accent
        case .neutral: return XCTheme.secondaryText
        case .caution: return Color.orange
        case .danger: return Color.red
        case .success: return Color.green
        }
    }

    private var background: Color {
        foreground.opacity(0.12)
    }

    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(foreground)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(background)
            .clipShape(Capsule())
    }
}

struct XCDemoBanner: View {
    let message: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "info.circle.fill")
                .foregroundStyle(XCTheme.accent)
                .font(.subheadline)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 2) {
                Text("演示数据 · DEMO PLACEHOLDER")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(XCTheme.accent)
                Text(message)
                    .font(.caption)
                    .foregroundStyle(XCTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(XCTheme.accent.opacity(0.08))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(XCTheme.accent.opacity(0.28), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct XCReadOnlyBanner: View {
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "lock.shield.fill")
                .foregroundStyle(XCTheme.primaryText)
                .font(.subheadline)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 2) {
                Text("第一期真车只读模式（代码层硬性禁写）")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(XCTheme.primaryText)
                Text("当前仅允许车辆识别、I-Level 读取、ECU 扫描、数据读取/备份导出与原始报文日志；写入与复位指令已在代码层拦截。")
                    .font(.caption)
                    .foregroundStyle(XCTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(XCTheme.surfaceSecondary)
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(XCTheme.border, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
