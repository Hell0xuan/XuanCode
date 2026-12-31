import Foundation

/// HSFZ（High-Speed Fahrzeugzugang）控制字。
public enum HSFZControlWord: Equatable, Hashable, Sendable {
    case diagnosticData
    case ack
    case aliveCheck
    case status
    case control
    case other(UInt16)

    public init(rawValue: UInt16) {
        switch rawValue {
        case 0x0001: self = .diagnosticData
        case 0x0002: self = .ack
        case 0x0010: self = .aliveCheck
        case 0x0011: self = .status
        case 0x0012: self = .control
        default: self = .other(rawValue)
        }
    }

    public var rawValue: UInt16 {
        switch self {
        case .diagnosticData: return 0x0001
        case .ack: return 0x0002
        case .aliveCheck: return 0x0010
        case .status: return 0x0011
        case .control: return 0x0012
        case .other(let value): return value
        }
    }
}

public enum HSFZError: Error, Equatable, LocalizedError, Sendable {
    case incompleteFrame
    case payloadTooLarge(UInt32)
    case invalidDiagnosticPayload

    public var errorDescription: String? {
        switch self {
        case .incompleteFrame:
            return "HSFZ 帧数据不完整"
        case .payloadTooLarge(let length):
            return "HSFZ 载荷长度超出上限：\(length)"
        case .invalidDiagnosticPayload:
            return "HSFZ 诊断帧载荷长度不足（至少需源/目标地址各 1 字节）"
        }
    }
}

/// 解析后的 HSFZ 诊断载荷。
public struct HSFZDiagnosticPayload: Equatable, Sendable {
    public let sourceAddress: UInt8
    public let targetAddress: UInt8
    public let udsPayload: Data

    public init(sourceAddress: UInt8, targetAddress: UInt8, udsPayload: Data) {
        self.sourceAddress = sourceAddress
        self.targetAddress = targetAddress
        self.udsPayload = udsPayload
    }
}

/// HSFZ 协议帧：
/// `[4B length (big-endian)][2B controlWord (big-endian)][N bytes payload]`
public struct HSFZFrame: Equatable, Sendable {
    public static let headerSize = 6
    public static let maxPayloadLength: UInt32 = 1_048_576

    public let controlWord: HSFZControlWord
    public let payload: Data

    public init(controlWord: HSFZControlWord, payload: Data = Data()) {
        self.controlWord = controlWord
        self.payload = payload
    }

    /// 构造带源地址与目标地址的 HSFZ 诊断请求/响应帧。
    public static func diagnostic(
        sourceAddress: UInt8,
        targetAddress: UInt8,
        udsPayload: Data
    ) -> HSFZFrame {
        var data = Data(capacity: 2 + udsPayload.count)
        data.append(sourceAddress)
        data.append(targetAddress)
        data.append(udsPayload)
        return HSFZFrame(controlWord: .diagnosticData, payload: data)
    }

    /// 构造 AliveCheck 心跳帧。
    public static func aliveCheck() -> HSFZFrame {
        HSFZFrame(controlWord: .aliveCheck, payload: Data())
    }

    /// 从诊断帧中解析源地址、目标地址与 UDS 数据。
    public func parseDiagnosticPayload() throws -> HSFZDiagnosticPayload {
        guard controlWord == .diagnosticData || controlWord == .ack,
              payload.count >= 2 else {
            throw HSFZError.invalidDiagnosticPayload
        }
        let start = payload.startIndex
        let source = payload[start]
        let target = payload[start + 1]
        let uds = payload.subdata(in: (start + 2)..<payload.endIndex)
        return HSFZDiagnosticPayload(sourceAddress: source, targetAddress: target, udsPayload: uds)
    }

    /// 编码为二进制字节流。
    public func encode() -> Data {
        let length = UInt32(payload.count)
        var data = Data(capacity: Self.headerSize + payload.count)
        data.append(UInt8((length >> 24) & 0xFF))
        data.append(UInt8((length >> 16) & 0xFF))
        data.append(UInt8((length >> 8) & 0xFF))
        data.append(UInt8(length & 0xFF))

        let cw = controlWord.rawValue
        data.append(UInt8((cw >> 8) & 0xFF))
        data.append(UInt8(cw & 0xFF))
        data.append(payload)
        return data
    }

    /// 尝试从缓冲头部解码单帧，返回 `(frame, consumedBytes)`。
    public static func decode(from data: Data) throws -> (HSFZFrame, Int) {
        guard data.count >= headerSize else {
            throw HSFZError.incompleteFrame
        }
        let start = data.startIndex
        let length =
            (UInt32(data[start]) << 24) |
            (UInt32(data[start + 1]) << 16) |
            (UInt32(data[start + 2]) << 8) |
            UInt32(data[start + 3])

        guard length <= maxPayloadLength else {
            throw HSFZError.payloadTooLarge(length)
        }

        let totalSize = headerSize + Int(length)
        guard data.count >= totalSize else {
            throw HSFZError.incompleteFrame
        }

        let cwRaw = (UInt16(data[start + 4]) << 8) | UInt16(data[start + 5])
        let payloadStart = start + headerSize
        let payloadEnd = payloadStart + Int(length)
        let payload = data.subdata(in: payloadStart..<payloadEnd)
        return (HSFZFrame(controlWord: HSFZControlWord(rawValue: cwRaw), payload: payload), totalSize)
    }
}

/// 增量式 HSFZ TCP 流解码器（处理分片与粘包）。
public struct HSFZStreamDecoder: Sendable {
    private var buffer = Data()

    public init() {}

    public var bufferedByteCount: Int {
        buffer.count
    }

    public mutating func reset() {
        buffer.removeAll(keepingCapacity: false)
    }

    public mutating func append(_ chunk: Data) throws -> [HSFZFrame] {
        buffer.append(chunk)
        var frames: [HSFZFrame] = []

        while !buffer.isEmpty {
            do {
                let (frame, consumed) = try HSFZFrame.decode(from: buffer)
                frames.append(frame)
                buffer.removeFirst(consumed)
            } catch HSFZError.incompleteFrame {
                break
            } catch {
                buffer.removeAll(keepingCapacity: false)
                throw error
            }
        }
        return frames
    }
}
