import SwiftUI

/// CarPlay 风格高精度模拟表盘（Canvas 刻度 + 弹簧物理摆动指针 + 滚动数字读数）。
struct XCAnalogGaugeView: View {
    let title: String
    let value: Double
    let formattedValue: String
    let unit: String
    let minValue: Double
    let maxValue: Double
    let redlineStart: Double
    var accentColor: Color = XCTheme.accent
    var isCompact: Bool = false

    private var normalized: Double {
        guard maxValue > minValue else { return 0 }
        return max(0, min(1, (value - minValue) / (maxValue - minValue)))
    }

    private var isInRedline: Bool {
        value >= redlineStart
    }

    private var activeTint: Color {
        isInRedline ? XCTheme.danger : accentColor
    }

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let center = CGPoint(x: geo.size.width * 0.5, y: geo.size.height * 0.54)
            let radius = side * 0.43
            let startDeg = 135.0
            let sweepDeg = 270.0
            let needleAngle = Angle.degrees(startDeg + sweepDeg * normalized)

            ZStack {
                Canvas { context, _ in
                    // 背景轨道弧
                    var track = Path()
                    track.addArc(
                        center: center,
                        radius: radius,
                        startAngle: .degrees(startDeg),
                        endAngle: .degrees(startDeg + sweepDeg),
                        clockwise: false
                    )
                    context.stroke(
                        track,
                        with: .color(Color.secondary.opacity(0.22)),
                        style: StrokeStyle(lineWidth: isCompact ? 5 : 7, lineCap: .round)
                    )

                    // 红线警示弧
                    let redStartRatio = max(0, min(1, (redlineStart - minValue) / (maxValue - minValue)))
                    var redArc = Path()
                    redArc.addArc(
                        center: center,
                        radius: radius,
                        startAngle: .degrees(startDeg + sweepDeg * redStartRatio),
                        endAngle: .degrees(startDeg + sweepDeg),
                        clockwise: false
                    )
                    context.stroke(
                        redArc,
                        with: .color(XCTheme.danger.opacity(0.52)),
                        style: StrokeStyle(lineWidth: isCompact ? 5 : 7, lineCap: .round)
                    )

                    // 活跃进度弧
                    var activeArc = Path()
                    activeArc.addArc(
                        center: center,
                        radius: radius,
                        startAngle: .degrees(startDeg),
                        endAngle: .degrees(startDeg + sweepDeg * normalized),
                        clockwise: false
                    )
                    context.stroke(
                        activeArc,
                        with: .color(activeTint),
                        style: StrokeStyle(lineWidth: isCompact ? 5 : 7, lineCap: .round)
                    )

                    // 刻度线（主/次刻度）
                    let tickCount = isCompact ? 12 : 20
                    for i in 0...tickCount {
                        let ratio = Double(i) / Double(tickCount)
                        let deg = startDeg + sweepDeg * ratio
                        let rad = deg * .pi / 180.0
                        let isMajor = i % (isCompact ? 3 : 4) == 0
                        let outerR = radius - (isCompact ? 6 : 9)
                        let innerR = outerR - (isMajor ? (isCompact ? 7 : 10) : (isCompact ? 3.5 : 5))
                        let p1 = CGPoint(x: center.x + CGFloat(cos(rad)) * innerR, y: center.y + CGFloat(sin(rad)) * innerR)
                        let p2 = CGPoint(x: center.x + CGFloat(cos(rad)) * outerR, y: center.y + CGFloat(sin(rad)) * outerR)
                        var tick = Path()
                        tick.move(to: p1)
                        tick.addLine(to: p2)
                        let tickVal = minValue + (maxValue - minValue) * ratio
                        let tickColor = tickVal >= redlineStart
                            ? XCTheme.danger.opacity(isMajor ? 0.9 : 0.55)
                            : Color.primary.opacity(isMajor ? 0.6 : 0.25)
                        context.stroke(tick, with: .color(tickColor), lineWidth: isMajor ? 1.6 : 0.9)
                    }
                }

                // 物理弹簧摆动指针
                Capsule()
                    .fill(isInRedline ? XCTheme.danger : XCTheme.primaryText)
                    .frame(width: radius * 0.78, height: isCompact ? 2.2 : 3.0)
                    .offset(x: radius * 0.31)
                    .rotationEffect(needleAngle)
                    .position(center)
                    .animation(XCTheme.springGauge, value: normalized)

                // 指针轴心帽
                Circle()
                    .fill(activeTint)
                    .frame(width: isCompact ? 7 : 10, height: isCompact ? 7 : 10)
                    .overlay(Circle().stroke(XCTheme.surface, lineWidth: 1.5))
                    .position(center)

                // 数值与标题
                VStack(spacing: isCompact ? 0 : 2) {
                    Text(title)
                        .font(.system(size: isCompact ? 9 : 11, weight: .semibold))
                        .foregroundStyle(XCTheme.secondaryText)
                        .lineLimit(1)
                    Spacer()
                    XCRollingNumberText(
                        value: formattedValue,
                        font: .system(size: isCompact ? 15 : 22, weight: .bold, design: .rounded),
                        color: isInRedline ? XCTheme.danger : XCTheme.primaryText
                    )
                    Text(unit)
                        .font(.system(size: isCompact ? 8 : 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(XCTheme.tertiaryText)
                }
                .padding(.top, side * 0.24)
                .padding(.bottom, side * 0.12)
            }
        }
        .aspectRatio(1.0, contentMode: .fit)
        .padding(isCompact ? 8 : 12)
        .background(XCTheme.surface)
        .overlay(
            RoundedRectangle(cornerRadius: XCRadius.md, style: .continuous)
                .strokeBorder(isInRedline ? XCTheme.danger.opacity(0.45) : XCTheme.border, lineWidth: isInRedline ? 1.2 : 0.8)
        )
        .clipShape(RoundedRectangle(cornerRadius: XCRadius.md, style: .continuous))
    }
}

/// 极简数显模式遥测卡片（大数字 + 实时迷你波形图）
struct XCTelemetryStripCard: View {
    let title: String
    let valueText: String
    let unit: String
    let minRange: Double
    let maxRange: Double
    let history: [Double]
    let tint: Color

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(XCTheme.secondaryText)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    XCRollingNumberText(
                        value: valueText,
                        font: .system(size: 24, weight: .bold, design: .rounded),
                        color: XCTheme.primaryText
                    )
                    Text(unit)
                        .font(XCType.monoSmall)
                        .foregroundStyle(XCTheme.tertiaryText)
                }
            }
            .frame(width: 112, alignment: .leading)

            GeometryReader { geo in
                Canvas { context, size in
                    guard history.count > 1, maxRange > minRange else { return }
                    var path = Path()
                    for (idx, v) in history.enumerated() {
                        let x = size.width * CGFloat(idx) / CGFloat(history.count - 1)
                        let ratio = max(0, min(1, (v - minRange) / (maxRange - minRange)))
                        let y = size.height * (1.0 - CGFloat(ratio))
                        if idx == 0 {
                            path.move(to: CGPoint(x: x, y: y))
                        } else {
                            path.addLine(to: CGPoint(x: x, y: y))
                        }
                    }
                    context.stroke(path, with: .color(tint), style: StrokeStyle(lineWidth: 2.0, lineCap: .round, lineJoin: .round))
                }
            }
            .frame(height: 36)
        }
        .xcCard(padding: 12)
    }
}
