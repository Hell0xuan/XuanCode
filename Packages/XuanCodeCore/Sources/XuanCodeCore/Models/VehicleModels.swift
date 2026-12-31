import Foundation

/// 传输通道类型。
public enum ConnectionTransportKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case demo
    case enet
    case bleReserved

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .demo:
            return "演示车辆 (G28 LCI)"
        case .enet:
            return "ENET Wi-Fi / 有线"
        case .bleReserved:
            return "BLE OBD 适配器（预留）"
        }
    }

    public var shortTag: String {
        switch self {
        case .demo:
            return "DEMO"
        case .enet:
            return "ENET 只读"
        case .bleReserved:
            return "二期预留"
        }
    }
}

/// 诊断传输协议类型。
public enum ProbeProtocolKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case hsfz
    case doip
    case demo

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .hsfz:
            return "HSFZ (TCP 6801)"
        case .doip:
            return "DoIP (TCP 13400)"
        case .demo:
            return "DEMO 模拟通道"
        }
    }
}

/// ECU 安全分级。第一期对 `safetyCritical` 硬性拒绝编码写入。
public enum ECUSafetyClass: String, CaseIterable, Codable, Sendable {
    case standard
    case comfort
    case drivetrain
    case safetyCritical

    public var isCodingBlocked: Bool {
        self == .safetyCritical
    }

    public var displayName: String {
        switch self {
        case .standard:
            return "标准控制单元"
        case .comfort:
            return "舒适与座舱"
        case .drivetrain:
            return "动力与传动"
        case .safetyCritical:
            return "安全关键（禁写）"
        }
    }
}

/// CAFD 描述符签名（ID 与版本必须严格匹配）。
public struct CAFDSignature: Equatable, Hashable, Codable, Sendable {
    public let id: String
    public let version: String

    public init(id: String, version: String) {
        self.id = id
        self.version = version
    }

    public var formatted: String {
        "\(id) · v\(version)"
    }
}

/// 编码数据组字节快照。
public struct DataGroupSnapshot: Identifiable, Equatable, Codable, Sendable {
    public let id: UInt16
    public let name: String
    public var bytes: [UInt8]
    public let isDemoPlaceholder: Bool

    public init(id: UInt16, name: String, bytes: [UInt8], isDemoPlaceholder: Bool) {
        self.id = id
        self.name = name
        self.bytes = bytes
        self.isDemoPlaceholder = isDemoPlaceholder
    }

    public var hexID: String {
        String(format: "0x%04X", id)
    }
}

/// 控制单元描述信息。
public struct ECUDescriptor: Identifiable, Equatable, Codable, Sendable {
    public let id: String
    public let shortName: String
    public let displayName: String
    public let logicalAddress: UInt16
    public let cafd: CAFDSignature
    public let safetyClass: ECUSafetyClass
    public let isSignedOrLocked: Bool
    public let lockReason: String?
    public var dataGroups: [DataGroupSnapshot]
    public let isDemoData: Bool

    public init(
        id: String,
        shortName: String,
        displayName: String,
        logicalAddress: UInt16,
        cafd: CAFDSignature,
        safetyClass: ECUSafetyClass,
        isSignedOrLocked: Bool = false,
        lockReason: String? = nil,
        dataGroups: [DataGroupSnapshot],
        isDemoData: Bool
    ) {
        self.id = id
        self.shortName = shortName
        self.displayName = displayName
        self.logicalAddress = logicalAddress
        self.cafd = cafd
        self.safetyClass = safetyClass
        self.isSignedOrLocked = isSignedOrLocked
        self.lockReason = lockReason
        self.dataGroups = dataGroups
        self.isDemoData = isDemoData
    }

    public var hexAddress: String {
        String(format: "0x%02X", logicalAddress)
    }
}

/// 整车集成等级（I-Level）。
public struct ILevel: Equatable, Codable, Sendable {
    public let shipment: String
    public let current: String
    public let isDemoData: Bool

    public init(shipment: String, current: String, isDemoData: Bool) {
        self.shipment = shipment
        self.current = current
        self.isDemoData = isDemoData
    }
}

/// 车辆识别信息。
public struct VehicleIdentity: Equatable, Codable, Sendable {
    public let vin: String
    public let chassisCode: String
    public let modelDescription: String
    public let engineCode: String
    public let iLevel: ILevel
    public let activeProtocol: ProbeProtocolKind
    public let gatewayAddress: String
    public let isDemoData: Bool

    public init(
        vin: String,
        chassisCode: String,
        modelDescription: String,
        engineCode: String,
        iLevel: ILevel,
        activeProtocol: ProbeProtocolKind,
        gatewayAddress: String,
        isDemoData: Bool
    ) {
        self.vin = vin
        self.chassisCode = chassisCode
        self.modelDescription = modelDescription
        self.engineCode = engineCode
        self.iLevel = iLevel
        self.activeProtocol = activeProtocol
        self.gatewayAddress = gatewayAddress
        self.isDemoData = isDemoData
    }
}

/// 原始报文方向。
public enum PacketDirection: String, CaseIterable, Codable, Sendable {
    case tx
    case rx
    case system

    public var label: String {
        rawValue.uppercased()
    }
}

/// 原始报文日志记录。
public struct RawPacketLogEntry: Identifiable, Equatable, Codable, Sendable {
    public let id: UUID
    public let timestamp: Date
    public let direction: PacketDirection
    public let protocolKind: ProbeProtocolKind
    public let ecuAddress: UInt16?
    public let hexPayload: String
    public let summary: String

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        direction: PacketDirection,
        protocolKind: ProbeProtocolKind,
        ecuAddress: UInt16? = nil,
        hexPayload: String,
        summary: String
    ) {
        self.id = id
        self.timestamp = timestamp
        self.direction = direction
        self.protocolKind = protocolKind
        self.ecuAddress = ecuAddress
        self.hexPayload = hexPayload
        self.summary = summary
    }

    public var formattedAddress: String? {
        guard let ecuAddress else { return nil }
        return String(format: "0x%02X", ecuAddress)
    }
}

/// 连接与写入前的诊断前置条件状态。
public struct DiagnosticPreconditionState: Equatable, Codable, Sendable {
    public var diagnosticModeActive: Bool
    public var batteryVoltageVolts: Double
    public var thirdPartyCANDisconnected: Bool
    public var engineOff: Bool

    public init(
        diagnosticModeActive: Bool = true,
        batteryVoltageVolts: Double = 13.2,
        thirdPartyCANDisconnected: Bool = true,
        engineOff: Bool = true
    ) {
        self.diagnosticModeActive = diagnosticModeActive
        self.batteryVoltageVolts = batteryVoltageVolts
        self.thirdPartyCANDisconnected = thirdPartyCANDisconnected
        self.engineOff = engineOff
    }

    public static let demoReady = DiagnosticPreconditionState(
        diagnosticModeActive: true,
        batteryVoltageVolts: 13.2,
        thirdPartyCANDisconnected: true,
        engineOff: true
    )

    public static let liveInitialUnchecked = DiagnosticPreconditionState(
        diagnosticModeActive: false,
        batteryVoltageVolts: 12.2,
        thirdPartyCANDisconnected: false,
        engineOff: true
    )
}
