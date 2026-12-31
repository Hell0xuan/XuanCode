import Foundation

public enum BitMaskError: Error, Equatable, LocalizedError, Sendable {
    case zeroMask
    case valueExceedsMaskCapacity(value: UInt8, maxAllowed: UInt8, mask: UInt8)
    case byteOffsetOutOfRange(offset: Int, count: Int)
    case mismatchedLengths

    public var errorDescription: String? {
        switch self {
        case .zeroMask:
            return "位掩码不能为 0x00"
        case .valueExceedsMaskCapacity(let value, let maxAllowed, let mask):
            return String(
                format: "候选值 0x%02X 超出掩码 0x%02X 可表示上限 0x%02X",
                value, mask, maxAllowed
            )
        case .byteOffsetOutOfRange(let offset, let count):
            return "字节偏移 \(offset) 超出数据组长度 \(count)"
        case .mismatchedLengths:
            return "原始数据与目标数据长度不一致"
        }
    }
}

/// 位掩码读写与逐字节/逐位 Diff 引擎。
public enum BitMaskEngine {
    /// 计算掩码可表示的最大无符号值（`2^popcount - 1`）。
    public static func maxValue(for mask: UInt8) throws -> UInt8 {
        guard mask != 0 else {
            throw BitMaskError.zeroMask
        }
        let bitCount = mask.nonzeroBitCount
        if bitCount >= 8 {
            return 0xFF
        }
        return UInt8((1 << bitCount) - 1)
    }

    /// 从单字节按掩码提取逻辑值（支持连续与非连续掩码）。
    public static func readValue(from byte: UInt8, mask: UInt8) throws -> UInt8 {
        guard mask != 0 else {
            throw BitMaskError.zeroMask
        }
        var result: UInt8 = 0
        var shift = 0
        for bit in 0..<8 {
            let bitMask = UInt8(1 << bit)
            if (mask & bitMask) != 0 {
                if (byte & bitMask) != 0 {
                    result |= UInt8(1 << shift)
                }
                shift += 1
            }
        }
        return result
    }

    /// 将逻辑值按掩码写入单字节，严格保留掩码以外的所有比特。
    public static func applyValue(_ value: UInt8, to byte: UInt8, mask: UInt8) throws -> UInt8 {
        let maxAllowed = try maxValue(for: mask)
        guard value <= maxAllowed else {
            throw BitMaskError.valueExceedsMaskCapacity(
                value: value,
                maxAllowed: maxAllowed,
                mask: mask
            )
        }

        var updated = byte & ~mask
        var shift = 0
        for bit in 0..<8 {
            let bitMask = UInt8(1 << bit)
            if (mask & bitMask) != 0 {
                if (value & UInt8(1 << shift)) != 0 {
                    updated |= bitMask
                }
                shift += 1
            }
        }
        return updated
    }

    /// 更新字节数组中指定偏移位置的掩码值。
    public static func updateBytes(
        _ bytes: [UInt8],
        offset: Int,
        mask: UInt8,
        value: UInt8
    ) throws -> [UInt8] {
        guard offset >= 0 && offset < bytes.count else {
            throw BitMaskError.byteOffsetOutOfRange(offset: offset, count: bytes.count)
        }
        var copy = bytes
        copy[offset] = try applyValue(value, to: copy[offset], mask: mask)
        return copy
    }

    /// 切换单个比特位（用于专家模式检查器）。
    public static func toggleBit(in byte: UInt8, bitIndex: Int) -> UInt8 {
        guard (0..<8).contains(bitIndex) else { return byte }
        return byte ^ UInt8(1 << bitIndex)
    }

    /// 生成数据组间的逐字节与逐位 Diff，并关联命中的参数名称。
    public static func diffDataGroups(
        original: [DataGroupSnapshot],
        modified: [DataGroupSnapshot],
        parameters: [CodingParameter] = []
    ) -> [ByteDiffEntry] {
        let originalMap = Dictionary(uniqueKeysWithValues: original.map { ($0.id, $0) })
        let modifiedMap = Dictionary(uniqueKeysWithValues: modified.map { ($0.id, $0) })
        let allIDs = Set(originalMap.keys).union(modifiedMap.keys).sorted()

        var entries: [ByteDiffEntry] = []

        for id in allIDs {
            guard let origGroup = originalMap[id],
                  let modGroup = modifiedMap[id] else {
                continue
            }
            let count = min(origGroup.bytes.count, modGroup.bytes.count)
            for offset in 0..<count {
                let oldVal = origGroup.bytes[offset]
                let newVal = modGroup.bytes[offset]
                guard oldVal != newVal else { continue }

                var bitChanges: [BitChange] = []
                for bit in stride(from: 7, through: 0, by: -1) {
                    let oldBit = ((oldVal >> bit) & 1) == 1
                    let newBit = ((newVal >> bit) & 1) == 1
                    if oldBit != newBit {
                        bitChanges.append(BitChange(bitIndex: bit, oldBit: oldBit, newBit: newBit))
                    }
                }

                let changedMask = oldVal ^ newVal
                let matchedNames = parameters.compactMap { param -> String? in
                    guard param.datagroup == id,
                          param.byteOffset == offset,
                          (param.mask & changedMask) != 0 else {
                        return nil
                    }
                    return param.name
                }

                entries.append(
                    ByteDiffEntry(
                        datagroup: id,
                        byteOffset: offset,
                        oldValue: oldVal,
                        newValue: newVal,
                        bitChanges: bitChanges,
                        relatedParameterNames: matchedNames
                    )
                )
            }
        }
        return entries
    }

    public static func formatHex(_ bytes: [UInt8]) -> String {
        bytes.map { String(format: "%02X", $0) }.joined(separator: " ")
    }

    public static func formatHex(_ data: Data) -> String {
        data.map { String(format: "%02X", $0) }.joined(separator: " ")
    }

    public static func formatBinary(_ byte: UInt8) -> String {
        let raw = String(byte, radix: 2)
        return String(repeating: "0", count: max(0, 8 - raw.count)) + raw
    }
}
