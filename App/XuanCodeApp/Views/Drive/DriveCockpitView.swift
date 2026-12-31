import SwiftUI

/// Drive 驾驶舱模块（CarPlay 风格）：
/// - 六大实时模拟表盘（转速 / 增压 / 水温 / 油温 / 电瓶电压 / 进气温度）
/// - 三种布局自由切换（三联经典 / 六宫全览 / 极简数显）
/// - 深度横屏适配（横屏宽幅双栏 CarPlay 仪表体验）
/// - 演示行车日志列表
struct DriveCockpitView: View {
    @EnvironmentObject private var appState: AppState
    @StateObject private var telemetry = DriveTelemetryEngine()

    @State private var segment: DriveSegment = .cockpit
    @State private var layout: DriveGaugeLayout = .sixGrid
    @State private var expandedLogID: UUID?

    enum DriveSegment: String, CaseIterable, Identifiable {
        case cockpit = "驾驶舱"
        case logs = "行车日志"
        var id: String { rawValue }
    }

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                let isLandscape = geo.size.width > geo.size.height

                Group {
                    if segment == .logs {
                        drivingLogsList
                    } else if isLandscape {
                        landscapeCockpitLayout
                    } else {
                        portraitCockpitLayout
                    }
                }
            }
            .background(XCTheme.canvas.ignoresSafeArea())
            .navigationTitle("Drive 驾驶舱")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    XCBadge(text: "DEMO 实时模拟", tone: .accent)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Picker("布局", selection: $layout.animation(XCTheme.springQuick)) {
                        ForEach(DriveGaugeLayout.allCases) { item in
                            Image(systemName: item.iconName).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 112)
                }
            }
            .onAppear {
                telemetry.start()
            }
            .onDisappear {
                telemetry.stop()
            }
        }
    }

    // MARK: - 竖屏驾驶舱

    private var portraitCockpitLayout: some View {
        ScrollView {
            VStack(spacing: 12) {
                segmentAndModeBar

                speedGearBanner(compact: false)

                gaugeContent(isLandscape: false)

                throttleControlButton
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 96)
        }
    }

    // MARK: - 横屏 CarPlay 双栏驾驶舱

    private var landscapeCockpitLayout: some View {
        HStack(spacing: 14) {
            VStack(spacing: 10) {
                Picker("视图", selection: $segment.animation(XCTheme.springQuick)) {
                    ForEach(DriveSegment.allCases) { item in
                        Text(item.rawValue).tag(item)
                    }
                }
                .pickerStyle(.segmented)

                speedGearBanner(compact: true)

                VStack(spacing: 6) {
                    ForEach(DriveSimulationMode.allCases) { mode in
                        Button {
                            telemetry.setMode(mode)
                        } label: {
                            HStack {
                                Text(mode.title)
                                    .font(.caption.weight(.semibold))
                                Spacer()
                                if telemetry.mode == mode {
                                    Circle()
                                        .fill(.white)
                                        .frame(width: 6, height: 6)
                                }
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(telemetry.mode == mode ? XCTheme.accent : XCTheme.surfaceSecondary)
                            .foregroundStyle(telemetry.mode == mode ? .white : XCTheme.primaryText)
                            .clipShape(RoundedRectangle(cornerRadius: XCRadius.xs, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }

                Spacer(minLength: 0)

                throttleControlButton
            }
            .frame(width: 176)

            ScrollView {
                gaugeContent(isLandscape: true)
                    .padding(.bottom, 58)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    // MARK: - 操控组件

    private var segmentAndModeBar: some View {
        VStack(spacing: 8) {
            Picker("视图", selection: $segment.animation(XCTheme.springQuick)) {
                ForEach(DriveSegment.allCases) { item in
                    Text(item.rawValue).tag(item)
                }
            }
            .pickerStyle(.segmented)

            HStack(spacing: 8) {
                ForEach(DriveSimulationMode.allCases) { mode in
                    Button {
                        telemetry.setMode(mode)
                    } label: {
                        Text(mode.title)
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7)
                            .background(telemetry.mode == mode ? XCTheme.accent : XCTheme.surfaceSecondary)
                            .foregroundStyle(telemetry.mode == mode ? .white : XCTheme.primaryText)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(XCPressableCardStyle(scale: 0.96, withHaptic: false))
                }
            }
        }
    }

    private func speedGearBanner(compact: Bool) -> some View {
        HStack(spacing: compact ? 10 : 16) {
            VStack(alignment: .leading, spacing: 1) {
                Text("SPEED")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(XCTheme.tertiaryText)
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    XCRollingNumberText(
                        value: "\(telemetry.speedKMH)",
                        font: .system(size: compact ? 28 : 34, weight: .bold, design: .rounded),
                        color: XCTheme.primaryText
                    )
                    Text("km/h")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(XCTheme.secondaryText)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 1) {
                Text("GEAR")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(XCTheme.tertiaryText)
                Text(telemetry.gearLabel)
                    .font(.system(size: compact ? 22 : 26, weight: .bold, design: .monospaced))
                    .foregroundStyle(telemetry.isAccelerating ? XCTheme.danger : XCTheme.accent)
            }
        }
        .xcCard(padding: compact ? 10 : 13)
    }

    private var throttleControlButton: some View {
        Button {
            XCHaptics.medium()
            withAnimation(XCTheme.springQuick) {
                telemetry.isAccelerating.toggle()
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: telemetry.isAccelerating ? "bolt.fill" : "speedometer")
                Text(telemetry.isAccelerating ? "松开回稳" : "模拟加速脉冲")
                    .font(.caption.weight(.semibold))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(telemetry.isAccelerating ? XCTheme.danger : XCTheme.surfaceSecondary)
            .foregroundStyle(telemetry.isAccelerating ? .white : XCTheme.primaryText)
            .clipShape(RoundedRectangle(cornerRadius: XCRadius.sm, style: .continuous))
        }
        .buttonStyle(XCPressableCardStyle(scale: 0.97, withHaptic: false))
    }

    // MARK: - 三种表盘布局

    @ViewBuilder
    private func gaugeContent(isLandscape: Bool) -> some View {
        switch layout {
        case .triCluster:
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    XCAnalogGaugeView(
                        title: "转速",
                        value: telemetry.rpm,
                        formattedValue: "\(Int(telemetry.rpm))",
                        unit: "RPM",
                        minValue: 0,
                        maxValue: 7000,
                        redlineStart: 6000,
                        accentColor: XCTheme.accent,
                        isCompact: false
                    )
                    XCAnalogGaugeView(
                        title: "增压",
                        value: telemetry.boostBar,
                        formattedValue: String(format: "%.2f", telemetry.boostBar),
                        unit: "BAR",
                        minValue: -0.4,
                        maxValue: 1.6,
                        redlineStart: 1.35,
                        accentColor: XCTheme.accent,
                        isCompact: false
                    )
                    if isLandscape {
                        XCAnalogGaugeView(
                            title: "油温",
                            value: telemetry.oilTempC,
                            formattedValue: String(format: "%.0f", telemetry.oilTempC),
                            unit: "°C",
                            minValue: 60,
                            maxValue: 135,
                            redlineStart: 120,
                            accentColor: XCTheme.caution,
                            isCompact: false
                        )
                    }
                }
                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: isLandscape ? 3 : 2),
                    spacing: 8
                ) {
                    miniMetricCard(title: "水温", value: String(format: "%.1f °C", telemetry.coolantTempC), warning: telemetry.coolantTempC > 105)
                    if !isLandscape {
                        miniMetricCard(title: "油温", value: String(format: "%.1f °C", telemetry.oilTempC), warning: telemetry.oilTempC > 120)
                    }
                    miniMetricCard(title: "电瓶电压", value: String(format: "%.2f V", telemetry.batteryVolts), warning: telemetry.batteryVolts < 12.6)
                    miniMetricCard(title: "进气温度", value: String(format: "%.1f °C", telemetry.intakeTempC), warning: telemetry.intakeTempC > 48)
                }
            }

        case .sixGrid:
            let columns = Array(
                repeating: GridItem(.flexible(), spacing: 10),
                count: isLandscape ? 3 : 2
            )
            LazyVGrid(columns: columns, spacing: 10) {
                XCAnalogGaugeView(
                    title: "发动机转速",
                    value: telemetry.rpm,
                    formattedValue: "\(Int(telemetry.rpm))",
                    unit: "RPM",
                    minValue: 0,
                    maxValue: 7000,
                    redlineStart: 6000,
                    accentColor: XCTheme.accent,
                    isCompact: true
                )
                XCAnalogGaugeView(
                    title: "涡轮增压",
                    value: telemetry.boostBar,
                    formattedValue: String(format: "%.2f", telemetry.boostBar),
                    unit: "BAR",
                    minValue: -0.4,
                    maxValue: 1.6,
                    redlineStart: 1.35,
                    accentColor: XCTheme.accent,
                    isCompact: true
                )
                XCAnalogGaugeView(
                    title: "冷却液水温",
                    value: telemetry.coolantTempC,
                    formattedValue: String(format: "%.0f", telemetry.coolantTempC),
                    unit: "°C",
                    minValue: 50,
                    maxValue: 120,
                    redlineStart: 108,
                    accentColor: XCTheme.success,
                    isCompact: true
                )
                XCAnalogGaugeView(
                    title: "机油温度",
                    value: telemetry.oilTempC,
                    formattedValue: String(format: "%.0f", telemetry.oilTempC),
                    unit: "°C",
                    minValue: 60,
                    maxValue: 135,
                    redlineStart: 120,
                    accentColor: XCTheme.caution,
                    isCompact: true
                )
                XCAnalogGaugeView(
                    title: "电瓶电压",
                    value: telemetry.batteryVolts,
                    formattedValue: String(format: "%.1f", telemetry.batteryVolts),
                    unit: "V",
                    minValue: 11.0,
                    maxValue: 15.5,
                    redlineStart: 15.0,
                    accentColor: XCTheme.accent,
                    isCompact: true
                )
                XCAnalogGaugeView(
                    title: "进气温度",
                    value: telemetry.intakeTempC,
                    formattedValue: String(format: "%.0f", telemetry.intakeTempC),
                    unit: "°C",
                    minValue: 10,
                    maxValue: 65,
                    redlineStart: 50,
                    accentColor: XCTheme.secondaryText,
                    isCompact: true
                )
            }

        case .telemetryStrip:
            VStack(spacing: 8) {
                XCTelemetryStripCard(title: "发动机转速", valueText: "\(Int(telemetry.rpm))", unit: "RPM", minRange: 0, maxRange: 7000, history: telemetry.rpmHistory, tint: XCTheme.accent)
                XCTelemetryStripCard(title: "涡轮增压", valueText: String(format: "%.2f", telemetry.boostBar), unit: "BAR", minRange: -0.4, maxRange: 1.6, history: telemetry.boostHistory, tint: XCTheme.accent)
                XCTelemetryStripCard(title: "冷却液水温", valueText: String(format: "%.1f", telemetry.coolantTempC), unit: "°C", minRange: 60, maxRange: 115, history: telemetry.coolantHistory, tint: XCTheme.success)
                XCTelemetryStripCard(title: "机油温度", valueText: String(format: "%.1f", telemetry.oilTempC), unit: "°C", minRange: 70, maxRange: 130, history: telemetry.oilHistory, tint: XCTheme.caution)
                XCTelemetryStripCard(title: "电瓶电压", valueText: String(format: "%.2f", telemetry.batteryVolts), unit: "V", minRange: 11.5, maxRange: 15.0, history: telemetry.voltageHistory, tint: XCTheme.accent)
                XCTelemetryStripCard(title: "进气温度", valueText: String(format: "%.1f", telemetry.intakeTempC), unit: "°C", minRange: 15, maxRange: 55, history: telemetry.intakeHistory, tint: XCTheme.secondaryText)
            }
        }
    }

    private func miniMetricCard(title: String, value: String, warning: Bool) -> some View {
        HStack {
            Text(title)
                .font(.caption2.weight(.medium))
                .foregroundStyle(XCTheme.secondaryText)
            Spacer()
            Text(value)
                .font(XCType.monoSmall)
                .foregroundStyle(warning ? XCTheme.danger : XCTheme.primaryText)
        }
        .xcCard(padding: 10)
    }

    // MARK: - 行车日志列表（演示）

    private var drivingLogsList: some View {
        ScrollView {
            VStack(spacing: 12) {
                Picker("视图", selection: $segment.animation(XCTheme.springQuick)) {
                    ForEach(DriveSegment.allCases) { item in
                        Text(item.rawValue).tag(item)
                    }
                }
                .pickerStyle(.segmented)

                ForEach(Array(appState.drivingLogs.enumerated()), id: \.element.id) { index, log in
                    let isExpanded = expandedLogID == log.id
                    VStack(alignment: .leading, spacing: 8) {
                        Button {
                            XCHaptics.light()
                            withAnimation(XCTheme.springQuick) {
                                expandedLogID = isExpanded ? nil : log.id
                            }
                        } label: {
                            HStack(alignment: .top) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(log.routeTitle)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(XCTheme.primaryText)
                                    Text("\(log.dateText) · \(String(format: "%.1f", log.distanceKM)) km · \(log.durationMinutes) 分钟")
                                        .font(.caption2)
                                        .foregroundStyle(XCTheme.secondaryText)
                                }
                                Spacer()
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text("\(log.drivingScore)")
                                        .font(.system(size: 20, weight: .bold, design: .rounded))
                                        .foregroundStyle(XCTheme.accent)
                                    Text("驾驶分")
                                        .font(.system(size: 9))
                                        .foregroundStyle(XCTheme.tertiaryText)
                                }
                            }
                        }
                        .buttonStyle(.plain)

                        HStack(spacing: 8) {
                            logMetricChip(label: "油耗", value: String(format: "%.1f L", log.avgFuelLPer100KM))
                            logMetricChip(label: "峰值增压", value: String(format: "%.2f bar", log.peakBoostBar))
                            logMetricChip(label: "最高油温", value: "\(log.maxOilTempC) °C")
                        }

                        if isExpanded {
                            Text(log.highlightNote)
                                .font(.caption)
                                .foregroundStyle(XCTheme.secondaryText)
                                .padding(.top, 2)
                                .transition(.opacity.combined(with: .move(edge: .top)))
                        }
                    }
                    .xcCard(padding: 13)
                    .xcStaggered(index: index)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 96)
        }
    }

    private func logMetricChip(label: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(XCTheme.tertiaryText)
            Text(value)
                .font(XCType.monoSmall)
                .foregroundStyle(XCTheme.primaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(XCTheme.surfaceSecondary)
        .clipShape(RoundedRectangle(cornerRadius: XCRadius.xs, style: .continuous))
    }
}
