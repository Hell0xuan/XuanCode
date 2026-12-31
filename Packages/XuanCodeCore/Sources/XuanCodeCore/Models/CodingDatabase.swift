import Foundation

/// 编码数据库来源标签，防止演示数据冒充真车映射。
public enum DataOrigin: String, Codable, Sendable {
    case demoPlaceholder
    case userImported

    public var displayName: String {
        switch self {
        case .demoPlaceholder:
            return "演示占位数据"
        case .userImported:
            return "用户导入数据库"
        }
    }
}

/// 编码参数风险等级。
public enum RiskLevel: String, CaseIterable, Codable, Sendable {
    case low
    case medium
    case high
    case critical

    public var displayName: String {
        switch self {
        case .low:
            return "低风险"
        case .medium:
            return "中风险"
        case .high:
            return "高风险"
        case .critical:
            return "极高风险"
        }
    }
}

/// 前置条件类型。
public enum PreconditionKind: String, Codable, Sendable {
    case diagnosticMode
    case minVoltage
    case disconnectThirdPartyCAN
    case engineOff
    case custom
}

/// 单项编码前置条件。
public struct CodingPrecondition: Identifiable, Equatable, Codable, Sendable {
    public let id: String
    public let kind: PreconditionKind
    public let description: String
    public let thresholdValue: Double?

    public init(
        id: String,
        kind: PreconditionKind,
        description: String,
        thresholdValue: Double? = nil
    ) {
        self.id = id
        self.kind = kind
        self.description = description
        self.thresholdValue = thresholdValue
    }
}

/// 编码候选值。
public struct CodingOption: Identifiable, Equatable, Codable, Sendable {
    public let id: String
    public let label: String
    public let value: UInt8
    public let description: String?

    public init(
        id: String,
        label: String,
        value: UInt8,
        description: String? = nil
    ) {
        self.id = id
        self.label = label
        self.value = value
        self.description = description
    }

    public var hexValue: String {
        String(format: "0x%02X", value)
    }
}

/// 单个编码参数定义。
public struct CodingParameter: Identifiable, Equatable, Codable, Sendable {
    public let id: String
    public let name: String
    public let description: String
    public let datagroup: UInt16
    public let byteOffset: Int
    public let mask: UInt8
    public let options: [CodingOption]
    public let preconditions: [CodingPrecondition]
    public let riskLevel: RiskLevel
    public let isBasicModeExposed: Bool
    public let isDemoPlaceholder: Bool

    public init(
        id: String,
        name: String,
        description: String,
        datagroup: UInt16,
        byteOffset: Int,
        mask: UInt8,
        options: [CodingOption],
        preconditions: [CodingPrecondition] = [],
        riskLevel: RiskLevel = .low,
        isBasicModeExposed: Bool = true,
        isDemoPlaceholder: Bool = false
    ) {
        self.id = id
        self.name = name
        self.description = description
        self.datagroup = datagroup
        self.byteOffset = byteOffset
        self.mask = mask
        self.options = options
        self.preconditions = preconditions
        self.riskLevel = riskLevel
        self.isBasicModeExposed = isBasicModeExposed
        self.isDemoPlaceholder = isDemoPlaceholder
    }

    public var hexDataGroup: String {
        String(format: "0x%04X", datagroup)
    }

    public var hexMask: String {
        String(format: "0x%02X", mask)
    }
}

/// 针对单个 ECU + CAFD 版本的编码规则集合。
public struct ECUCodingRuleSet: Identifiable, Equatable, Codable, Sendable {
    public let id: String
    public let ecu: String
    public let cafdId: String
    public let cafdVersion: String
    public let parameters: [CodingParameter]

    public init(
        id: String,
        ecu: String,
        cafdId: String,
        cafdVersion: String,
        parameters: [CodingParameter]
    ) {
        self.id = id
        self.ecu = ecu
        self.cafdId = cafdId
        self.cafdVersion = cafdVersion
        self.parameters = parameters
    }

    public var cafdSignature: CAFDSignature {
        CAFDSignature(id: cafdId, version: cafdVersion)
    }
}

/// 可导入的编码数据库。
public struct CodingDatabase: Identifiable, Equatable, Codable, Sendable {
    public let id: String
    public let name: String
    public let schemaVersion: String
    public let targetVehicleNote: String
    public let origin: DataOrigin
    public let disclaimer: String
    public let ecuRuleSets: [ECUCodingRuleSet]

    public init(
        id: String,
        name: String,
        schemaVersion: String,
        targetVehicleNote: String,
        origin: DataOrigin,
        disclaimer: String,
        ecuRuleSets: [ECUCodingRuleSet]
    ) {
        self.id = id
        self.name = name
        self.schemaVersion = schemaVersion
        self.targetVehicleNote = targetVehicleNote
        self.origin = origin
        self.disclaimer = disclaimer
        self.ecuRuleSets = ecuRuleSets
    }

    public var totalParameterCount: Int {
        ecuRuleSets.reduce(0) { $0 + $1.parameters.count }
    }
}
