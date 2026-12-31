import SwiftUI
import XuanCodeCore

struct PacketLogView: View {
    @EnvironmentObject private var appState: AppState
    var embedInNavigationStack: Bool = true
    @State private var directionFilter: PacketDirection?
    @State private var exportedURL: URL?

    private var filteredLogs: [RawPacketLogEntry] {
        guard let directionFilter else { return appState.packetLogs }
        return appState.packetLogs.filter { $0.direction == directionFilter }
    }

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
        VStack(spacing: 0) {
            // 方向筛选栏
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    filterChip(title: "全部 (\(appState.packetLogs.count))", target: nil)
                    filterChip(title: "TX", target: .tx)
                    filterChip(title: "RX", target: .rx)
                    filterChip(title: "SYSTEM", target: .system)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
            .background(XCTheme.surface)
            .overlay(alignment: .bottom) {
                Divider().overlay(XCTheme.border)
            }

            if filteredLogs.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "waveform.path.ecg")
                        .font(.system(size: 36))
                        .foregroundStyle(XCTheme.secondaryText)
                    Text("暂无原始报文日志")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(XCTheme.primaryText)
                    Text("建立演示或 ENET 连接后，所有 HSFZ / DoIP / UDS 收发报文将记录于此。")
                        .font(.caption)
                        .foregroundStyle(XCTheme.secondaryText)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 36)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(filteredLogs) { entry in
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            XCBadge(
                                text: entry.direction.label,
                                tone: entry.direction == .tx ? .accent : (entry.direction == .rx ? .success : .neutral)
                            )
                            XCBadge(text: entry.protocolKind.rawValue.uppercased(), tone: .neutral)
                            if let addr = entry.formattedAddress {
                                Text(addr)
                                    .font(.system(.caption2, design: .monospaced).weight(.semibold))
                                    .foregroundStyle(XCTheme.primaryText)
                            }
                            Spacer()
                            Text(entry.timestamp.formatted(date: .omitted, time: .standard))
                                .font(.system(.caption2, design: .monospaced))
                                .foregroundStyle(XCTheme.secondaryText)
                        }
                        Text(entry.summary)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(XCTheme.primaryText)
                        Text(entry.hexPayload)
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundStyle(XCTheme.secondaryText)
                            .textSelection(.enabled)
                    }
                    .listRowBackground(XCTheme.surface)
                }
                .listStyle(.plain)
            }
        }
        .background(XCTheme.canvas.ignoresSafeArea())
        .navigationTitle("报文日志")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    Task { await appState.refreshPacketLogs() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                if let url = exportedURL {
                    ShareLink(item: url) {
                        Image(systemName: "square.and.arrow.up")
                    }
                } else {
                    Button {
                        Task { exportedURL = await appState.exportLogsFileURL() }
                    } label: {
                        Image(systemName: "doc.text")
                    }
                    .disabled(appState.packetLogs.isEmpty)
                }

                Button(role: .destructive) {
                    Task {
                        await appState.clearPacketLogs()
                        exportedURL = nil
                    }
                } label: {
                    Image(systemName: "trash")
                }
                .disabled(appState.packetLogs.isEmpty)
            }
        }
        .task {
            await appState.refreshPacketLogs()
        }
    }

    private func filterChip(title: String, target: PacketDirection?) -> some View {
        let isActive = directionFilter == target
        return Button {
            withAnimation(XCTheme.springQuick) {
                directionFilter = target
            }
        } label: {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(isActive ? Color.white : XCTheme.primaryText)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(isActive ? XCTheme.accent : XCTheme.surfaceSecondary)
                .clipShape(Capsule())
        }
    }
}
