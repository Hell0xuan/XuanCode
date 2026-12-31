import Foundation

public enum DatabaseImportFormat: String, Sendable {
    case json
    case yaml
    case auto
}

public enum DatabaseImportError: Error, Equatable, LocalizedError, Sendable {
    case emptyInput
    case unsupportedFormat
    case parseFailed(String)
    case validationFailed([String])

    public var errorDescription: String? {
        switch self {
        case .emptyInput:
            return "导入内容为空。"
        case .unsupportedFormat:
            return "不支持的文件格式，请导入 JSON 或 YAML 文件。"
        case .parseFailed(let message):
            return "数据库解析失败：\(message)"
        case .validationFailed(let issues):
            return "数据库校验未通过：\n" + issues.joined(separator: "\n")
        }
    }
}

/// 可导入 JSON / YAML 编码数据库解析与校验器。
public enum DatabaseImporter {
    public static func importDatabase(
        from data: Data,
        format: DatabaseImportFormat = .auto,
        fileName: String? = nil
    ) throws -> CodingDatabase {
        guard let text = String(data: data, encoding: .utf8),
              !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw DatabaseImportError.emptyInput
        }

        let resolved = resolveFormat(format: format, text: text, fileName: fileName)
        let rawObject: Any
        switch resolved {
        case .json:
            do {
                rawObject = try JSONSerialization.jsonObject(with: data, options: [])
            } catch {
                throw DatabaseImportError.parseFailed(error.localizedDescription)
            }
        case .yaml:
            do {
                rawObject = try SimpleYAMLParser.parseToObject(text)
            } catch {
                throw DatabaseImportError.parseFailed(error.localizedDescription)
            }
        case .auto:
            throw DatabaseImportError.unsupportedFormat
        }

        guard let root = rawObject as? [String: Any] else {
            throw DatabaseImportError.parseFailed("根节点必须为字典对象。")
        }

        let db = try decodeDatabase(from: root)
        try validate(db)
        return db
    }

    private static func resolveFormat(
        format: DatabaseImportFormat,
        text: String,
        fileName: String?
    ) -> DatabaseImportFormat {
        if format != .auto {
            return format
        }
        if let ext = fileName?.split(separator: ".").last?.lowercased() {
            if ext == "json" { return .json }
            if ext == "yaml" || ext == "yml" { return .yaml }
        }
        let first = text.trimmingCharacters(in: .whitespacesAndNewlines).first
        return first == "{" ? .json : .yaml
    }

    private static func decodeDatabase(from root: [String: Any]) throws -> CodingDatabase {
        let id = string(root, "id") ?? UUID().uuidString
        guard let name = string(root, "name"), !name.isEmpty else {
            throw DatabaseImportError.parseFailed("缺少字段 name")
        }
        let schemaVersion = string(root, "schemaVersion") ?? "1.0"
        let targetVehicleNote = string(root, "targetVehicleNote") ?? "2024 G28 LCI 330Li (B48)"
        let originRaw = string(root, "origin") ?? DataOrigin.userImported.rawValue
        let origin = DataOrigin(rawValue: originRaw) ?? .userImported
        let disclaimer = string(root, "disclaimer") ?? "外部导入数据库：执行前请核对 CAFD ID/版本与前置条件。"

        guard let rawRuleSets = (root["ecuRuleSets"] ?? root["ecus"]) as? [[String: Any]] else {
            throw DatabaseImportError.parseFailed("缺少 ecuRuleSets / ecus 数组")
        }

        var ruleSets: [ECUCodingRuleSet] = []
        for (idx, item) in rawRuleSets.enumerated() {
            guard let ecu = string(item, "ecu"), !ecu.isEmpty else {
                throw DatabaseImportError.parseFailed("ecus[\(idx)] 缺少 ecu 字段")
            }
            guard let cafdId = string(item, "cafdId") ?? string(item, "cafd_id"), !cafdId.isEmpty else {
                throw DatabaseImportError.parseFailed("ecus[\(idx)] (\(ecu)) 缺少 cafdId 字段")
            }
            guard let cafdVersion = string(item, "cafdVersion") ?? string(item, "cafd_version"), !cafdVersion.isEmpty else {
                throw DatabaseImportError.parseFailed("ecus[\(idx)] (\(ecu)) 缺少 cafdVersion 字段")
            }
            let setId = string(item, "id") ?? "\(ecu)-\(cafdId)-\(cafdVersion)"
            let rawParams = (item["parameters"] as? [[String: Any]]) ?? []
            var params: [CodingParameter] = []

            for (pIdx, p) in rawParams.enumerated() {
                let pId = string(p, "id") ?? "\(ecu)-param-\(pIdx)"
                guard let pName = string(p, "name"), !pName.isEmpty else {
                    throw DatabaseImportError.parseFailed("\(ecu).parameters[\(pIdx)] 缺少 name")
                }
                let pDesc = string(p, "description") ?? ""
                guard let datagroupInt = flexibleInt(p["datagroup"]), (0...0xFFFF).contains(datagroupInt) else {
                    throw DatabaseImportError.parseFailed("\(ecu).\(pName) 的 datagroup 无效（支持 0x3000 或十进制）")
                }
                guard let byteOffset = flexibleInt(p["byte"] ?? p["byteOffset"]) else {
                    throw DatabaseImportError.parseFailed("\(ecu).\(pName) 缺少有效 byte / byteOffset")
                }
                guard let maskInt = flexibleInt(p["mask"]), (0...0xFF).contains(maskInt) else {
                    throw DatabaseImportError.parseFailed("\(ecu).\(pName) 的 mask 无效（支持 0x0C 或十进制）")
                }

                let riskRaw = (string(p, "riskLevel") ?? string(p, "risk_level") ?? RiskLevel.low.rawValue).lowercased()
                let risk = RiskLevel(rawValue: riskRaw) ?? .low
                let basicExposed = bool(p, "isBasicModeExposed") ?? bool(p, "basicMode") ?? true
                let isDemo = bool(p, "isDemoPlaceholder") ?? (origin == .demoPlaceholder)

                var options: [CodingOption] = []
                if let rawOptions = p["options"] as? [[String: Any]] {
                    for (oIdx, opt) in rawOptions.enumerated() {
                        let oId = string(opt, "id") ?? "\(pId)-opt-\(oIdx)"
                        guard let label = string(opt, "label"), !label.isEmpty else {
                            throw DatabaseImportError.parseFailed("\(ecu).\(pName).options[\(oIdx)] 缺少 label")
                        }
                        guard let valInt = flexibleInt(opt["value"]), (0...0xFF).contains(valInt) else {
                            throw DatabaseImportError.parseFailed("\(ecu).\(pName).options[\(oIdx)] value 无效")
                        }
                        options.append(
                            CodingOption(
                                id: oId,
                                label: label,
                                value: UInt8(valInt),
                                description: string(opt, "description")
                            )
                        )
                    }
                }

                var preconditions: [CodingPrecondition] = []
                if let rawPre = p["preconditions"] as? [[String: Any]] {
                    for (cIdx, pre) in rawPre.enumerated() {
                        let cId = string(pre, "id") ?? "\(pId)-pre-\(cIdx)"
                        let kindRaw = string(pre, "kind") ?? PreconditionKind.custom.rawValue
                        let kind = PreconditionKind(rawValue: kindRaw) ?? .custom
                        let desc = string(pre, "description") ?? kindRaw
                        let threshold = doubleValue(pre["thresholdValue"] ?? pre["threshold"])
                        preconditions.append(
                            CodingPrecondition(id: cId, kind: kind, description: desc, thresholdValue: threshold)
                        )
                    }
                }

                params.append(
                    CodingParameter(
                        id: pId,
                        name: pName,
                        description: pDesc,
                        datagroup: UInt16(datagroupInt),
                        byteOffset: byteOffset,
                        mask: UInt8(maskInt),
                        options: options,
                        preconditions: preconditions,
                        riskLevel: risk,
                        isBasicModeExposed: basicExposed,
                        isDemoPlaceholder: isDemo
                    )
                )
            }

            ruleSets.append(
                ECUCodingRuleSet(
                    id: setId,
                    ecu: ecu,
                    cafdId: cafdId,
                    cafdVersion: cafdVersion,
                    parameters: params
                )
            )
        }

        return CodingDatabase(
            id: id,
            name: name,
            schemaVersion: schemaVersion,
            targetVehicleNote: targetVehicleNote,
            origin: origin,
            disclaimer: disclaimer,
            ecuRuleSets: ruleSets
        )
    }

    public static func validate(_ db: CodingDatabase) throws {
        var issues: [String] = []
        if db.ecuRuleSets.isEmpty {
            issues.append("数据库至少需包含一个 ECU 规则集。")
        }
        for set in db.ecuRuleSets {
            for param in set.parameters {
                if param.byteOffset < 0 {
                    issues.append("\(set.ecu).\(param.name): byteOffset 不能为负数。")
                }
                if param.mask == 0 {
                    issues.append("\(set.ecu).\(param.name): mask 不能为 0x00。")
                    continue
                }
                if let maxVal = try? BitMaskEngine.maxValue(for: param.mask) {
                    for opt in param.options where opt.value > maxVal {
                        issues.append(
                            String(
                                format: "%@.%@.%@: 候选值 0x%02X 超出掩码 0x%02X 容量上限 0x%02X。",
                                set.ecu, param.name, opt.label, opt.value, param.mask, maxVal
                            )
                        )
                    }
                }
            }
        }
        if !issues.isEmpty {
            throw DatabaseImportError.validationFailed(issues)
        }
    }

    private static func string(_ dict: [String: Any], _ key: String) -> String? {
        if let value = dict[key] as? String {
            return value
        }
        if let num = dict[key] as? NSNumber {
            return num.stringValue
        }
        return nil
    }

    private static func bool(_ dict: [String: Any], _ key: String) -> Bool? {
        if let value = dict[key] as? Bool {
            return value
        }
        if let str = dict[key] as? String {
            let lower = str.lowercased()
            if lower == "true" { return true }
            if lower == "false" { return false }
        }
        return nil
    }

    private static func doubleValue(_ raw: Any?) -> Double? {
        if let d = raw as? Double { return d }
        if let i = raw as? Int { return Double(i) }
        if let n = raw as? NSNumber { return n.doubleValue }
        if let s = raw as? String { return Double(s) }
        return nil
    }

    private static func flexibleInt(_ raw: Any?) -> Int? {
        if let i = raw as? Int { return i }
        if let n = raw as? NSNumber {
            // 避免 Bool 被桥接为 0/1
            if CFGetTypeID(n) == CFBooleanGetTypeID() { return nil }
            return n.intValue
        }
        if let s = raw as? String {
            let trimmed = s.trimmingCharacters(in: .whitespaces)
            if trimmed.lowercased().hasPrefix("0x") {
                return Int(trimmed.dropFirst(2), radix: 16)
            }
            return Int(trimmed)
        }
        return nil
    }
}
