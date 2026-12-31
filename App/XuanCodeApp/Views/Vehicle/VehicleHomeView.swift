import SwiftUI
import XuanCodeCore

/// VIN 打码工具（默认遮盖中段字符，避免截屏/分享泄露敏感车架号）。
enum VINMasker {
    static func mask(_ vin: String) -> String {
        let trimmed = vin.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "••••" }
        if trimmed.count > 8 {
            return "\(trimmed.prefix(4))••••••\(trimmed.suffix(4))"
        }
        if trimmed.count > 4 {
            return "\(trimmed.prefix(2))••••\(trimmed.suffix(2))"
        }
        return "••••"
    }
}

/// 车辆主页二级路由。
enum VehicleRoute: Hashable {
    case ecuList
    case backups
    case packetLogs
}

/// 连接成功后展示的车辆主页：3D 轿车、核心车辆信息、业务入口与断开控制。
struct VehicleHomeView: View {
    @EnvironmentObject private var appState: AppState
    let identity: VehicleIdentity

    @State private var navigationPath = NavigationPath()
    @State private var revealVIN = false

    private let infoGridColumns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    var body: some View {
        NavigationStack(path: $navigationPath) {
            ScrollView {
                VStack(spacing: 14) {
                    vehicleHeader

                    Vehicle3DShowcaseView()
                        .frame(height: 260)

                    vehicleInfoGrid

                    navigationEntriesSection

                    if !identity.isDemoData {
                        XCReadOnlyBanner()
                    }

                    disconnectFooterButton
                }
                .padding(16)
            }
            .background(XCTheme.canvas.ignoresSafeArea())
            .navigationTitle("车辆概览")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await appState.disconnect() }
                    } label: {
                        Text("断开")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.red)
                            .underline(false)
                            .padding(.vertical, 4)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .navigationDestination(for: VehicleRoute.self) { route in
                switch route {
                case .ecuList:
                    ECUListView(embedInNavigationStack: false)
                case .backups:
                    DatabaseAndBackupView(embedInNavigationStack: false, initialSection: .backups)
                case .packetLogs:
                    PacketLogView(embedInNavigationStack: false)
                }
            }
        }
    }

    private var vehicleHeader: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(cleanDemoSuffix(identity.modelDescription))
                    .font(.title3.weight(.bold))
                    .foregroundStyle(XCTheme.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .truncationMode(.tail)
                Text("\(cleanDemoSuffix(identity.chassisCode)) · \(cleanDemoSuffix(identity.engineCode))")
                    .font(.caption)
                    .foregroundStyle(XCTheme.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                    .truncationMode(.tail)
            }
            Spacer(minLength: 8)
            XCBadge(
                text: identity.isDemoData ? "演示车辆 · DEMO" : "实车只读",
                tone: identity.isDemoData ? .accent : .success
            )
            .fixedSize()
        }
    }

    private var connectionMethodLabel: String {
        if identity.activeProtocol == .demo {
            return "模拟通道"
        }
        let protoShort = identity.activeProtocol == .hsfz ? "HSFZ" : "DoIP"
        return "\(appState.selectedTransportKind.shortTag) · \(protoShort)"
    }

    private func cleanDemoSuffix(_ raw: String) -> String {
        let cleaned = raw
            .replacingOccurrences(of: "（演示车辆）", with: "")
            .replacingOccurrences(of: "(演示车辆)", with: "")
            .replacingOccurrences(of: " (DEMO)", with: "")
            .replacingOccurrences(of: "(DEMO)", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? raw : cleaned
    }

    private func preventDemoOrphanWrap(_ raw: String) -> String {
        raw.replacingOccurrences(of: " (DEMO)", with: "\u{00A0}(DEMO)")
    }

    private var vehicleInfoGrid: some View {
        LazyVGrid(columns: infoGridColumns, spacing: 10) {
            vinInfoCard
            metricCard(
                title: "I-Level",
                value: cleanDemoSuffix(identity.iLevel.current),
                monospaced: true,
                icon: "cpu.fill"
            )
            metricCard(
                title: "在线 ECU",
                value: "\(appState.ecus.count) 个",
                monospaced: false,
                icon: "square.grid.2x2.fill"
            )
            metricCard(
                title: "连接方式",
                value: connectionMethodLabel,
                monospaced: false,
                icon: "cable.connector"
            )
        }
    }

    private var vinInfoCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Label("VIN", systemImage: "barcode")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(XCTheme.secondaryText)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Button {
                    withAnimation(XCTheme.springQuick) {
                        revealVIN.toggle()
                    }
                } label: {
                    Image(systemName: revealVIN ? "eye.slash" : "eye")
                        .font(.caption2)
                        .foregroundStyle(XCTheme.secondaryText)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(revealVIN ? "隐藏 VIN" : "显示完整 VIN")
            }
            .frame(height: 18)

            Text(preventDemoOrphanWrap(revealVIN ? identity.vin : VINMasker.mask(identity.vin)))
                .font(.system(.caption, design: .monospaced).weight(.semibold))
                .foregroundStyle(XCTheme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
                .truncationMode(.tail)
        }
        .frame(maxWidth: .infinity, minHeight: 70, maxHeight: 70, alignment: .topLeading)
        .xcCard(padding: 12)
    }

    private func metricCard(
        title: String,
        value: String,
        monospaced: Bool,
        icon: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Label(title, systemImage: icon)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(XCTheme.secondaryText)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .frame(height: 18)

            Text(preventDemoOrphanWrap(value))
                .font(
                    monospaced
                        ? .system(.caption, design: .monospaced).weight(.semibold)
                        : .caption.weight(.semibold)
                )
                .foregroundStyle(XCTheme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
                .truncationMode(.tail)
        }
        .frame(maxWidth: .infinity, minHeight: 70, maxHeight: 70, alignment: .topLeading)
        .xcCard(padding: 12)
    }

    private var navigationEntriesSection: some View {
        VStack(spacing: 10) {
            NavigationLink(value: VehicleRoute.ecuList) {
                HStack(spacing: 12) {
                    Image(systemName: "cpu")
                        .font(.title3)
                        .foregroundStyle(Color.white)
                        .frame(width: 40, height: 40)
                        .background(XCTheme.accent)
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))

                    VStack(alignment: .leading, spacing: 2) {
                        Text("控制单元列表（ECU）")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(XCTheme.primaryText)
                        Text("已识别 \(appState.ecus.count) 个控制单元 · 基础/专家检查器")
                            .font(.caption)
                            .foregroundStyle(XCTheme.secondaryText)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(XCTheme.secondaryText)
                }
                .xcCard(padding: 13)
            }
            .buttonStyle(.plain)

            HStack(spacing: 10) {
                NavigationLink(value: VehicleRoute.backups) {
                    secondaryEntryCard(
                        icon: "externaldrive.badge.checkmark",
                        title: "备份与数据",
                        subtitle: "\(appState.backups.count) 份备份"
                    )
                }
                .buttonStyle(.plain)

                NavigationLink(value: VehicleRoute.packetLogs) {
                    secondaryEntryCard(
                        icon: "list.bullet.rectangle",
                        title: "报文日志",
                        subtitle: "\(appState.packetLogs.count) 条记录"
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func secondaryEntryCard(icon: String, title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: icon)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(XCTheme.accent)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(XCTheme.secondaryText)
            }
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(XCTheme.primaryText)
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(XCTheme.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .xcCard(padding: 12)
    }

    private var disconnectFooterButton: some View {
        Button {
            Task { await appState.disconnect() }
        } label: {
            Label("断开连接，返回连接页", systemImage: "cable.connector.slash")
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(XCTheme.surfaceSecondary)
                .foregroundStyle(XCTheme.primaryText)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .padding(.top, 2)
    }
}
