import SwiftUI
import XuanCodeCore

/// Lab 实验室模块：
/// 1. 隐藏功能图鉴（卡片墙 + 分类筛选 + 详情抽屉联动 Studio）
/// 2. 改装规划（目标功能 → 当前基线已有 vs 缺少硬件清单 + 勾选进度与预算区间演示）
struct LabHomeView: View {
    @EnvironmentObject private var appState: AppState

    @State private var segment: LabSegment = .atlas
    @State private var selectedCategory: HiddenFeatureCategory = .all
    @State private var selectedFeature: HiddenFeatureItem?
    @State private var selectedGoalID: String = RetrofitGoal.allGoals[0].id

    enum LabSegment: String, CaseIterable, Identifiable {
        case atlas = "隐藏功能图鉴"
        case retrofit = "改装规划"
        var id: String { rawValue }
    }

    private var filteredFeatures: [HiddenFeatureItem] {
        guard selectedCategory != .all else { return HiddenFeatureItem.allItems }
        return HiddenFeatureItem.allItems.filter { $0.category == selectedCategory }
    }

    private var selectedGoal: RetrofitGoal {
        RetrofitGoal.allGoals.first { $0.id == selectedGoalID } ?? RetrofitGoal.allGoals[0]
    }

    private let gridColumns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    Picker("实验室视图", selection: $segment.animation(XCTheme.springQuick)) {
                        ForEach(LabSegment.allCases) { item in
                            Text(item.rawValue).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)

                    if segment == .atlas {
                        hiddenFeatureAtlasSection
                    } else {
                        retrofitPlannerSection
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 96)
            }
            .background(XCTheme.canvas.ignoresSafeArea())
            .navigationTitle("Lab 实验室")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    XCBadge(text: "DEMO", tone: .accent)
                }
            }
            .sheet(item: $selectedFeature) { feature in
                featureDetailSheet(feature)
                    .presentationDetents([.medium])
                    .presentationDragIndicator(.visible)
            }
        }
    }

    // MARK: - 1. 隐藏功能图鉴卡片墙

    private var hiddenFeatureAtlasSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(HiddenFeatureCategory.allCases) { category in
                        let active = selectedCategory == category
                        Button {
                            XCHaptics.selection()
                            withAnimation(XCTheme.springQuick) {
                                selectedCategory = category
                            }
                        } label: {
                            Text(category.title)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(active ? .white : XCTheme.primaryText)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 6)
                                .background(active ? XCTheme.accent : XCTheme.surfaceSecondary)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(XCPressableCardStyle(scale: 0.95, withHaptic: false))
                    }
                }
            }

            LazyVGrid(columns: gridColumns, spacing: 10) {
                ForEach(Array(filteredFeatures.enumerated()), id: \.element.id) { index, item in
                    Button {
                        XCHaptics.light()
                        selectedFeature = item
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Image(systemName: item.iconName)
                                    .font(.title3.weight(XCTheme.iconWeight))
                                    .foregroundStyle(XCTheme.accent)
                                    .frame(width: 34, height: 34)
                                    .background(XCTheme.accentSoft)
                                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                                Spacer()
                                XCBadge(
                                    text: item.category.title,
                                    tone: .neutral
                                )
                            }

                            Text(item.title)
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(XCTheme.primaryText)
                                .lineLimit(1)

                            Text(item.summary)
                                .font(.caption2)
                                .foregroundStyle(XCTheme.secondaryText)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)

                            Spacer(minLength: 0)

                            HStack {
                                Text(item.ecuShortName)
                                    .font(XCType.monoSmall)
                                    .foregroundStyle(XCTheme.tertiaryText)
                                    .lineLimit(1)
                                Spacer()
                                Circle()
                                    .fill(item.riskLevel == .low ? XCTheme.success : XCTheme.caution)
                                    .frame(width: 6, height: 6)
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 146, alignment: .topLeading)
                        .xcCard(padding: 12)
                    }
                    .buttonStyle(XCPressableCardStyle(scale: 0.97, withHaptic: false))
                    .xcStaggered(index: index)
                }
            }
        }
    }

    private func featureDetailSheet(_ feature: HiddenFeatureItem) -> some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    Image(systemName: feature.iconName)
                        .font(.title2.weight(XCTheme.iconWeight))
                        .foregroundStyle(.white)
                        .frame(width: 48, height: 48)
                        .background(XCTheme.accent)
                        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(feature.title)
                            .font(XCType.title)
                            .foregroundStyle(XCTheme.primaryText)
                        HStack(spacing: 6) {
                            XCBadge(text: feature.ecuShortName, tone: .accent)
                            XCBadge(
                                text: feature.riskLevel.displayName,
                                tone: feature.riskLevel == .low ? .success : .caution
                            )
                        }
                    }
                    Spacer()
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("效果说明")
                        .font(XCType.micro)
                        .foregroundStyle(XCTheme.secondaryText)
                    Text(feature.detailEffect)
                        .font(.subheadline)
                        .foregroundStyle(XCTheme.primaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .xcCard(padding: 12)

                HStack {
                    Text("前置条件")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(XCTheme.secondaryText)
                    Spacer()
                    Text(feature.precondition)
                        .font(.caption)
                        .foregroundStyle(XCTheme.primaryText)
                }
                .xcCard(padding: 12)

                Spacer()

                Button {
                    selectedFeature = nil
                    appState.openStudioWorkspace(section: 0, searchQuery: feature.studioSearchKeyword)
                } label: {
                    Label("前往 Studio 搜索演示", systemImage: "arrow.up.forward.square")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(XCTheme.accent)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: XCRadius.sm, style: .continuous))
                }
                .buttonStyle(XCPressableCardStyle(scale: 0.98, withHaptic: false))
            }
            .padding(16)
            .background(XCTheme.canvas.ignoresSafeArea())
            .navigationTitle("功能图鉴")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { selectedFeature = nil }
                }
            }
        }
    }

    // MARK: - 2. 改装规划（缺什么硬件清单演示）

    private var retrofitPlannerSection: some View {
        let goal = selectedGoal
        let checkedCount = goal.missingParts.filter { appState.checkedRetrofitPartIDs.contains($0.id) }.count
        let progress = goal.missingParts.isEmpty ? 0.0 : Double(checkedCount) / Double(goal.missingParts.count)

        return VStack(alignment: .leading, spacing: 12) {
            Text("选择你想加装的原厂功能，查看缺少硬件与预算区间（DEMO 演示清单）：")
                .font(.caption)
                .foregroundStyle(XCTheme.secondaryText)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(RetrofitGoal.allGoals) { item in
                        let isSelected = item.id == goal.id
                        Button {
                            XCHaptics.selection()
                            withAnimation(XCTheme.springQuick) {
                                selectedGoalID = item.id
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: item.iconName)
                                    .font(.caption)
                                Text(item.title)
                                    .font(.caption.weight(.semibold))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(isSelected ? .white : XCTheme.primaryText)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(isSelected ? XCTheme.accent : XCTheme.surfaceSecondary)
                            .clipShape(Capsule())
                        }
                        .buttonStyle(XCPressableCardStyle(scale: 0.96, withHaptic: false))
                    }
                }
            }

            // 目标摘要卡
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(goal.title)
                            .font(XCType.title)
                            .foregroundStyle(XCTheme.primaryText)
                        Text("参考总预算：\(goal.totalBudgetText)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(XCTheme.accent)
                    }
                    Spacer()
                    XCBadge(text: goal.difficulty, tone: goal.difficulty == "高难度" ? .caution : .neutral)
                }

                HStack(spacing: 8) {
                    if goal.requiresCoding {
                        XCBadge(text: "需要 VO 编码", tone: .accent)
                    }
                    if goal.requiresFSC {
                        XCBadge(text: "需要 FSC 证书", tone: .caution)
                    }
                    Spacer()
                    Text("备料 \(checkedCount)/\(goal.missingParts.count)")
                        .font(XCType.monoSmall)
                        .foregroundStyle(XCTheme.secondaryText)
                }

                XCScanProgressBar(progress: progress, tint: progress >= 1 ? XCTheme.success : XCTheme.accent)
            }
            .xcCard(padding: 14, elevated: true)

            // 当前基线已有
            VStack(alignment: .leading, spacing: 6) {
                Text("假设基线已有条件")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(XCTheme.secondaryText)
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(goal.alreadyHaveSummary, id: \.self) { have in
                        HStack(spacing: 8) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(XCTheme.success)
                            Text(have)
                                .font(.caption)
                                .foregroundStyle(XCTheme.primaryText)
                            Spacer()
                        }
                    }
                }
                .xcCard(padding: 12)
            }

            // 缺少硬件清单（可勾选）
            VStack(alignment: .leading, spacing: 8) {
                Text("缺少硬件与软件清单（轻触勾选准备进度）")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(XCTheme.secondaryText)

                ForEach(Array(goal.missingParts.enumerated()), id: \.element.id) { index, part in
                    let isChecked = appState.checkedRetrofitPartIDs.contains(part.id)
                    Button {
                        appState.toggleRetrofitPart(part.id)
                    } label: {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: isChecked ? "checkmark.circle.fill" : "circle")
                                .font(.title3)
                                .foregroundStyle(isChecked ? XCTheme.success : XCTheme.borderStrong)
                                .padding(.top, 1)

                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(part.name)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(isChecked ? XCTheme.secondaryText : XCTheme.primaryText)
                                        .strikethrough(isChecked)
                                        .multilineTextAlignment(.leading)
                                }
                                HStack(spacing: 6) {
                                    XCBadge(text: part.partCategory, tone: .neutral)
                                    XCBadge(text: part.isRequired ? "必备" : "可选", tone: part.isRequired ? .caution : .accent)
                                    Text(part.note)
                                        .font(.caption2)
                                        .foregroundStyle(XCTheme.secondaryText)
                                        .lineLimit(1)
                                }
                            }
                            Spacer(minLength: 4)
                            Text("¥\(part.estimatedPriceRMB.lowerBound)–\(part.estimatedPriceRMB.upperBound)")
                                .font(XCType.monoSmall)
                                .foregroundStyle(XCTheme.primaryText)
                        }
                        .xcCard(padding: 12)
                    }
                    .buttonStyle(XCPressableCardStyle(scale: 0.985, withHaptic: false))
                    .xcStaggered(index: index)
                }
            }
        }
    }
}
