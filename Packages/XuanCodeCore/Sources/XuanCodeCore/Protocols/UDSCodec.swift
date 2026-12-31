import Foundation

/// UDS 诊断会话类型（Service 0x10）。
public enum UDSSessionType: UInt8, Codable, Sendable {
    case defaultSession = 0x01
    case programmingSession = 0x02
    case extendedDiagnosticSession = 0x03
}

/// UDS ECU 复位类型（Service 0x11）。
public enum UDSECUResetType: UInt8, Codable, Sendable {
    case hardReset = 0x01
    case keyOffOnReset = 0x02
    case softReset = 0x03
}

/// UDS 否定响应码（NRC）。
public enum UDSNegativeResponseCode: Equatable, Hashable, Sendable {
    case generalReject
    case serviceNotSupported
    case subFunctionNotSupported
    case incorrectMessageLength
    case conditionsNotCorrect
    case requestSequenceError
    case requestOutOfRange
    case securityAccessDenied
    case invalidKey
    case exceededNumberOfAttempts
    case generalProgrammingFailure
    case responsePending
    case other(UInt8)

    public init(rawValue: UInt8) {
        switch rawValue {
        case 0x10: self = .generalReject
        case 0x11: self = .serviceNotSupported
        case 0x12: self = .subFunctionNotSupported
        case 0x13: self = .incorrectMessageLength
        case 0x22: self = .conditionsNotCorrect
        case 0x24: self = .requestSequenceError
        case 0x31: self = .requestOutOfRange
        case 0x33: self = .securityAccessDenied
        case 0x35: self = .invalidKey
        case 0x36: self = .exceededNumberOfAttempts
        case 0x72: self = .generalProgrammingFailure
        case 0x78: self = .responsePending
        default: self = .other(rawValue)
        }
    }

    public var rawValue: UInt8 {
        switch self {
        case .generalReject: return 0x10
        case .serviceNotSupported: return 0x11
        case .subFunctionNotSupported: return 0x12
        case .incorrectMessageLength: return 0x13
        case .conditionsNotCorrect: return 0x22
        case .requestSequenceError: return 0x24
        case .requestOutOfRange: return 0x31
        case .securityAccessDenied: return 0x33
        case .invalidKey: return 0x35
        case .exceededNumberOfAttempts: return 0x36
        case .generalProgrammingFailure: return 0x72
        case .responsePending: return 0x78
        case .other(let v): return v
        }
    }

    public var description: String {
        switch self {
        case .generalReject: return "一般性拒绝 (0x10)"
        case .serviceNotSupported: return "不支持该服务 (0x11)"
        case .subFunctionNotSupported: return "不支持该子功能 (0x12)"
        case .incorrectMessageLength: return "报文长度错误 (0x13)"
        case .conditionsNotCorrect: return "当前条件不满足 (0x22)"
        case .requestSequenceError: return "请求顺序错误 (0x24)"
        case .requestOutOfRange: return "请求超出范围 (0x31)"
        case .securityAccessDenied: return "安全访问被拒绝 (0x33)"
        case .invalidKey: return "安全密钥无效 (0x35)"
        case .exceededNumberOfAttempts: return "超出尝试次数 (0x36)"
        case .generalProgrammingFailure: return "编程/写入失败 (0x72)"
        case .responsePending: return "响应处理中 (0x78)"
        case .other(let v): return String(format: "未知 NRC (0x%02X)", v)
        }
    }
}

/// UDS 请求报文。
public enum UDSRequest: Equatable, Sendable {
    case diagnosticSessionControl(UDSSessionType)
    case ecuReset(UDSECUResetType)
    case readDataByIdentifier(UInt16)
    case writeDataByIdentifier(did: UInt16, data: Data)
    case testerPresent(suppressResponse: Bool)
    case readDTCInformation(subFunction: UInt8, statusMask: UInt8?)

    public var serviceID: UInt8 {
        switch self {
        case .diagnosticSessionControl: return 0x10
        case .ecuReset: return 0x11
        case .readDataByIdentifier: return 0x22
        case .writeDataByIdentifier: return 0x2E
        case .testerPresent: return 0x3E
        case .readDTCInformation: return 0x19
        }
    }

    /// 第一期真车只读白名单校验。
    public var isReadOnlySafe: Bool {
        switch self {
        case .readDataByIdentifier, .testerPresent, .readDTCInformation:
            return true
        case .diagnosticSessionControl(let session):
            return session == .defaultSession || session == .extendedDiagnosticSession
        case .ecuReset, .writeDataByIdentifier:
            return false
        }
    }
}

/// UDS 响应报文。
public enum UDSResponse: Equatable, Sendable {
    case diagnosticSessionControlPositive(session: UInt8, timingData: Data)
    case ecuResetPositive(resetType: UInt8)
    case readDataByIdentifierPositive(did: UInt16, data: Data)
    case writeDataByIdentifierPositive(did: UInt16)
    case testerPresentPositive(subFunction: UInt8)
    case readDTCInformationPositive(subFunction: UInt8, payload: Data)
    case negativeResponse(serviceId: UInt8, nrc: UDSNegativeResponseCode)
    case unknown(serviceId: UInt8, payload: Data)
}

public enum UDSCodecError: Error, Equatable, LocalizedError, Sendable {
    case emptyPayload
    case truncatedResponse(serviceId: UInt8, expectedMinBytes: Int, actualBytes: Int)

    public var errorDescription: String? {
        switch self {
        case .emptyPayload:
            return "UDS 报文为空"
        case .truncatedResponse(let sid, let expected, let actual):
            return String(format: "UDS 响应 0x%02X 长度不足：需要至少 %d 字节，实际 %d 字节", sid, expected, actual)
        }
    }
}

/// ISO 14229 UDS 编解码器。
public enum UDSCodec {
    public static func encode(_ request: UDSRequest) -> Data {
        switch request {
        case .diagnosticSessionControl(let session):
            return Data([0x10, session.rawValue])
        case .ecuReset(let resetType):
            return Data([0x11, resetType.rawValue])
        case .readDataByIdentifier(let did):
            return Data([0x22, UInt8((did >> 8) & 0xFF), UInt8(did & 0xFF)])
        case .writeDataByIdentifier(let did, let payload):
            var data = Data(capacity: 3 + payload.count)
            data.append(0x2E)
            data.append(UInt8((did >> 8) & 0xFF))
            data.append(UInt8(did & 0xFF))
            data.append(payload)
            return data
        case .testerPresent(let suppressResponse):
            return Data([0x3E, suppressResponse ? 0x80 : 0x00])
        case .readDTCInformation(let subFunction, let statusMask):
            if let statusMask {
                return Data([0x19, subFunction, statusMask])
            }
            return Data([0x19, subFunction])
        }
    }

    public static func decodeResponse(_ data: Data) throws -> UDSResponse {
        guard !data.isEmpty else {
            throw UDSCodecError.emptyPayload
        }
        let s = data.startIndex
        let sid = data[s]

        switch sid {
        case 0x7F:
            guard data.count >= 3 else {
                throw UDSCodecError.truncatedResponse(serviceId: 0x7F, expectedMinBytes: 3, actualBytes: data.count)
            }
            return .negativeResponse(
                serviceId: data[s + 1],
                nrc: UDSNegativeResponseCode(rawValue: data[s + 2])
            )
        case 0x50:
            guard data.count >= 2 else {
                throw UDSCodecError.truncatedResponse(serviceId: 0x50, expectedMinBytes: 2, actualBytes: data.count)
            }
            let timing = data.count > 2 ? data.subdata(in: (s + 2)..<data.endIndex) : Data()
            return .diagnosticSessionControlPositive(session: data[s + 1], timingData: timing)
        case 0x51:
            guard data.count >= 2 else {
                throw UDSCodecError.truncatedResponse(serviceId: 0x51, expectedMinBytes: 2, actualBytes: data.count)
            }
            return .ecuResetPositive(resetType: data[s + 1])
        case 0x62:
            guard data.count >= 3 else {
                throw UDSCodecError.truncatedResponse(serviceId: 0x62, expectedMinBytes: 3, actualBytes: data.count)
            }
            let did = (UInt16(data[s + 1]) << 8) | UInt16(data[s + 2])
            let value = data.count > 3 ? data.subdata(in: (s + 3)..<data.endIndex) : Data()
            return .readDataByIdentifierPositive(did: did, data: value)
        case 0x6E:
            guard data.count >= 3 else {
                throw UDSCodecError.truncatedResponse(serviceId: 0x6E, expectedMinBytes: 3, actualBytes: data.count)
            }
            let did = (UInt16(data[s + 1]) << 8) | UInt16(data[s + 2])
            return .writeDataByIdentifierPositive(did: did)
        case 0x7E:
            guard data.count >= 2 else {
                throw UDSCodecError.truncatedResponse(serviceId: 0x7E, expectedMinBytes: 2, actualBytes: data.count)
            }
            return .testerPresentPositive(subFunction: data[s + 1])
        case 0x59:
            guard data.count >= 2 else {
                throw UDSCodecError.truncatedResponse(serviceId: 0x59, expectedMinBytes: 2, actualBytes: data.count)
            }
            let payload = data.count > 2 ? data.subdata(in: (s + 2)..<data.endIndex) : Data()
            return .readDTCInformationPositive(subFunction: data[s + 1], payload: payload)
        default:
            let payload = data.count > 1 ? data.subdata(in: (s + 1)..<data.endIndex) : Data()
            return .unknown(serviceId: sid, payload: payload)
        }
    }

    public static func summarize(payload: Data) -> String {
        guard let first = payload.first else { return "空报文" }
        if let decoded = try? decodeResponse(payload) {
            switch decoded {
            case .diagnosticSessionControlPositive(let session, _):
                return String(format: "SessionControl OK (0x%02X)", session)
            case .ecuResetPositive(let resetType):
                return String(format: "ECUReset OK (0x%02X)", resetType)
            case .readDataByIdentifierPositive(let did, let bytes):
                return String(format: "ReadDID OK 0x%04X (%dB)", did, bytes.count)
            case .writeDataByIdentifierPositive(let did):
                return String(format: "WriteDID OK 0x%04X", did)
            case .testerPresentPositive(let sub):
                return String(format: "TesterPresent OK (0x%02X)", sub)
            case .readDTCInformationPositive(let sub, let bytes):
                return String(format: "ReadDTC OK sub=0x%02X (%dB)", sub, bytes.count)
            case .negativeResponse(let sid, let nrc):
                return String(format: "NRC sid=0x%02X: %@", sid, nrc.description)
            case .unknown:
                break
            }
        }
        switch first {
        case 0x10 where payload.count >= 2:
            return String(format: "SessionControl REQ (0x%02X)", payload[payload.startIndex + 1])
        case 0x11 where payload.count >= 2:
            return String(format: "ECUReset REQ (0x%02X)", payload[payload.startIndex + 1])
        case 0x22 where payload.count >= 3:
            let did = (UInt16(payload[payload.startIndex + 1]) << 8) | UInt16(payload[payload.startIndex + 2])
            return String(format: "ReadDID REQ 0x%04X", did)
        case 0x2E where payload.count >= 3:
            let did = (UInt16(payload[payload.startIndex + 1]) << 8) | UInt16(payload[payload.startIndex + 2])
            return String(format: "WriteDID REQ 0x%04X (%dB)", did, payload.count - 3)
        case 0x3E:
            return "TesterPresent REQ"
        case 0x19:
            return "ReadDTC REQ"
        default:
            return String(format: "UDS SID 0x%02X (%dB)", first, payload.count)
        }
    }
}
