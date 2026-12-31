import SwiftUI
import UIKit

// MARK: - 间距、圆角与字阶体系

enum XCSpacing {
    static let xs: CGFloat = 4
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let lg: CGFloat = 16
    static let xl: CGFloat = 20
    static let xxl: CGFloat = 28
}

enum XCRadius {
    static let xs: CGFloat = 8
    static let sm: CGFloat = 12
    static let md: CGFloat = 16
    static let lg: CGFloat = 22
    static let pill: CGFloat = 999
}

enum XCType {
    static let heroNumber = Font.system(size: 56, weight: .bold, design: .rounded).monospacedDigit()
    static let display = Font.system(size: 26, weight: .bold, design: .default)
    static let title = Font.system(size: 19, weight: .bold, design: .default)
    static let headline = Font.system(size: 15, weight: .semibold, design: .default)
    static let body = Font.system(size: 14, weight: .regular, design: .default)
    static let caption = Font.system(size: 12, weight: .medium, design: .default)
    static let micro = Font.system(size: 10, weight: .semibold, design: .default)
    static let mono = Font.system(size: 12, weight: .semibold, design: .monospaced)
    static let monoSmall = Font.system(size: 10, weight: .medium, design: .monospaced)
}

/// XuanCode 统一设计系统：
/// - 浅色模式：冷灰白画布 + 单一强调蓝 (#0066FF)
/// - 深色模式：纯黑底色 + 高对比黑白层次 (深色强调蓝 #2E80FF)
/// - 动效：全量可中断弹簧，单次响应 < 300ms（开机动画除外）
enum XCTheme {
    // 语义背景层级
    static let canvas = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.0, green: 0.0, blue: 0.0, alpha: 1.0)
            : UIColor(red: 0.957, green: 0.965, blue: 0.976, alpha: 1.0) // #F4F6F9
    })

    static let surface = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.055, green: 0.055, blue: 0.060, alpha: 1.0) // #0E0E0F
            : UIColor.white
    })

    static let surfaceElevated = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.095, green: 0.095, blue: 0.105, alpha: 1.0) // #18181B
            : UIColor(red: 0.992, green: 0.994, blue: 0.998, alpha: 1.0)
    })

    static let surfaceSecondary = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.118, green: 0.118, blue: 0.125, alpha: 1.0) // #1E1E20
            : UIColor(red: 0.925, green: 0.941, blue: 0.961, alpha: 1.0) // #ECF0F5
    })

    // 描边层级
    static let border = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.165, green: 0.165, blue: 0.175, alpha: 1.0) // #2A2A2C
            : UIColor(red: 0.859, green: 0.882, blue: 0.914, alpha: 1.0) // #DBE1E9
    })

    static let borderStrong = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.28, green: 0.28, blue: 0.30, alpha: 1.0)
            : UIColor(red: 0.74, green: 0.78, blue: 0.84, alpha: 1.0)
    })

    // 文字层级
    static let primaryText = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor.white
            : UIColor(red: 0.067, green: 0.094, blue: 0.153, alpha: 1.0) // #111827
    })

    static let secondaryText = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.63, green: 0.63, blue: 0.66, alpha: 1.0)
            : UIColor(red: 0.353, green: 0.400, blue: 0.471, alpha: 1.0) // #5A6678
    })

    static let tertiaryText = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.44, green: 0.44, blue: 0.47, alpha: 1.0)
            : UIColor(red: 0.533, green: 0.576, blue: 0.639, alpha: 1.0) // #8893A3
    })

    /// 单一强调蓝（深色模式略提亮保证可读性）
    static let accent = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.180, green: 0.502, blue: 1.0, alpha: 1.0) // #2E80FF
            : UIColor(red: 0.000, green: 0.400, blue: 1.0, alpha: 1.0) // #0066FF
    })

    static let accentSoft = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.180, green: 0.502, blue: 1.0, alpha: 0.16)
            : UIColor(red: 0.000, green: 0.400, blue: 1.0, alpha: 0.10)
    })

    static let success = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.188, green: 0.820, blue: 0.345, alpha: 1.0)
            : UIColor(red: 0.086, green: 0.639, blue: 0.290, alpha: 1.0)
    })

    static let caution = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 1.0, green: 0.624, blue: 0.039, alpha: 1.0)
            : UIColor(red: 0.851, green: 0.467, blue: 0.024, alpha: 1.0)
    })

    static let danger = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 1.0, green: 0.271, blue: 0.227, alpha: 1.0)
            : UIColor(red: 0.863, green: 0.149, blue: 0.149, alpha: 1.0)
    })

    // 3D 影棚无缝背景色（与 RealityKit 环境背景精确一致）
    static let studioBackdropDark = UIColor(red: 0.039, green: 0.043, blue: 0.055, alpha: 1.0)   // #0A0B0E
    static let studioBackdropLight = UIColor(red: 0.910, green: 0.925, blue: 0.949, alpha: 1.0)  // #E8ECF2

    static let studioBackdropColorDark = Color(studioBackdropDark)
    static let studioBackdropColorLight = Color(studioBackdropLight)

    // 统一图标线宽偏好
    static let iconWeight: Font.Weight = .medium

    // MARK: - 可中断弹簧动效（全部 < 300ms）
    static let springTap = Animation.spring(response: 0.20, dampingFraction: 0.82, blendDuration: 0)
    static let springQuick = Animation.spring(response: 0.22, dampingFraction: 0.88, blendDuration: 0)
    static let springStandard = Animation.spring(response: 0.27, dampingFraction: 0.86, blendDuration: 0)
    static let springDrawer = Animation.spring(response: 0.28, dampingFraction: 0.88, blendDuration: 0)
    static let springGauge = Animation.spring(response: 0.26, dampingFraction: 0.72, blendDuration: 0)
}

// MARK: - 触觉反馈引擎

@MainActor
enum XCHaptics {
    private static let lightGen = UIImpactFeedbackGenerator(style: .light)
    private static let mediumGen = UIImpactFeedbackGenerator(style: .medium)
    private static let softGen = UIImpactFeedbackGenerator(style: .soft)
    private static let selectionGen = UISelectionFeedbackGenerator()
    private static let notificationGen = UINotificationFeedbackGenerator()

    static func light() {
        lightGen.prepare()
        lightGen.impactOccurred()
    }

    static func medium() {
        mediumGen.prepare()
        mediumGen.impactOccurred()
    }

    static func soft() {
        softGen.prepare()
        softGen.impactOccurred()
    }

    static func selection() {
        selectionGen.prepare()
        selectionGen.selectionChanged()
    }

    static func success() {
        notificationGen.prepare()
        notificationGen.notificationOccurred(.success)
    }

    static func warning() {
        notificationGen.prepare()
        notificationGen.notificationOccurred(.warning)
    }

    static func error() {
        notificationGen.prepare()
        notificationGen.notificationOccurred(.error)
    }
}

// MARK: - 卡片、毛玻璃与动效修饰符

struct XCCardModifier: ViewModifier {
    var padding: CGFloat = 14
    var cornerRadius: CGFloat = XCRadius.md
    var elevated: Bool = false

    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(elevated ? XCTheme.surfaceElevated : XCTheme.surface)
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(XCTheme.border, lineWidth: 0.8)
            )
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .shadow(
                color: colorScheme == .dark ? .clear : Color.black.opacity(elevated ? 0.06 : 0.03),
                radius: elevated ? 12 : 6,
                x: 0,
                y: elevated ? 5 : 2
            )
    }
}

struct XCGlassCardModifier: ViewModifier {
    var padding: CGFloat = 12
    var cornerRadius: CGFloat = XCRadius.md

    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(.ultraThinMaterial)
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        colorScheme == .dark
                            ? Color.white.opacity(0.14)
                            : Color.black.opacity(0.08),
                        lineWidth: 0.75
                    )
            )
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .shadow(
                color: Color.black.opacity(colorScheme == .dark ? 0.36 : 0.10),
                radius: 16,
                x: 0,
                y: 6
            )
    }
}

/// 列表/卡片按压微缩 + 弹簧回弹 + 轻触觉
struct XCPressableCardStyle: ButtonStyle {
    var scale: CGFloat = 0.975
    var withHaptic: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1.0)
            .opacity(configuration.isPressed ? 0.93 : 1.0)
            .animation(XCTheme.springTap, value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, pressed in
                if pressed && withHaptic {
                    XCHaptics.light()
                }
            }
    }
}

/// Stagger 列表入场动效（不阻塞点击，总延迟上限 0.22s）
struct XCStaggeredEntrance: ViewModifier {
    let index: Int
    @State private var appeared = false

    func body(content: Content) -> some View {
        content
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared ? 0 : 10)
            .onAppear {
                let delay = min(Double(index) * 0.028, 0.22)
                withAnimation(XCTheme.springStandard.delay(delay)) {
                    appeared = true
                }
            }
    }
}

/// 全屏底色延续修饰符：铺满安全区外边缘并同步导航栏/状态栏背景，消除黑边与色块断层。
struct XCFullScreenCanvasModifier: ViewModifier {
    var color: Color = XCTheme.canvas

    func body(content: Content) -> some View {
        ZStack {
            color.ignoresSafeArea()
            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .scrollContentBackground(.hidden)
        .toolbarBackground(color, for: .navigationBar)
    }
}

extension View {
    func xcFullScreenCanvas(_ color: Color = XCTheme.canvas) -> some View {
        modifier(XCFullScreenCanvasModifier(color: color))
    }

    func xcCard(padding: CGFloat = 14, cornerRadius: CGFloat = XCRadius.md, elevated: Bool = false) -> some View {
        modifier(XCCardModifier(padding: padding, cornerRadius: cornerRadius, elevated: elevated))
    }

    func xcGlassCard(padding: CGFloat = 12, cornerRadius: CGFloat = XCRadius.md) -> some View {
        modifier(XCGlassCardModifier(padding: padding, cornerRadius: cornerRadius))
    }

    func xcStaggered(index: Int) -> some View {
        modifier(XCStaggeredEntrance(index: index))
    }
}

/// 数字滚动计数文本（iOS 17+ 原生 numericText 过渡）
struct XCRollingNumberText: View {
    let value: String
    var font: Font = XCType.heroNumber
    var color: Color = XCTheme.primaryText

    var body: some View {
        Text(value)
            .font(font)
            .monospacedDigit()
            .foregroundStyle(color)
            .contentTransition(.numericText())
            .animation(XCTheme.springQuick, value: value)
    }
}

// MARK: - 徽标、横幅与品牌化状态组件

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
        case .caution: return XCTheme.caution
        case .danger: return XCTheme.danger
        case .success: return XCTheme.success
        }
    }

    var body: some View {
        Text(text)
            .font(XCType.micro)
            .foregroundStyle(foreground)
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(foreground.opacity(0.12))
            .clipShape(Capsule())
    }
}

struct XCDemoBanner: View {
    let message: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "info.circle")
                .font(.subheadline.weight(XCTheme.iconWeight))
                .foregroundStyle(XCTheme.accent)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 2) {
                Text("演示环境 · DEMO")
                    .font(XCType.micro.weight(.bold))
                    .foregroundStyle(XCTheme.accent)
                Text(message)
                    .font(.caption)
                    .foregroundStyle(XCTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(XCTheme.accentSoft)
        .overlay(
            RoundedRectangle(cornerRadius: XCRadius.sm, style: .continuous)
                .strokeBorder(XCTheme.accent.opacity(0.24), lineWidth: 0.8)
        )
        .clipShape(RoundedRectangle(cornerRadius: XCRadius.sm, style: .continuous))
    }
}

struct XCReadOnlyBanner: View {
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "lock.shield")
                .font(.subheadline.weight(XCTheme.iconWeight))
                .foregroundStyle(XCTheme.primaryText)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 2) {
                Text("真车只读护盾已激活")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(XCTheme.primaryText)
                Text("当前仅允许读取、扫描、备份导出与报文日志；写入（0x2E）与复位（0x11）已在代码层硬性拦截。")
                    .font(.caption)
                    .foregroundStyle(XCTheme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(XCTheme.surfaceSecondary)
        .overlay(
            RoundedRectangle(cornerRadius: XCRadius.sm, style: .continuous)
                .strokeBorder(XCTheme.border, lineWidth: 0.8)
        )
        .clipShape(RoundedRectangle(cornerRadius: XCRadius.sm, style: .continuous))
    }
}

/// 品牌化空状态 / 加载态 / 失败态（杜绝系统默认丑脸）
struct XCBrandedStateView: View {
    enum Style {
        case empty
        case loading
        case error
    }

    let style: Style
    let icon: String
    let title: String
    let subtitle: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    @State private var pulse = false

    private var tint: Color {
        switch style {
        case .empty: return XCTheme.accent
        case .loading: return XCTheme.accent
        case .error: return XCTheme.danger
        }
    }

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .strokeBorder(tint.opacity(0.18), lineWidth: 1.2)
                    .frame(width: 68, height: 68)
                    .scaleEffect(style == .loading && pulse ? 1.18 : 1.0)
                    .opacity(style == .loading && pulse ? 0.35 : 1.0)

                Circle()
                    .fill(tint.opacity(0.10))
                    .frame(width: 52, height: 52)

                if style == .loading {
                    Circle()
                        .trim(from: 0, to: 0.28)
                        .stroke(tint, style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                        .frame(width: 52, height: 52)
                        .rotationEffect(.degrees(pulse ? 360 : 0))
                }

                Image(systemName: icon)
                    .font(.system(size: 21, weight: XCTheme.iconWeight))
                    .foregroundStyle(tint)
            }
            .onAppear {
                guard style == .loading else { return }
                withAnimation(.linear(duration: 1.1).repeatForever(autoreverses: false)) {
                    pulse = true
                }
            }

            VStack(spacing: 5) {
                Text(title)
                    .font(XCType.headline)
                    .foregroundStyle(XCTheme.primaryText)
                    .multilineTextAlignment(.center)
                Text(subtitle)
                    .font(XCType.caption)
                    .foregroundStyle(XCTheme.secondaryText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 16)
            }

            if let actionTitle, let action {
                Button {
                    XCHaptics.light()
                    action()
                } label: {
                    Text(actionTitle)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 9)
                        .background(tint)
                        .clipShape(Capsule())
                }
                .buttonStyle(XCPressableCardStyle(scale: 0.96, withHaptic: false))
                .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
        .padding(.horizontal, 16)
    }
}

/// 品牌化横扫扫描进度条（用于连接页与健康扫描）
struct XCScanProgressBar: View {
    let progress: Double
    var tint: Color = XCTheme.accent

    @State private var shimmerX: CGFloat = -0.35

    var body: some View {
        GeometryReader { geo in
            let clamped = max(0, min(1, progress))
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(XCTheme.surfaceSecondary)
                Capsule()
                    .fill(tint)
                    .frame(width: max(6, geo.size.width * clamped))
                    .overlay(
                        LinearGradient(
                            colors: [.clear, .white.opacity(0.65), .clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(width: max(36, geo.size.width * 0.24))
                        .offset(x: shimmerX * geo.size.width)
                        .mask(Capsule())
                    )
                    .clipShape(Capsule())
            }
        }
        .frame(height: 6)
        .onAppear {
            withAnimation(.linear(duration: 1.05).repeatForever(autoreverses: false)) {
                shimmerX = 1.25
            }
        }
    }
}
