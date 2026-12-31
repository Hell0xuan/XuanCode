import Foundation

/// BLE OBD 适配器配置描述（第二期接入具体硬件时填写目标 UUID）。
public struct BLEOBDAdapterProfile: Identifiable, Equatable, Codable, Sendable {
    public let id: UUID
    public let name: String
    public let serviceUUID: String
    public let txCharacteristicUUID: String
    public let rxCharacteristicUUID: String
    public let negotiatedMTU: Int

    public init(
        id: UUID = UUID(),
        name: String,
        serviceUUID: String,
        txCharacteristicUUID: String,
        rxCharacteristicUUID: String,
        negotiatedMTU: Int = 20
    ) {
        self.id = id
        self.name = name
        self.serviceUUID = serviceUUID
        self.txCharacteristicUUID = txCharacteristicUUID
        self.rxCharacteristicUUID = rxCharacteristicUUID
        self.negotiatedMTU = negotiatedMTU
    }
}

/// BLE OBD 适配器传输层扩展协议（第一期预留）。
public protocol BLEOBDTransportProtocol: DiagnosticTransport {
    func startDiscovery() async throws
    func stopDiscovery() async
    func discoveredAdapters() async -> [BLEOBDAdapterProfile]
}

/// BLE OBD 适配器占位实现：接口完备，第一期不连接硬件且硬性禁用写入。
public actor BLEOBDTransportPlaceholder: BLEOBDTransportProtocol {
    public nonisolated let kind: ConnectionTransportKind = .bleReserved
    public nonisolated let isDemoTransport: Bool = false
    /// 第一期真车写入硬性禁用。
    public nonisolated let allowsWriteOperations: Bool = false
    public nonisolated let packetLogger: PacketLogRecorder

    public init(packetLogger: PacketLogRecorder = PacketLogRecorder()) {
        self.packetLogger = packetLogger
    }

    public func startDiscovery() async throws {
        throw TransportError.bleNotImplementedInPhase1
    }

    public func stopDiscovery() async {}

    public func discoveredAdapters() async -> [BLEOBDAdapterProfile] {
        []
    }

    public func connect() async throws -> ProbeProtocolKind {
        await packetLogger.record(
            direction: .system,
            protocolKind: .hsfz,
            hexPayload: "BLE-RESERVED",
            summary: "BLE OBD 适配器接口已预留，将在第二期实现 CoreBluetooth 通信。"
        )
        throw TransportError.bleNotImplementedInPhase1
    }

    public func disconnect() async {}

    public func readVehicleIdentity() async throws -> VehicleIdentity {
        throw TransportError.bleNotImplementedInPhase1
    }

    public func scanECUs() async throws -> [ECUDescriptor] {
        throw TransportError.bleNotImplementedInPhase1
    }

    public func readCodingData(ecuAddress: UInt16) async throws -> [DataGroupSnapshot] {
        throw TransportError.bleNotImplementedInPhase1
    }

    public func dryRunWriteCodingData(ecuAddress: UInt16, dataGroups: [DataGroupSnapshot]) async throws {
        throw TransportError.liveWriteDisabledInPhase1
    }

    public func dryRunResetECU(ecuAddress: UInt16, resetType: UDSECUResetType) async throws {
        throw TransportError.liveWriteDisabledInPhase1
    }

    public func restoreCodingData(ecuAddress: UInt16, dataGroups: [DataGroupSnapshot]) async throws {
        throw TransportError.liveWriteDisabledInPhase1
    }
}
