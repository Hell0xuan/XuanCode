import SwiftUI
import XuanCodeCore

struct ExpertByteInspectorView: View {
    @EnvironmentObject private var appState: AppState
    let ecu: ECUDescriptor

    @State private var selectedGroupIndex = 0
    @State private var selectedByteOffset = 0

    private let byteColumns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 8)

    var body: some View {
        let originalGroups = ecu.dataGroups
        let workingGroups = appState.workingDataGroups(for: ecu)

        guard !workingGroups.isEmpty else {
            return AnyView(
                Text("当前控制单元暂无可读数据组。")
                    .font(.caption)
                    .foregroundStyle(XCTheme.secondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .xcCard()
            )
        }

        let safeGroupIdx = min(selectedGroupIndex, workingGroups.count - 1)
        let workingGroup = workingGroups[safeGroupIdx]
        let originalGroup = originalGroups.first { $0.id == workingGroup.id }
        let safeOffset = min(selectedByteOffset, max(0, workingGroup.bytes.count - 1))
        let selectedByte = workingGroup.bytes.isEmpty ? 0 : workingGroup.bytes[safeOffset]
        let originalByte = (originalGroup?.bytes.indices.contains(safeOffset) == true) ? originalGroup!.bytes[safeOffset] : selectedByte

        return AnyView(
            VStack(alignment: .leading, spacing: 12) {
                // 数据组选择
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(workingGroups.indices, id: \.self) { idx in
                            let group = workingGroups[idx]
                            let isActive = idx == safeGroupIdx
                            Button {
                                withAnimation(XCTheme.springQuick) {
                                    selectedGroupIndex = idx
                                    selectedByteOffset = 0
                                }
                            } label: {
                                Text("\(group.hexID) · \(group.name)")
                                    .font(.system(.caption, design: .monospaced).weight(.semibold))
                                    .foregroundStyle(isActive ? Color.white : XCTheme.primaryText)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(isActive ? XCTheme.accent : XCTheme.surfaceSecondary)
                                    .clipShape(Capsule())
                            }
                        }
                    }
                }

                // 字节网格
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("十六进制字节视图")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(XCTheme.secondaryText)
                        Spacer()
                        if workingGroup.isDemoPlaceholder {
                            XCBadge(text: "演示占位字节", tone: .accent)
                        }
                    }

                    LazyVGrid(columns: byteColumns, spacing: 6) {
                        ForEach(workingGroup.bytes.indices, id: \.self) { offset in
                            let val = workingGroup.bytes[offset]
                            let orig = (originalGroup?.bytes.indices.contains(offset) == true) ? originalGroup!.bytes[offset] : val
                            let isModified = val != orig
                            let isSelected = offset == safeOffset

                            Button {
                                withAnimation(XCTheme.springQuick) {
                                    selectedByteOffset = offset
                                }
                            } label: {
                                VStack(spacing: 2) {
                                    Text(String(format: "%02d", offset))
                                        .font(.system(size: 8, design: .monospaced))
                                        .foregroundStyle(isSelected ? Color.white.opacity(0.8) : XCTheme.secondaryText)
                                    Text(String(format: "%02X", val))
                                        .font(.system(.caption, design: .monospaced).weight(.bold))
                                        .foregroundStyle(
                                            isSelected ? Color.white : (isModified ? XCTheme.accent : XCTheme.primaryText)
                                        )
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .background(
                                    isSelected
                                        ? XCTheme.accent
                                        : (isModified ? XCTheme.accent.opacity(0.14) : XCTheme.surfaceSecondary)
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .xcCard()

                // 选中字节位检查器
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text(String(format: "Byte %d 比特检查器", safeOffset))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(XCTheme.primaryText)
                        Spacer()
                        Text(String(format: "0x%02X  (%@)", selectedByte, BitMaskEngine.formatBinary(selectedByte)))
                            .font(.system(.caption, design: .monospaced).weight(.semibold))
                            .foregroundStyle(XCTheme.accent)
                    }

                    if selectedByte != originalByte {
                        Text(String(format: "原始值：0x%02X (%@)", originalByte, BitMaskEngine.formatBinary(originalByte)))
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundStyle(XCTheme.secondaryText)
                    }

                    HStack(spacing: 6) {
                        ForEach((0..<8).reversed(), id: \.self) { bitIndex in
                            let bitIsOn = ((selectedByte >> bitIndex) & 1) == 1
                            let origIsOn = ((originalByte >> bitIndex) & 1) == 1
                            let bitChanged = bitIsOn != origIsOn

                            Button {
                                appState.stageToggleBit(
                                    ecu: ecu,
                                    datagroupID: workingGroup.id,
                                    byteOffset: safeOffset,
                                    bitIndex: bitIndex
                                )
                            } label: {
                                VStack(spacing: 4) {
                                    Text("b\(bitIndex)")
                                        .font(.system(size: 9, design: .monospaced))
                                        .foregroundStyle(XCTheme.secondaryText)
                                    Text(bitIsOn ? "1" : "0")
                                        .font(.system(.callout, design: .monospaced).weight(.bold))
                                        .foregroundStyle(bitIsOn ? Color.white : XCTheme.primaryText)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 8)
                                        .background(bitIsOn ? XCTheme.accent : XCTheme.surfaceSecondary)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                .strokeBorder(bitChanged ? Color.orange : Color.clear, lineWidth: 1.5)
                                        )
                                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                }
                            }
                            .buttonStyle(.plain)
                            .disabled(!appState.isDemoConnected)
                        }
                    }

                    Text(appState.isDemoConnected ? "演示模式下可点击任意比特暂存修改，并通过 Diff 预览 Dry-Run。" : "真车第一期为只读查看模式，比特切换已禁用。")
                        .font(.caption2)
                        .foregroundStyle(XCTheme.secondaryText)
                }
                .xcCard()
            }
        )
    }
}
