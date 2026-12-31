import SwiftUI
import UniformTypeIdentifiers
import XuanCodeCore

struct DatabaseAndBackupView: View {
    @EnvironmentObject private var appState: AppState
    let embedInNavigationStack: Bool
    @State private var section: DataSection
    @State private var showFileImporter = false

    enum DataSection: String, CaseIterable, Identifiable {
        case databases = "编码数据库"
        case backups = "备份与恢复"
        var id: String { rawValue }
    }

    init(embedInNavigationStack: Bool = true, initialSection: DataSection = .databases) {
        self.embedInNavigationStack = embedInNavigationStack
        self._section = State(initialValue: initialSection)
    }

    private var importContentTypes: [UTType] {
        var types: [UTType] = [.json, .plainText]
        if let yaml = UTType(filenameExtension: "yaml") { types.append(yaml) }
        if let yml = UTType(filenameExtension: "yml") { types.append(yml) }
        return types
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
        ScrollView {
            VStack(spacing: 14) {
                Picker("分类", selection: $section.animation(XCTheme.springQuick)) {
                    ForEach(DataSection.allCases) { item in
                        Text(item.rawValue).tag(item)
                    }
                }
                .pickerStyle(.segmented)

                if section == .databases {
                    databasesSection
                } else {
                    backupsSection
                }
            }
            .padding(16)
        }
        .background(XCTheme.canvas.ignoresSafeArea())
        .navigationTitle("数据与备份")
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: importContentTypes,
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                let accessing = url.startAccessingSecurityScopedResource()
                defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                do {
                    let data = try Data(contentsOf: url)
                    appState.importDatabase(data: data, fileName: url.lastPathComponent)
                } catch {
                    appState.lastErrorMessage = "读取文件失败：\(error.localizedDescription)"
                }
            case .failure(let error):
                appState.lastErrorMessage = "选择文件失败：\(error.localizedDescription)"
            }
        }
    }

    private var databasesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            // 导入操作区
            VStack(spacing: 8) {
                Button {
                    showFileImporter = true
                } label: {
                    Label("导入 JSON / YAML 编码数据库", systemImage: "square.and.arrow.down.on.square")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(XCTheme.accent)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                HStack(spacing: 8) {
                    Button {
                        appState.loadBuiltInSampleYAML()
                    } label: {
                        Text("载入示例 YAML")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(XCTheme.surfaceSecondary)
                            .foregroundStyle(XCTheme.primaryText)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }

                    Button {
                        appState.loadBuiltInSampleJSON()
                    } label: {
                        Text("载入示例 JSON")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(XCTheme.surfaceSecondary)
                            .foregroundStyle(XCTheme.primaryText)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
            }
            .xcCard()

            // 已加载数据库列表
            ForEach(appState.databases) { db in
                let isActive = db.id == appState.activeDatabaseID
                Button {
                    withAnimation(XCTheme.springQuick) {
                        appState.activeDatabaseID = db.id
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(db.name)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(XCTheme.primaryText)
                            Spacer()
                            if isActive {
                                XCBadge(text: "当前启用", tone: .accent)
                            }
                            XCBadge(
                                text: db.origin.displayName,
                                tone: db.origin == .demoPlaceholder ? .caution : .success
                            )
                        }
                        Text(db.disclaimer)
                            .font(.caption2)
                            .foregroundStyle(XCTheme.secondaryText)
                            .multilineTextAlignment(.leading)

                        HStack(spacing: 12) {
                            Text("Schema v\(db.schemaVersion)")
                            Text("\(db.ecuRuleSets.count) 个 ECU")
                            Text("\(db.totalParameterCount) 项参数")
                        }
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(XCTheme.secondaryText)
                    }
                    .padding(14)
                    .background(XCTheme.surface)
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(isActive ? XCTheme.accent : XCTheme.border, lineWidth: isActive ? 1.5 : 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            // 当前启用数据库规则明细
            if let active = appState.activeDatabase {
                VStack(alignment: .leading, spacing: 8) {
                    Text("当前规则明细（\(active.name)）")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(XCTheme.secondaryText)
                    ForEach(active.ecuRuleSets) { set in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(set.ecu)
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(XCTheme.primaryText)
                                Spacer()
                                Text(set.cafdSignature.formatted)
                                    .font(.system(.caption2, design: .monospaced))
                                    .foregroundStyle(XCTheme.accent)
                            }
                            ForEach(set.parameters) { param in
                                HStack {
                                    Text(param.name)
                                        .font(.caption)
                                        .foregroundStyle(XCTheme.primaryText)
                                    Spacer()
                                    Text("\(param.hexDataGroup)[\(param.byteOffset)] &\(param.hexMask)")
                                        .font(.system(.caption2, design: .monospaced))
                                        .foregroundStyle(XCTheme.secondaryText)
                                }
                            }
                        }
                        .xcCard(padding: 12)
                    }
                }
            }
        }
    }

    private var backupsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            if appState.backups.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "externaldrive")
                        .font(.system(size: 32))
                        .foregroundStyle(XCTheme.secondaryText)
                    Text("暂无备份记录")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(XCTheme.primaryText)
                    Text("在控制单元详情页点击“立即备份”或执行 Dry-Run 时会自动生成 SHA-256 备份。")
                        .font(.caption)
                        .foregroundStyle(XCTheme.secondaryText)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 36)
                .xcCard()
            } else {
                ForEach(appState.backups) { backup in
                    let valid = backup.verifyIntegrity()
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(backup.ecuShortName)
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(XCTheme.primaryText)
                            Text(String(format: "0x%02X", backup.ecuAddress))
                                .font(.system(.caption2, design: .monospaced))
                                .foregroundStyle(XCTheme.accent)
                            Spacer()
                            XCBadge(text: valid ? "校验通过" : "校验异常", tone: valid ? .success : .danger)
                            if backup.isDemoData {
                                XCBadge(text: "DEMO", tone: .accent)
                            }
                        }

                        Text("CAFD: \(backup.cafd.formatted)")
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundStyle(XCTheme.secondaryText)
                        Text("SHA-256: \(backup.shortChecksum)… · \(backup.createdAt.formatted(date: .abbreviated, time: .shortened))")
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundStyle(XCTheme.secondaryText)
                        if !backup.note.isEmpty {
                            Text(backup.note)
                                .font(.caption2)
                                .foregroundStyle(XCTheme.secondaryText)
                        }

                        HStack(spacing: 8) {
                            if let url = appState.exportBackupFileURL(for: backup) {
                                ShareLink(item: url) {
                                    Label("导出 JSON", systemImage: "square.and.arrow.up")
                                        .font(.caption.weight(.semibold))
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 8)
                                        .background(XCTheme.surfaceSecondary)
                                        .foregroundStyle(XCTheme.primaryText)
                                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                }
                            }

                            Button {
                                Task { await appState.restore(backup: backup) }
                            } label: {
                                Label(appState.isDemoConnected ? "恢复" : "只读禁用", systemImage: "arrow.uturn.backward")
                                    .font(.caption.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(appState.isDemoConnected ? XCTheme.accent : XCTheme.surfaceSecondary)
                                    .foregroundStyle(appState.isDemoConnected ? .white : XCTheme.secondaryText)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .disabled(!appState.isDemoConnected)

                            Button(role: .destructive) {
                                Task { await appState.deleteBackup(backup) }
                            } label: {
                                Image(systemName: "trash")
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(XCTheme.surfaceSecondary)
                                    .foregroundStyle(.red)
                                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                        }
                    }
                    .xcCard()
                }
            }
        }
    }
}
