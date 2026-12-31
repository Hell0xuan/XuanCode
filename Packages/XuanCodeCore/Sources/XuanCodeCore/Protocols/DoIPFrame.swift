import Foundation

/// ISO 13400 DoIP 协议版本常量。
public enum DoIPProtocolVersion: UInt8, Sendable {
    case iso2012 = 0x02
    case iso2019 = 0x03
    case defaultRequest = 0xFF
}

/// DoIP Payload Type。
public enum DoIPPayloadType: Equatable, Hashable, Sendable {
    case genericHeaderNACK
    case vehicleIdentificationRequest
    case vehicleAnnouncement
    case routingActivationRequest
    case routingActivationResponse
    case aliveCheckRequest
    case aliveCheckResponse
    case diagnosticMessage
    case diagnosticMessagePositiveACK
    case diagnosticMessageNegativeACK
    case other(UInt16)

    public init(rawValue: UInt16) {
        switch rawValue {
        case 0x0000: self = .genericHeaderNACK
        case 0x0001: self = .vehicleIdentificationRequest
        case 0x0004: self = .vehicleAnnouncement
        case 0x0005: self = .routingActivationRequest
        case 0x0006: self = .routingActivationResponse
        case 0x0007: self = .aliveCheckRequest
        case 0x0008: self = .aliveCheckResponse
        case 0x8001: self = .diagnosticMessage
        case 0x8002: self = .diagnosticMessagePositiveACK
        case 0x8003: self = .diagnosticMessageNegativeACK
        default: self = .other(rawValue)
        }
    }

    public var rawValue: UInt16 {
        switch self {
        case .genericHeaderNACK: return 0x0000
        case .vehicleIdentificationRequest: return 0x0001
        case .vehicleAnnouncement: return 0x0004
        case .routingActivationRequest: return 0x0005
        case .routingActivationResponse: return 0x0006
        case .aliveCheckRequest: return 0x0007
        case .aliveCheckResponse: return 0x0008
        case .diagnosticMessage: return 0x8001
        case .diagnosticMessagePositiveACK: return 0x8002
        case .diagnosticMessageNegativeACK: return 0x8003
        case .other(let value): return value
        }
    }
}

public enum DoIPError: Error, Equatable, LocalizedError, Sendable {
    case incompleteFrame
    case invalidInverseVersion(version: UInt8, inverse: UInt8)
    case payloadTooLarge(UInt32)
    case malformedPayload

    public var errorDescription: String? {
        switch self {
        case .incompleteFrame:
            return "DoIP 帧数据不完整"
        case .invalidInverseVersion(let version, let inverse):
            return String(format: "DoIP 版本校验失败：version=0x%02X inverse=0x%02X", version, inverse)
        case .payloadTooLarge(let length):
            return "DoIP 载荷长度超出上限：\(length)"
        case .malformedPayload:
            return "DoIP 载荷格式错误"
        }
    }
}

/// DoIP 诊断消息载荷。
public struct DoIPDiagnosticPayload: Equatable, Sendable {
    public let sourceAddress: UInt16
    public let targetAddress: UInt16
    public let udsPayload: Data

    public init(sourceAddress: UInt16, targetAddress: UInt16, udsPayload: Data) {
        self.sourceAddress = sourceAddress
        self.targetAddress = targetAddress
        self.udsPayload = udsPayload
    }
}

/// DoIP 车辆广播/识别响应。
public struct DoIPVehicleAnnouncement: Equatable, Sendable {
    public let vin: String
    public let logicalAddress: UInt16
    public let eid: Data
    public let gid: Data

    public init(vin: String, logicalAddress: UInt16, eid: Data, gid: Data) {
        self.vin = vin
        self.logicalAddress = logicalAddress
        self.eid = eid
        self.gid = gid
    }
}

/// DoIP 路由激活响应。
public struct DoIPRoutingActivationResponse: Equatable, Sendable {
    public let testerAddress: UInt16
    public let entityAddress: UInt16
    public let responseCode: UInt8

    public var isAccepted: Bool {
        responseCode == 0x10
    }
}

/// ISO 13400 DoIP 协议帧：
/// `[1B version][1B ~version][2B payloadType][4B payloadLength][N bytes payload]`
public struct DoIPFrame: Equatable, Sendable {
    public static let headerSize = 8
    public static let maxPayloadLength: UInt32 = 1_048_576

    public let protocolVersion: UInt8
    public let payloadType: DoIPPayloadType
    public let payload: Data

    public init(
        protocolVersion: UInt8 = DoIPProtocolVersion.iso2012.rawValue,
        payloadType: DoIPPayloadType,
        payload: Data = Data()
    ) {
        self.protocolVersion = protocolVersion
        self.payloadType = payloadType
        self.payload = payload
    }

    public static func routingActivationRequest(
        sourceAddress: UInt16,
        activationType: UInt8 = 0x00,
        version: UInt8 = DoIPProtocolVersion.iso2012.rawValue
    ) -> DoIPFrame {
        var payload = Data(capacity: 7)
        payload.append(UInt8((sourceAddress >> 8) & 0xFF))
        payload.append(UInt8(sourceAddress & 0xFF))
        payload.append(activationType)
        payload.append(contentsOf: [0x00, 0x00, 0x00, 0x00])
        return DoIPFrame(protocolVersion: version, payloadType: .routingActivationRequest, payload: payload)
    }

    public static func vehicleIdentificationRequest() -> DoIPFrame {
        DoIPFrame(
            protocolVersion: DoIPProtocolVersion.defaultRequest.rawValue,
            payloadType: .vehicleIdentificationRequest,
            payload: Data()
        )
    }

    public static func diagnosticMessage(
        sourceAddress: UInt16,
        targetAddress: UInt16,
        udsPayload: Data,
        version: UInt8 = DoIPProtocolVersion.iso2012.rawValue
    ) -> DoIPFrame {
        var payload = Data(capacity: 4 + udsPayload.count)
        payload.append(UInt8((sourceAddress >> 8) & 0xFF))
        payload.append(UInt8(sourceAddress & 0xFF))
        payload.append(UInt8((targetAddress >> 8) & 0xFF))
        payload.append(UInt8(targetAddress & 0xFF))
        payload.append(udsPayload)
        return DoIPFrame(protocolVersion: version, payloadType: .diagnosticMessage, payload: payload)
    }

    public func parseDiagnosticMessage() throws -> DoIPDiagnosticPayload {
        guard payloadType == .diagnosticMessage, payload.count >= 4 else {
            throw DoIPError.malformedPayload
        }
        let s = payload.startIndex
        let source = (UInt16(payload[s]) << 8) | UInt16(payload[s + 1])
        let target = (UInt16(payload[s + 2]) << 8) | UInt16(payload[s + 3])
        let uds = payload.subdata(in: (s + 4)..<payload.endIndex)
        return DoIPDiagnosticPayload(sourceAddress: source, targetAddress: target, udsPayload: uds)
    }

    public func parseRoutingActivationResponse() throws -> DoIPRoutingActivationResponse {
        guard payloadType == .routingActivationResponse, payload.count >= 5 else {
            throw DoIPError.malformedPayload
        }
        let s = payload.startIndex
        let tester = (UInt16(payload[s]) << 8) | UInt16(payload[s + 1])
        let entity = (UInt16(payload[s + 2]) << 8) | UInt16(payload[s + 3])
        let code = payload[s + 4]
        return DoIPRoutingActivationResponse(testerAddress: tester, entityAddress: entity, responseCode: code)
    }

    public func parseVehicleAnnouncement() throws -> DoIPVehicleAnnouncement {
        guard payloadType == .vehicleAnnouncement, payload.count >= 31 else {
            throw DoIPError.malformedPayload
        }
        let s = payload.startIndex
        let vinData = payload.subdata(in: s..<(s + 17))
        let vin = String(data: vinData, encoding: .ascii)?
            .trimmingCharacters(in: .controlCharacters.union(.whitespaces)) ?? ""
        let logicalAddr = (UInt16(payload[s + 17]) << 8) | UInt16(payload[s + 18])
        let eid = payload.subdata(in: (s + 19)..<(s + 25))
        let gid = payload.subdata(in: (s + 25)..<(s + 31))
        return DoIPVehicleAnnouncement(vin: vin, logicalAddress: logicalAddr, eid: eid, gid: gid)
    }

    public func encode() -> Data {
        let inverse = ~protocolVersion
        let typeRaw = payloadType.rawValue
        let length = UInt32(payload.count)

        var data = Data(capacity: Self.headerSize + payload.count)
        data.append(protocolVersion)
        data.append(inverse)
        data.append(UInt8((typeRaw >> 8) & 0xFF))
        data.append(UInt8(typeRaw & 0xFF))
        data.append(UInt8((length >> 24) & 0xFF))
        data.append(UInt8((length >> 16) & 0xFF))
        data.append(UInt8((length >> 8) & 0xFF))
        data.append(UInt8(length & 0xFF))
        data.append(payload)
        return data
    }

    public static func decode(from data: Data) throws -> (DoIPFrame, Int) {
        guard data.count >= headerSize else {
            throw DoIPError.incompleteFrame
        }
        let s = data.startIndex
        let version = data[s]
        let inverse = data[s + 1]
        guard inverse == ~version else {
            throw DoIPError.invalidInverseVersion(version: version, inverse: inverse)
        }

        let typeRaw = (UInt16(data[s + 2]) << 8) | UInt16(data[s + 3])
        let length =
            (UInt32(data[s + 4]) << 24) |
            (UInt32(data[s + 5]) << 16) |
            (UInt32(data[s + 6]) << 8) |
            UInt32(data[s + 7])

        guard length <= maxPayloadLength else {
            throw DoIPError.payloadTooLarge(length)
        }

        let totalSize = headerSize + Int(length)
        guard data.count >= totalSize else {
            throw DoIPError.incompleteFrame
        }

        let payloadStart = s + headerSize
        let payloadEnd = payloadStart + Int(length)
        let payload = data.subdata(in: payloadStart..<payloadEnd)
        return (
            DoIPFrame(
                protocolVersion: version,
                payloadType: DoIPPayloadType(rawValue: typeRaw),
                payload: payload
            ),
            totalSize
        )
    }
}

/// 增量式 DoIP TCP 流解码器（处理分片与粘包）。
public struct DoIPStreamDecoder: Sendable {
    private var buffer = Data()

    public init() {}

    public var bufferedByteCount: Int {
        buffer.count
    }

    public mutating func reset() {
        buffer.removeAll(keepingCapacity: false)
    }

    public mutating func append(_ chunk: Data) throws -> [DoIPFrame] {
        buffer.append(chunk)
        var frames: [DoIPFrame] = []

        while !buffer.isEmpty {
            do {
                let (frame, consumed) = try DoIPFrame.decode(from: buffer)
                frames.append(frame)
                buffer.removeFirst(consumed)
            } catch DoIPError.incompleteFrame {
                break
            } catch {
                buffer.removeAll(keepingCapacity: false)
                throw error
            }
        }
        return frames
    }
}
