import SwiftUI
import XuanCodeCore

struct ECUListView: View {
    @EnvironmentObject private var appState: AppState
    var embedInNavigationStack: Bool = true
    @State private var searchText = ""

    private var filteredECUs: [ECUDescriptor] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return appState.ecus }
        return appState.ecus.filter {
            $0.shortName.localizedCaseInsensitiveContains(q) ||
            $0.displayName.localizedCaseInsensitiveContains(q) ||
            $0.hexAddress.localizedCaseInsensitiveContains(q) ||
            $0.cafd.id.localizedCaseInsensitiveContains(q)
        }
    }

    private let gridColumns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        if embedInNavigationStack {
            NavigationStack {
                contentView
            }
        } else {
            contentView
        }
    }

    private var contentView: some View {
        Group {
            if !appState.isConnected {
                emptyStateView
            } else {
                ScrollView {
                    VStack(spacing: 12) {
                        if appState.isDemoConnected {
                            XCDemoBanner(message: "以下控制单元（BDC_BODY3、HU_MGU、KOMBI 等）均为演示数据，真车连接后以实车扫描结果为准。")
                        } else {
                            XCReadOnlyBanner()
                        }

                        if appState.useGridLayout {
                            LazyVGrid(columns: gridColumns, spacing: 12) {
                                ForEach(filteredECUs) { ecu in
                                    NavigationLink(value: ecu.id) {
                                        ecuGridCell(ecu)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        } else {
                            LazyVStack(spacing: 10) {
                                ForEach(filteredECUs) { ecu in
                                    NavigationLink(value: ecu.id) {
                                        ecuListRow(ecu)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .padding(16)
                }
            }
        }
        .background(XCTheme.canvas.ignoresSafeArea())
        .navigationTitle("控制单元")
        .searchable(text: $searchText, prompt: "搜索 ECU、地址或 CAFD")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    withAnimation(XCTheme.springStandard) {
                        appState.useGridLayout.toggle()
                    }
                } label: {
                    Image(systemName: appState.useGridLayout ? "list.bullet" : "square.grid.2x2")
                }
                .accessibilityLabel("切换列表与网格视图")
            }
        }
        .navigationDestination(for: String.self) { ecuID in
            if let ecu = appState.ecus.first(where: { $0.id == ecuID }) {
                ECUDetailView(ecuID: ecu.id)
            }
        }
    }

    private var emptyStateView: some View {
        VStack(spacing: 14) {
            Image(systemName: "cpu")
                .font(.system(size: 40))
                .foregroundStyle(XCTheme.secondaryText)
            Text("尚未连接车辆")
                .font(.headline)
                .foregroundStyle(XCTheme.primaryText)
            Text("请在“连接”页选择演示车或 ENET 只读连接后查看控制单元。")
                .font(.caption)
                .foregroundStyle(XCTheme.secondaryText)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 36)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func ecuListRow(_ ecu: ECUDescriptor) -> some View {
        let diffCount = appState.diffs(for: ecu).count
        return HStack(spacing: 12) {
            Text(ecu.hexAddress)
                .font(.system(.caption, design: .monospaced).weight(.bold))
                .foregroundStyle(XCTheme.accent)
                .frame(width: 48, height: 40)
                .background(XCTheme.accent.opacity(0.10))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(ecu.shortName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(XCTheme.primaryText)
                    if ecu.isDemoData {
                        XCBadge(text: "DEMO", tone: .accent)
                    }
                    if ecu.safetyClass.isCodingBlocked {
                        XCBadge(text: "安全禁写", tone: .danger)
                    } else if ecu.isSignedOrLocked {
                        XCBadge(text: "已锁定", tone: .caution)
                    }
                    if diffCount > 0 {
                        XCBadge(text: "\(diffCount) 处待预览", tone: .accent)
                    }
                }
                Text(ecu.displayName)
                    .font(.caption)
                    .foregroundStyle(XCTheme.secondaryText)
                Text(ecu.cafd.formatted)
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(XCTheme.secondaryText)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(XCTheme.secondaryText)
        }
        .xcCard(padding: 12)
    }

    private func ecuGridCell(_ ecu: ECUDescriptor) -> some View {
        let diffCount = appState.diffs(for: ecu).count
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(ecu.hexAddress)
                    .font(.system(.caption2, design: .monospaced).weight(.bold))
                    .foregroundStyle(XCTheme.accent)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(XCTheme.accent.opacity(0.10))
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                Spacer()
                if ecu.safetyClass.isCodingBlocked {
                    Image(systemName: "shield.slash.fill").foregroundStyle(.red).font(.caption)
                } else if ecu.isSignedOrLocked {
                    Image(systemName: "lock.fill").foregroundStyle(.orange).font(.caption)
                }
            }
            Text(ecu.shortName)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(XCTheme.primaryText)
                .lineLimit(1)
            Text(ecu.displayName)
                .font(.caption2)
                .foregroundStyle(XCTheme.secondaryText)
                .lineLimit(2)
            Spacer(minLength: 0)
            HStack {
                if diffCount > 0 {
                    XCBadge(text: "\(diffCount) 变更", tone: .accent)
                } else {
                    XCBadge(text: ecu.isDemoData ? "DEMO" : "只读", tone: ecu.isDemoData ? .accent : .neutral)
                }
                Spacer()
            }
        }
        .frame(maxWidth: .infinity, minHeight: 118, alignment: .topLeading)
        .xcCard(padding: 12)
    }
}
