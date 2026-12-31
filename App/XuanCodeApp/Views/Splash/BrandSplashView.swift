import SwiftUI

/// 品牌开机动画：
/// - 深黑影棚背景 + X 光线从左向右扫过 G28 轿车轮廓
/// - 0 秒起即可点按跳过，1 秒内即时退出进入连接页
struct BrandSplashView: View {
    let onFinish: () -> Void

    @State private var scanProgress: CGFloat = -0.18
    @State private var silhouetteReveal: CGFloat = 0.0
    @State private var textOpacity: Double = 0.0
    @State private var hasFinished = false

    var body: some View {
        ZStack {
            // 深邃纯黑影棚背景 + 极克制蓝调中心微光
            Color.black.ignoresSafeArea()

            RadialGradient(
                colors: [
                    Color(red: 0.04, green: 0.24, blue: 0.68).opacity(0.24),
                    Color.clear
                ],
                center: .center,
                startRadius: 12,
                endRadius: 280
            )
            .ignoresSafeArea()

            VStack(spacing: 34) {
                Spacer()

                // 车身 X 光线扫描舞台
                GeometryReader { geo in
                    let w = geo.size.width
                    let h = geo.size.height
                    ZStack {
                        // 底层微弱工程网格线
                        Canvas { context, size in
                            var path = Path()
                            let step: CGFloat = 28
                            var x: CGFloat = 0
                            while x <= size.width {
                                path.move(to: CGPoint(x: x, y: 0))
                                path.addLine(to: CGPoint(x: x, y: size.height))
                                x += step
                            }
                            var y: CGFloat = 0
                            while y <= size.height {
                                path.move(to: CGPoint(x: 0, y: y))
                                path.addLine(to: CGPoint(x: size.width, y: y))
                                y += step
                            }
                            context.stroke(path, with: .color(.white.opacity(0.035)), lineWidth: 0.5)
                        }

                        // 暗色底轮廓（未扫过）
                        G28SideSilhouetteShape()
                            .stroke(Color.white.opacity(0.10), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round))
                            .padding(.horizontal, 20)
                            .padding(.vertical, 18)

                        // 已扫过的高亮轮廓（随光束揭晓）
                        G28SideSilhouetteShape()
                            .stroke(
                                LinearGradient(
                                    colors: [
                                        Color(red: 0.18, green: 0.52, blue: 1.0),
                                        Color.white.opacity(0.95),
                                        Color(red: 0.18, green: 0.52, blue: 1.0)
                                    ],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                ),
                                style: StrokeStyle(lineWidth: 2.0, lineCap: .round, lineJoin: .round)
                            )
                            .shadow(color: Color(red: 0.18, green: 0.50, blue: 1.0).opacity(0.75), radius: 10)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 18)
                            .mask(alignment: .leading) {
                                Rectangle()
                                    .frame(width: max(0, w * silhouetteReveal))
                            }

                        // 地面激光线
                        Rectangle()
                            .fill(
                                LinearGradient(
                                    colors: [.clear, Color(red: 0.18, green: 0.50, blue: 1.0).opacity(0.55), .clear],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(height: 1.2)
                            .offset(y: h * 0.30)

                        // X 形双激光扫描束
                        XScanBeamView()
                            .frame(width: 78, height: h + 18)
                            .position(x: w * scanProgress, y: h * 0.5)
                            .opacity(scanProgress > -0.15 && scanProgress < 1.15 ? 1 : 0)
                    }
                }
                .frame(maxWidth: 360)
                .frame(height: 148)

                // 品牌字标与 Slogan
                VStack(spacing: 8) {
                    Text("XuanCode")
                        .font(.system(size: 30, weight: .bold, design: .default))
                        .tracking(1.6)
                        .foregroundStyle(.white)

                    Text("你的车，你做主")
                        .font(.subheadline.weight(.medium))
                        .tracking(2.4)
                        .foregroundStyle(Color.white.opacity(0.68))
                }
                .opacity(textOpacity)
                .offset(y: textOpacity > 0.5 ? 0 : 8)

                Spacer()

                Text("轻触任意位置跳过")
                    .font(XCType.micro)
                    .foregroundStyle(Color.white.opacity(0.32))
                    .padding(.bottom, 22)
            }

            // 右上角跳过按钮
            VStack {
                HStack {
                    Spacer()
                    Button {
                        finishNow()
                    } label: {
                        Text("跳过")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.88))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(Color.white.opacity(0.12))
                            .overlay(
                                Capsule()
                                    .strokeBorder(Color.white.opacity(0.20), lineWidth: 0.75)
                            )
                            .clipShape(Capsule())
                    }
                    .buttonStyle(XCPressableCardStyle(scale: 0.94, withHaptic: true))
                    .padding(.trailing, 20)
                    .padding(.top, 14)
                }
                Spacer()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onTapGesture {
            finishNow()
        }
        .task {
            withAnimation(.easeInOut(duration: 1.02)) {
                scanProgress = 1.18
                silhouetteReveal = 1.0
            }
            withAnimation(.spring(response: 0.36, dampingFraction: 0.88).delay(0.16)) {
                textOpacity = 1.0
            }
            try? await Task.sleep(nanoseconds: 1_380_000_000)
            guard !Task.isCancelled else { return }
            finishNow()
        }
    }

    private func finishNow() {
        guard !hasFinished else { return }
        hasFinished = true
        XCHaptics.light()
        onFinish()
    }
}

/// 精绘 G28 轿车侧轮廓矢量路径
struct G28SideSilhouetteShape: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * w, y: rect.minY + y * h)
        }

        var path = Path()
        // 车身外轮廓（车头向右）
        path.move(to: p(0.05, 0.72))
        path.addLine(to: p(0.07, 0.56))
        path.addQuadCurve(to: p(0.12, 0.45), control: p(0.08, 0.48))
        path.addLine(to: p(0.24, 0.41))
        path.addCurve(to: p(0.42, 0.20), control1: p(0.30, 0.31), control2: p(0.35, 0.21))
        path.addCurve(to: p(0.66, 0.24), control1: p(0.51, 0.19), control2: p(0.59, 0.20))
        path.addCurve(to: p(0.77, 0.43), control1: p(0.71, 0.29), control2: p(0.74, 0.37))
        path.addCurve(to: p(0.95, 0.54), control1: p(0.84, 0.45), control2: p(0.91, 0.48))
        path.addQuadCurve(to: p(0.96, 0.71), control: p(0.97, 0.62))
        path.addLine(to: p(0.86, 0.73))

        // 前轮拱
        path.addArc(
            center: p(0.77, 0.73),
            radius: w * 0.085,
            startAngle: .degrees(0),
            endAngle: .degrees(180),
            clockwise: true
        )
        path.addLine(to: p(0.29, 0.73))

        // 后轮拱
        path.addArc(
            center: p(0.21, 0.73),
            radius: w * 0.085,
            startAngle: .degrees(0),
            endAngle: .degrees(180),
            clockwise: true
        )
        path.addLine(to: p(0.05, 0.72))

        // 车窗线与霍氏拐角
        path.move(to: p(0.28, 0.41))
        path.addCurve(to: p(0.43, 0.25), control1: p(0.33, 0.32), control2: p(0.37, 0.26))
        path.addLine(to: p(0.63, 0.27))
        path.addCurve(to: p(0.72, 0.42), control1: p(0.67, 0.30), control2: p(0.70, 0.36))
        path.closeSubpath()

        // B 柱分割线
        path.move(to: p(0.49, 0.26))
        path.addLine(to: p(0.47, 0.42))

        // 贯穿式特征腰线
        path.move(to: p(0.11, 0.54))
        path.addLine(to: p(0.89, 0.52))

        // 前大灯与尾灯线
        path.move(to: p(0.87, 0.55))
        path.addLine(to: p(0.94, 0.56))
        path.move(to: p(0.07, 0.56))
        path.addLine(to: p(0.14, 0.54))

        // 前后轮圈
        let r = w * 0.068
        path.addEllipse(in: CGRect(x: p(0.77, 0.73).x - r, y: p(0.73, 0.73).y - r, width: r * 2, height: r * 2))
        path.addEllipse(in: CGRect(x: p(0.21, 0.73).x - r, y: p(0.73, 0.73).y - r, width: r * 2, height: r * 2))

        return path
    }
}

/// X 形双交叉光束
private struct XScanBeamView: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    .clear,
                    Color(red: 0.16, green: 0.48, blue: 1.0).opacity(0.28),
                    Color.white.opacity(0.92),
                    Color(red: 0.16, green: 0.48, blue: 1.0).opacity(0.28),
                    .clear
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(width: 24)

            Rectangle()
                .fill(Color.white.opacity(0.9))
                .frame(width: 2.0)
                .rotationEffect(.degrees(16))
                .shadow(color: Color(red: 0.18, green: 0.50, blue: 1.0), radius: 8)

            Rectangle()
                .fill(Color(red: 0.35, green: 0.68, blue: 1.0).opacity(0.85))
                .frame(width: 2.0)
                .rotationEffect(.degrees(-16))
                .shadow(color: Color(red: 0.18, green: 0.50, blue: 1.0), radius: 8)
        }
    }
}
