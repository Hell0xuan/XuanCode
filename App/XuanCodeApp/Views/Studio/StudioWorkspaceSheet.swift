import SwiftUI
import XuanCodeCore

/// Studio 编码工作室抽屉：
/// 1. 一句话编码搜索（自然语言关键词匹配演示编码项）
/// 2. 风格预设包（舒适 / 运动 / 展示，一键套装演示）
/// 3. 编码时间线与回滚演示
/// 4. 底层工程直达入口（ECU 列表 / 备份与数据库 / 报文日志）
struct StudioWorkspaceSheet: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var section: StudioSection

    enum StudioSection: Int, CaseIterable, Identifiable {
        case search = 0
        case presets = 1
        case timeline = 2

        var id: Int { rawValue }
        var title: String {
            switch self {
            case .search: return "一句话搜索"
            case .presets: return "风格预设"
            case .timeline: return "时间线"
            }
        }
    }

    init(initialSection: Int = 0) {
        self._section = State(initialValue: StudioSection(rawValue: initialSection) ?? .search)
    }

    private var searchResults: [NaturalLanguageCodingResult] {
        NaturalLanguageCodingMatcher.search(
            query: appState.studioSearchQuery,
            database: appState.activeDatabase
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    Picker("Studio 视图", selection: $section.animation(XCTheme.springQuick)) {
                        ForEach(StudioSection.allCases) { item in
                            Text(item.title).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)

                    switch section {
                    case .search:
                        searchSection
                    case .presets:
                        presetsSection
                    case .timeline:
                        timelineSection
                    }

                    engineeringShortcutsCard
                }
                .padding(16)
            }
            .background(XCTheme.canvas.ignoresSafeArea())
            .navigationTitle("Studio 编码")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
    }

    // MARK: - 1. 一句话编码搜索

    private var searchSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(XCTheme.accent)
                TextField("试试输入：锁车折耳、迎宾灯久一点、运动仪表…", text: $appState.studioSearchQuery)
                    .font(.subheadline)
                    .submitLabel(.search)
                if !appState.studioSearchQuery.isEmpty {
                    Button {
                        XCHaptics.light()
                        appState.studioSearchQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(XCTheme.tertiaryText)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(12)
            .background(XCTheme.surface)
            .overlay(
                RoundedRectangle(cornerRadius: XCRadius.sm, style: .continuous)
                    .strokeBorder(XCTheme.borderStrong.opacity(0.65), lineWidth: 0.9)
            )
            .clipShape(RoundedRectangle(cornerRadius: XCRadius.sm, style: .continuous))

            // 快捷意图胶囊
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(NaturalLanguageCodingMatcher.suggestedQueries, id: \.self) { query in
                        Button {
                            XCHaptics.selection()
                            withAnimation(XCTheme.springQuick) {
                                appState.studioSearchQuery = query
                            }
                        } label: {
                            Text(query)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(appState.studioSearchQuery == query ? .white : XCTheme.primaryText)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(appState.studioSearchQuery == query ? XCTheme.accent : XCTheme.surfaceSecondary)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(XCPressableCardStyle(scale: 0.95, withHaptic: false))
                    }
                }
            }

            if searchResults.isEmpty {
                XCBrandedStateView(
                    style: .empty,
                    icon: "sparkle.magnifyingglass",
                    title: "没有找到匹配的编码项",
                    subtitle: "换一个更口语的描述，例如「后视镜」「空调」「迎宾灯」或「仪表」。",
                    actionTitle: "查看全部演示项"
                ) {
                    appState.studioSearchQuery = ""
                }
                .xcCard()
            } else {
                VStack(spacing: 10) {
                    ForEach(Array(searchResults.enumerated()), id: \.element.id) { index, result in
                        searchResultCard(result)
                            .xcStaggered(index: index)
                    }
                }
            }
        }
    }

    private func searchResultCard(_ result: NaturalLanguageCodingResult) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                HStack(spacing: 8) {
                    Image(systemName: result.hotspot.iconName)
                        .font(.subheadline.weight(XCTheme.iconWeight))
                        .foregroundStyle(XCTheme.accent)
                        .frame(width: 28, height: 28)
                        .background(XCTheme.accentSoft)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(result.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(XCTheme.primaryText)
                        Text(result.addressSummary)
                            .font(XCType.monoSmall)
                            .foregroundStyle(XCTheme.secondaryText)
                    }
                }
                Spacer()
                XCBadge(text: result.badgeText, tone: .accent)
            }

            Text(result.subtitle)
                .font(.caption)
                .foregroundStyle(XCTheme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                if let paramID = result.parameterID,
                   let recVal = result.recommendedValue,
                   let ecu = appState.ecus.first(where: { $0.shortName == result.ecuShortName }),
                   let param = appState.ruleSet(for: ecu)?.parameters.first(where: { $0.id == paramID }) {
                    Button {
                        appState.stageParameterValue(ecu: ecu, parameter: param, value: recVal)
                        if result.hotspot == .headlights {
                            appState.vehicleHardware.headlightsOn = true
                        } else if result.hotspot == .taillights {
                            appState.vehicleHardware.brakeLightsOn = true
                        } else if result.hotspot == .mirrors {
                            appState.vehicleHardware.mirrorsFolded = true
                        }
                        XCHaptics.success()
                    } label: {
                        Text(appState.isDemoConnected ? "演示暂存：\(result.recommendedLabel ?? "推荐值")" : "只读模式禁改")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(appState.isDemoConnected ? XCTheme.accent : XCTheme.surfaceSecondary)
                            .foregroundStyle(appState.isDemoConnected ? .white : XCTheme.secondaryText)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(XCPressableCardStyle(scale: 0.96, withHaptic: false))
                    .disabled(!appState.isDemoConnected)
                }

                Spacer()

                if let ecu = appState.ecus.first(where: { $0.shortName == result.ecuShortName }) {
                    NavigationLink {
                        ECUDetailView(ecuID: ecu.id)
                    } label: {
                        Label("进入 \(ecu.shortName)", systemImage: "chevron.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(XCTheme.accent)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(XCTheme.accentSoft)
                            .clipShape(Capsule())
                    }
                }
            }
        }
        .xcCard(padding: 12)
    }

    // MARK: - 2. 风格预设包

    private var presetsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("一键套用整车编码风格（DEMO 演示，同步联动 3D 车漆与灯光预览）")
                .font(.caption)
                .foregroundStyle(XCTheme.secondaryText)

            ForEach(Array(StylePresetPack.allPresets.enumerated()), id: \.element.id) { index, preset in
                let isActive = appState.activePresetID == preset.id
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .top) {
                        Image(systemName: preset.iconName)
                            .font(.title3.weight(XCTheme.iconWeight))
                            .foregroundStyle(isActive ? .white : XCTheme.accent)
                            .frame(width: 40, height: 40)
                            .background(isActive ? XCTheme.accent : XCTheme.accentSoft)
                            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(preset.name)
                                    .font(XCType.title)
                                    .foregroundStyle(XCTheme.primaryText)
                                Text(preset.englishName)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(XCTheme.secondaryText)
                            }
                            Text(preset.tagline)
                                .font(.caption)
                                .foregroundStyle(XCTheme.secondaryText)
                        }
                        Spacer()
                        if isActive {
                            XCBadge(text: "已启用", tone: .success)
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(preset.targets.prefix(4)) { target in
                            HStack(spacing: 6) {
                                Image(systemName: "checkmark")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(XCTheme.accent)
                                Text(target.summary)
                                    .font(.caption2)
                                    .foregroundStyle(XCTheme.primaryText)
                                Spacer()
                                Text(target.ecuShortName)
                                    .font(XCType.monoSmall)
                                    .foregroundStyle(XCTheme.tertiaryText)
                            }
                        }
                        if preset.targets.count > 4 {
                            Text("另含 \(preset.targets.count - 4) 项联动参数")
                                .font(.caption2)
                                .foregroundStyle(XCTheme.tertiaryText)
                        }
                    }
                    .padding(10)
                    .background(XCTheme.surfaceSecondary)
                    .clipShape(RoundedRectangle(cornerRadius: XCRadius.xs, style: .continuous))

                    Button {
                        appState.applyStylePreset(preset)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: isActive ? "checkmark.circle.fill" : "wand.and.stars")
                            Text(isActive ? "重新演示「\(preset.name)」套装" : "一键套用「\(preset.name)」套装 (DEMO)")
                                .font(.caption.weight(.semibold))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(isActive ? XCTheme.surfaceSecondary : XCTheme.accent)
                        .foregroundStyle(isActive ? XCTheme.primaryText : .white)
                        .clipShape(RoundedRectangle(cornerRadius: XCRadius.xs, style: .continuous))
                    }
                    .buttonStyle(XCPressableCardStyle(scale: 0.97, withHaptic: false))
                }
                .padding(14)
                .background(XCTheme.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: XCRadius.md, style: .continuous)
                        .strokeBorder(isActive ? XCTheme.accent : XCTheme.border, lineWidth: isActive ? 1.5 : 0.8)
                )
                .clipShape(RoundedRectangle(cornerRadius: XCRadius.md, style: .continuous))
                .xcStaggered(index: index)
            }
        }
    }

    // MARK: - 3. 编码时间线与回滚演示

    private var timelineSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("记录每一次演示编码、预设套装与 Dry-Run 演练，可随时一键回滚至历史节点。")
                .font(.caption)
                .foregroundStyle(XCTheme.secondaryText)

            if appState.codingTimeline.isEmpty {
                XCBrandedStateView(
                    style: .empty,
                    icon: "clock.arrow.circlepath",
                    title: "暂无编码历史节点",
                    subtitle: "套用预设包或执行 Dry-Run 后将在此自动生成校验快照。"
                )
                .xcCard()
            } else {
                ForEach(Array(appState.codingTimeline.enumerated()), id: \.element.id) { index, event in
                    HStack(alignment: .top, spacing: 12) {
                        VStack(spacing: 0) {
                            Circle()
                                .fill(event.isRollback ? XCTheme.caution : XCTheme.accent)
                                .frame(width: 10, height: 10)
                                .padding(.top, 4)
                            if index < appState.codingTimeline.count - 1 {
                                Rectangle()
                                    .fill(XCTheme.borderStrong)
                                    .frame(width: 1.2)
                                    .frame(maxHeight: .infinity)
                            }
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(event.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(XCTheme.primaryText)
                                Spacer()
                                Text(event.timestamp.formatted(date: .omitted, time: .shortened))
                                    .font(XCType.monoSmall)
                                    .foregroundStyle(XCTheme.tertiaryText)
                            }
                            Text(event.subtitle)
                                .font(.caption2)
                                .foregroundStyle(XCTheme.secondaryText)
                            Text(event.diffSummary)
                                .font(.caption)
                                .foregroundStyle(XCTheme.primaryText)
                            HStack {
                                XCBadge(text: "SHA \(event.checksumShort)", tone: event.isRollback ? .caution : .neutral)
                                Spacer()
                                Button {
                                    appState.rollbackTimeline(to: event)
                                } label: {
                                    Label("回滚到此节点", systemImage: "arrow.uturn.backward")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(appState.isDemoConnected ? XCTheme.accent : XCTheme.secondaryText)
                                }
                                .buttonStyle(.plain)
                                .disabled(!appState.isDemoConnected)
                            }
                        }
                        .xcCard(padding: 12)
                    }
                    .xcStaggered(index: index)
                }
            }
        }
    }

    // MARK: - 工程直达入口

    private var engineeringShortcutsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("底层工程工具")
                .font(.caption.weight(.semibold))
                .foregroundStyle(XCTheme.secondaryText)
                .padding(.top, 4)

            HStack(spacing: 8) {
                NavigationLink {
                    ECUListView(embedInNavigationStack: false)
                } label: {
                    shortcutTile(icon: "cpu", title: "ECU 列表", subtitle: "\(appState.ecus.count) 模块")
                }
                .buttonStyle(XCPressableCardStyle(scale: 0.96))

                NavigationLink {
                    DatabaseAndBackupView(embedInNavigationStack: false, initialSection: .backups)
                } label: {
                    shortcutTile(icon: "externaldrive", title: "备份与库", subtitle: "\(appState.backups.count) 份")
                }
                .buttonStyle(XCPressableCardStyle(scale: 0.96))

                NavigationLink {
                    PacketLogView(embedInNavigationStack: false)
                } label: {
                    shortcutTile(icon: "waveform.path.ecg", title: "报文日志", subtitle: "\(appState.packetLogs.count) 条")
                }
                .buttonStyle(XCPressableCardStyle(scale: 0.96))
            }
        }
    }

    private func shortcutTile(icon: String, title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: icon)
                .font(.body.weight(XCTheme.iconWeight))
                .foregroundStyle(XCTheme.accent)
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(XCTheme.primaryText)
                .lineLimit(1)
            Text(subtitle)
                .font(.caption2)
                .foregroundStyle(XCTheme.secondaryText)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .xcCard(padding: 11)
    }
}
