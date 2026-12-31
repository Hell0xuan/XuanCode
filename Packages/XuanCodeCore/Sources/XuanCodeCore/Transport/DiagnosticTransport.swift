import Foundation

public enum TransportError: Error, Equatable, LocalizedError, Sendable {
    case notConnected
    case connectionFailed(String)
    case probeFailed(String)
    case timeout
    case protocolError(String)
    case ecuNotFound(String)
    case liveWriteDisabledInPhase1
    case bleNotImplementedInPhase1

    public var errorDescription: String? {
        switch self {
        case .notConnected:
            return "尚未建立诊断连接。"
        case .connectionFailed(let detail):
            return "连接失败：\(detail)"
        case .probeFailed(let detail):
            return "HSFZ/DoIP 双探测失败：\(detail)"
        case .timeout:
            return "通信超时，请检查网关网络、诊断模式与电压。"
        case .protocolError(let detail):
            return "协议解析错误：\(detail)"
        case .ecuNotFound(let id):
            return "未找到目标控制单元：\(id)"
        case .liveWriteDisabledInPhase1:
            return "第一期真车模式在代码层硬性禁用写入/复位操作（仅只读）。"
        case .bleNotImplementedInPhase1:
            return "BLE OBD 适配器接口已预留，真机通信将于第二期实现。"
        }
    }
}

public enum TransportConnectionState: Equatable, Sendable {
    case disconnected
    case probing(String)
    case connected(ProbeProtocolKind)
    case failed(String)
}

/// 线程安全的原始报文记录器。
public actor PacketLogRecorder {
    private var entries: [RawPacketLogEntry] = []
    private let maxEntries: Int

    public init(maxEntries: Int = 2000) {
        self.maxEntries = maxEntries
    }

    public func record(
        direction: PacketDirection,
        protocolKind: ProbeProtocolKind,
        ecuAddress: UInt16? = nil,
        hexPayload: String,
        summary: String
    ) {
        let entry = RawPacketLogEntry(
            direction: direction,
            protocolKind: protocolKind,
            ecuAddress: ecuAddress,
            hexPayload: hexPayload,
            summary: summary
        )
        entries.append(entry)
        if entries.count > maxEntries {
            entries.removeFirst(entries.count - maxEntries)
        }
    }

    public func allEntries() -> [RawPacketLogEntry] {
        entries
    }

    public func clear() {
        entries.removeAll(keepingCapacity: false)
    }

    public func exportText() -> String {
        let formatter = ISO8601DateFormatter()
        return entries.map { entry in
            let ts = formatter.string(from: entry.timestamp)
            let addr = entry.formattedAddress ?? "--"
            return "[\(ts)] [\(entry.protocolKind.rawValue.uppercased())] [\(entry.direction.label)] [\(addr)] \(entry.hexPayload) | \(entry.summary)"
        }.joined(separator: "\n")
    }
}

/// 诊断传输层统一抽象接口（Demo / ENET / BLE 预留）。
public protocol DiagnosticTransport: Sendable {
    var kind: ConnectionTransportKind { get }
    var isDemoTransport: Bool { get }
    /// 第一期真车传输层必须硬性返回 `false`。
    var allowsWriteOperations: Bool { get }
    var packetLogger: PacketLogRecorder { get }

    func connect() async throws -> ProbeProtocolKind
    func disconnect() async
    func readVehicleIdentity() async throws -> VehicleIdentity
    func scanECUs() async throws -> [ECUDescriptor]
    func readCodingData(ecuAddress: UInt16) async throws -> [DataGroupSnapshot]

    // 以下写/复位接口仅用于 DemoTransport 的 Dry-Run 演示；
    // ENET 与 BLE 实现必须在第一期无条件抛出 `TransportError.liveWriteDisabledInPhase1`。
    func dryRunWriteCodingData(ecuAddress: UInt16, dataGroups: [DataGroupSnapshot]) async throws
    func dryRunResetECU(ecuAddress: UInt16, resetType: UDSECUResetType) async throws
    func restoreCodingData(ecuAddress: UInt16, dataGroups: [DataGroupSnapshot]) async throws
}
